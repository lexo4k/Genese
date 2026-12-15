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
        when p_status in ('active', 'trialing', 'past_due')
          then greatest(e.vip_expires_at, p_current_period_end)
        when p_status = 'canceled'
          then greatest(e.vip_expires_at, coalesce(p_ended_at, p_current_period_end, now()))
        when p_status in ('unpaid', 'incomplete_expired', 'paused')
          then least(e.vip_expires_at, now())
        else e.vip_expires_at
      end,
      last_payment_at = case when p_status = 'active' then now() else e.last_payment_at end,
      updated_at = now()
  where e.user_id = p_user_id
    and p_event_created >= coalesce(e.stripe_last_event_created, 0);

  get diagnostics updated_count = row_count;
  if updated_count = 0 then
    raise exception 'subscription_event_stale_or_entitlement_missing';
  end if;
  return true;
end;
$function$;
