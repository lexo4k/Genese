-- Manual renewals are confirmed by the owner outside the app.
-- Mark the entitlement as paid VIP when the owner grants the next 30 days.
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
  set vip_expires_at = greatest(vip_expires_at, now()) + interval '30 days',
      last_payment_at = now(),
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
