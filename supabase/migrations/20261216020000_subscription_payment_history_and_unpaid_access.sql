-- Record successful subscription invoices in the same history used by the admin panel.
-- Unpaid subscription states must not extend a viewer's access window.
create or replace function public.sync_telaviva_subscription(
  p_event_id text,
  p_event_type text,
  p_event_created bigint,
  p_user_id uuid,
  p_subscription_id text,
  p_customer_id text,
  p_status text,
  p_current_period_end timestamptz,
  p_ended_at timestamptz,
  p_cancel_at_period_end boolean
) returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  inserted_count integer;
  updated_count integer;
begin
  if p_event_id is null or p_event_id = ''
     or p_event_type is null or p_event_type = ''
     or p_event_created is null
     or p_user_id is null
     or p_subscription_id is null or p_subscription_id = ''
     or p_status is null or p_status = '' then
    raise exception 'invalid_subscription_event';
  end if;

  if not exists (
    select 1 from public.viewer_entitlements where user_id = p_user_id
  ) then
    raise exception 'viewer_entitlement_missing';
  end if;

  insert into telaviva_private.stripe_webhook_events(event_id, event_type, event_created)
  values (p_event_id, p_event_type, p_event_created)
  on conflict (event_id) do nothing;
  get diagnostics inserted_count = row_count;
  if inserted_count = 0 then return false; end if;

  update public.viewer_entitlements e
  set stripe_customer_id = coalesce(p_customer_id, e.stripe_customer_id),
      stripe_subscription_id = p_subscription_id,
      stripe_subscription_status = p_status,
      stripe_cancel_at_period_end = coalesce(p_cancel_at_period_end, false),
      stripe_last_event_created = p_event_created,
      vip_expires_at = case
        when p_status in ('active', 'trialing')
          then greatest(e.vip_expires_at, p_current_period_end)
        when p_status = 'canceled'
          then greatest(e.vip_expires_at, coalesce(p_ended_at, p_current_period_end, now()))
        when p_status in ('unpaid', 'incomplete_expired', 'paused')
          then least(e.vip_expires_at, now())
        else e.vip_expires_at
      end,
      updated_at = now()
  where e.user_id = p_user_id
    and p_event_created >= coalesce(e.stripe_last_event_created, 0);

  get diagnostics updated_count = row_count;
  if updated_count = 0 then return false; end if;
  return true;
end;
$function$;

revoke all on function public.sync_telaviva_subscription(text,text,bigint,uuid,text,text,text,timestamptz,timestamptz,boolean) from public, anon, authenticated;
grant execute on function public.sync_telaviva_subscription(text,text,bigint,uuid,text,text,text,timestamptz,timestamptz,boolean) to service_role;

create or replace function public.record_telaviva_subscription_payment(
  p_invoice_id text,
  p_subscription_id text,
  p_user_id uuid,
  p_amount_minor bigint,
  p_currency text,
  p_paid_at timestamptz
) returns boolean
language plpgsql
set search_path = ''
as $function$
declare
  inserted_id uuid;
begin
  if p_invoice_id is null or p_invoice_id = ''
     or p_subscription_id is null or p_subscription_id = ''
     or p_user_id is null
     or p_amount_minor is null or p_amount_minor <= 0
     or lower(coalesce(p_currency, '')) <> 'brl'
     or p_paid_at is null then
    raise exception 'invalid_subscription_payment';
  end if;

  if not exists (
    select 1 from public.viewer_entitlements
    where user_id = p_user_id and stripe_subscription_id = p_subscription_id
  ) then
    raise exception 'subscription_owner_mismatch';
  end if;

  insert into public.viewer_payments (
    user_id, stripe_session_id, amount_minor, currency, status, paid_at
  ) values (
    p_user_id, p_invoice_id, p_amount_minor, 'brl', 'paid', p_paid_at
  )
  on conflict (stripe_session_id) do nothing
  returning id into inserted_id;

  if inserted_id is null then
    return false;
  end if;

  update public.viewer_entitlements
  set last_payment_at = greatest(coalesce(last_payment_at, p_paid_at), p_paid_at),
      vip_expires_at = greatest(coalesce(vip_expires_at, now()), p_paid_at + interval '30 days'),
      updated_at = now()
  where user_id = p_user_id;

  return true;
