-- Keep profile records private to their owner.
drop policy if exists anon_select_profiles on public.profiles;
drop policy if exists authenticated_select_profiles on public.profiles;
drop policy if exists authenticated_insert_own_profile on public.profiles;
drop policy if exists authenticated_update_own_profile on public.profiles;

create policy profiles_select_own
on public.profiles
for select
to authenticated
using (id = (select auth.uid()));

create policy profiles_insert_own
on public.profiles
for insert
to authenticated
with check (id = (select auth.uid()));

create policy profiles_update_own
on public.profiles
for update
to authenticated
using (id = (select auth.uid()))
with check (id = (select auth.uid()));

revoke select on public.profiles from anon;
grant select, insert, update on public.profiles to authenticated;

-- These tables are server-managed and must never be queried by client roles.
revoke all on table public.telaviva_pix_payments from anon, authenticated;
revoke all on table public.viewer_admin_grants from anon, authenticated;
revoke all on table public.viewer_admins from anon, authenticated;
