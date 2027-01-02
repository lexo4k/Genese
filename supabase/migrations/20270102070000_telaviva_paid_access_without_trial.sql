-- Allow paid activation for new accounts that have not claimed a free trial.
create or replace function public.apply_telaviva_payment(
  p_user_id uuid,
  p_session_id text,
  p_amount_minor bigint,
  p_currency text
)
returns boolean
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

  if inserted_id is null then return false; end if;

  insert into public.viewer_entitlements (
    user_id, trial_started_at, vip_expires_at, last_payment_at, updated_at
  ) values (
    p_user_id, now(), now() + interval '30 days', now(), now()
  )
  on conflict (user_id) do update
  set vip_expires_at = greatest(public.viewer_entitlements.vip_expires_at, now()) + interval '30 days',
      last_payment_at = now(),
      updated_at = now();

  return true;
end;
$function$;

create or replace function public.apply_telaviva_pix_payment(
  p_event_id text,
  p_session_id text,
  p_user_id uuid,
  p_amount integer,
  p_currency text,
  p_paid_at timestamp with time zone
)
returns boolean
language plpgsql
set search_path = ''
as $function$
declare
  inserted_id text;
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

  if inserted_id is null then return false; end if;

  insert into public.viewer_payments (
    user_id, stripe_session_id, amount_minor, currency, status, paid_at
  ) values (
    p_user_id, p_session_id, p_amount, 'brl', 'paid', p_paid_at
  )
  on conflict (stripe_session_id) do nothing;

  insert into public.viewer_entitlements (
    user_id, trial_started_at, vip_expires_at, last_payment_at, updated_at
  ) values (
    p_user_id, p_paid_at, greatest(now(), p_paid_at) + interval '30 days',
    p_paid_at, now()
  )
  on conflict (user_id) do update
  set vip_expires_at = greatest(public.viewer_entitlements.vip_expires_at, now(), p_paid_at) + interval '30 days',
      last_payment_at = greatest(coalesce(public.viewer_entitlements.last_payment_at, p_paid_at), p_paid_at),
      updated_at = now();

  return true;
end;
$function$;
