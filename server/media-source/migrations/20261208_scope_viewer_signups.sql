create or replace function telaviva_private.on_viewer_created()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- This Supabase project is shared with other apps. Only accounts explicitly
  -- created by TelaViva receive a TelaViva profile and trial.
  if coalesce(new.raw_user_meta_data ->> 'application', '') <> 'telaviva' then
    return new;
  end if;

  insert into public.viewer_profiles (id, display_name)
  values (
    new.id,
    coalesce(nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''), '')
  )
  on conflict (id) do nothing;

  insert into public.viewer_entitlements (
    user_id, trial_started_at, vip_expires_at
  )
  values (new.id, now(), now() + interval '30 days')
  on conflict (user_id) do nothing;

  return new;
end;
$$;
