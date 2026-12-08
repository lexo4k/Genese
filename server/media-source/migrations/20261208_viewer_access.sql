-- TelaViva viewer accounts, individual 30-day trial and private entitlement records.
create schema if not exists telaviva_private;
revoke all on schema telaviva_private from public, anon, authenticated;

create table if not exists public.viewer_profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '',
  created_at timestamptz not null default now()
);

create table if not exists public.viewer_entitlements (
  user_id uuid primary key references auth.users(id) on delete cascade,
  trial_started_at timestamptz not null,
  vip_expires_at timestamptz not null,
  last_payment_at timestamptz,
  updated_at timestamptz not null default now()
);

create table if not exists public.viewer_payments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  stripe_session_id text not null unique,
  amount_minor bigint not null check (amount_minor > 0),
  currency text not null check (currency = 'brl'),
  status text not null check (status in ('paid', 'refunded', 'disputed')),
  paid_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

alter table public.viewer_profiles enable row level security;
alter table public.viewer_entitlements enable row level security;
alter table public.viewer_payments enable row level security;

revoke all on public.viewer_profiles from anon, authenticated;
revoke all on public.viewer_entitlements from anon, authenticated;
revoke all on public.viewer_payments from anon, authenticated;
grant select on public.viewer_profiles to authenticated;
grant select on public.viewer_entitlements to authenticated;
grant select on public.viewer_payments to authenticated;

drop policy if exists viewer_profiles_read_own on public.viewer_profiles;
create policy viewer_profiles_read_own on public.viewer_profiles
  for select to authenticated
  using ((select auth.uid()) = id);

drop policy if exists viewer_entitlements_read_own on public.viewer_entitlements;
create policy viewer_entitlements_read_own on public.viewer_entitlements
  for select to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists viewer_payments_read_own on public.viewer_payments;
create policy viewer_payments_read_own on public.viewer_payments
  for select to authenticated
  using ((select auth.uid()) = user_id);

create or replace function telaviva_private.on_viewer_created()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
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

revoke all on function telaviva_private.on_viewer_created() from public, anon, authenticated;
grant usage on schema telaviva_private to supabase_auth_admin;
grant execute on function telaviva_private.on_viewer_created() to supabase_auth_admin;

drop trigger if exists on_viewer_created on auth.users;
create trigger on_viewer_created
  after insert on auth.users
  for each row execute procedure telaviva_private.on_viewer_created();