end;
$function$;

revoke all on function public.record_telaviva_subscription_payment(text,text,uuid,bigint,text,timestamptz) from public, anon, authenticated;
grant execute on function public.record_telaviva_subscription_payment(text,text,uuid,bigint,text,timestamptz) to service_role;

-- Keep the one-time Pix payment and the owner dashboard's payment history in sync.
create or replace function public.apply_telaviva_pix_payment(
  p_event_id text,
  p_session_id text,
  p_user_id uuid,
  p_amount integer,
  p_currency text,
  p_paid_at timestamptz
) returns boolean
language plpgsql
set search_path = ''
as $function$
declare
  inserted_id text;
  updated_count integer;
begin
  if p_event_id is null or p_event_id = ''
     or p_session_id is null or p_session_id = ''
     or p_user_id is null or p_amount <> 1940
     or lower(coalesce(p_currency, '')) <> 'brl'
     or p_paid_at is null then
    raise exception 'invalid_telaviva_pix_payment';
  end if;

  insert into public.telaviva_pix_payments (
    stripe_event_id, stripe_checkout_session_id, user_id,
    amount_brl, currency, paid_at
  ) values (
    p_event_id, p_session_id, p_user_id, p_amount, 'brl', p_paid_at
  )
  on conflict do nothing
  returning stripe_event_id into inserted_id;

  if inserted_id is null then
    return false;
  end if;

  insert into public.viewer_payments (
    user_id, stripe_session_id, amount_minor, currency, status, paid_at
  ) values (
    p_user_id, p_session_id, p_amount, 'brl', 'paid', p_paid_at
  )
  on conflict (stripe_session_id) do nothing;

  update public.viewer_entitlements
  set vip_expires_at = greatest(coalesce(vip_expires_at, now()), now()) + interval '30 days',
      last_payment_at = greatest(coalesce(last_payment_at, p_paid_at), p_paid_at),
      updated_at = now()
  where user_id = p_user_id;

  get diagnostics updated_count = row_count;
  if updated_count <> 1 then
    raise exception 'viewer_entitlement_missing';
  end if;

  return true;
end;
$function$;

revoke all on function public.apply_telaviva_pix_payment(text,text,uuid,integer,text,timestamptz) from public, anon, authenticated;
grant execute on function public.apply_telaviva_pix_payment(text,text,uuid,integer,text,timestamptz) to service_role;

-- Retire the stale legacy amount so all payment paths agree on R$ 19,40.
create or replace function public.apply_telaviva_payment(
  p_user_id uuid,
  p_session_id text,
  p_amount_minor bigint,
  p_currency text
) returns boolean
language plpgsql
set search_path = ''
as $function$
declare
  inserted_id uuid;
begin
  if p_amount_minor <> 1940 or lower(p_currency) <> 'brl' then
    raise exception 'invalid_payment_amount_or_currency';
  end if;

  insert into public.viewer_payments (
    user_id, stripe_session_id, amount_minor, currency, status
  ) values (
    p_user_id, p_session_id, p_amount_minor, 'brl', 'paid'
  )
  on conflict (stripe_session_id) do nothing
  returning id into inserted_id;

  if inserted_id is null then
    return false;
  end if;

  update public.viewer_entitlements
  set vip_expires_at = greatest(vip_expires_at, now()) + interval '30 days',
      last_payment_at = now(),
      updated_at = now()
  where user_id = p_user_id;

  if not found then
    raise exception 'viewer_entitlement_not_found';
  end if;

  return true;
end;
$function$;

revoke all on function public.apply_telaviva_payment(uuid,text,bigint,text) from public, anon, authenticated;
grant execute on function public.apply_telaviva_payment(uuid,text,bigint,text) to service_role;
