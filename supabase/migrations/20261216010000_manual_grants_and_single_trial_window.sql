-- Separate manual owner grants from paid subscription events.
-- A manual grant must never populate last_payment_at.
create or replace function public.grant_telaviva_viewer_days(
  p_admin_user_id uuid,
  p_viewer_user_id uuid,
  p_note text default ''
)
returns timestamptz
language plpgsql
set search_path = ''
as $$
declare
  new_expiry timestamptz;
begin
  update public.viewer_entitlements
  set vip_expires_at = greatest(coalesce(vip_expires_at, now()), now()) + interval '30 days',
      updated_at = now()
  where user_id = p_viewer_user_id
  returning vip_expires_at into new_expiry;

  if new_expiry is null then
    raise exception 'viewer_entitlement_not_found';
  end if;

  insert into public.viewer_admin_grants (
    admin_user_id, viewer_user_id, days_granted, note
  ) values (
    p_admin_user_id, p_viewer_user_id, 30, left(coalesce(p_note, ''), 500)
  );

  return new_expiry;
end;
$$;

revoke all on function public.grant_telaviva_viewer_days(uuid, uuid, text) from public, anon, authenticated;
grant execute on function public.grant_telaviva_viewer_days(uuid, uuid, text) to service_role;

-- Older versions incorrectly stamped owner grants as payments. Restore the
-- payment timestamp to NULL only where there is no actual payment or Stripe subscription.
update public.viewer_entitlements e
set last_payment_at = null,
    updated_at = now()
where e.last_payment_at is not null
  and e.stripe_subscription_id is null
  and not exists (
    select 1 from public.viewer_payments p where p.user_id = e.user_id
  )
  and exists (
    select 1
    from public.viewer_admin_grants g
    where g.viewer_user_id = e.user_id
      and g.created_at >= e.last_payment_at - interval '1 minute'
  );
