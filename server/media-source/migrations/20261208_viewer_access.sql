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

-- The owner uses this email to access the separate VIP administration area.
create table if not exists public.viewer_admins (
  email text primary key,
  created_at timestamptz not null default now(),
  constraint viewer_admin_email_lowercase check (email = lower(email))
);
insert into public.viewer_admins (email)
values ('telaviva09@gmail.com')
on conflict (email) do nothing;

create table if not exists public.viewer_admin_grants (
  id uuid primary key default gen_random_uuid(),
  admin_user_id uuid not null references auth.users(id),
  viewer_user_id uuid not null references auth.users(id) on delete cascade,
  days_granted integer not null check (days_granted = 30),
  note text not null default '',
  created_at timestamptz not null default now()
);

alter table public.viewer_profiles enable row level security;
alter table public.viewer_entitlements enable row level security;
alter table public.viewer_payments enable row level security;
alter table public.viewer_admins enable row level security;
alter table public.viewer_admin_grants enable row level security;

revoke all on public.viewer_profiles from anon, authenticated;
revoke all on public.viewer_entitlements from anon, authenticated;
revoke all on public.viewer_payments from anon, authenticated;
revoke all on public.viewer_admins from anon, authenticated;
revoke all on public.viewer_admin_grants from anon, authenticated;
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

-- Invoker functions are executable only by the service role. The service role
-- bypasses RLS; public and authenticated clients cannot call these operations.
create or replace function public.apply_telaviva_payment(
  p_user_id uuid,
  p_session_id text,
  p_amount_minor bigint,
  p_currency text
)
returns boolean
language plpgsql
set search_path = ''
as $$
declare
  inserted_id uuid;
begin
  if p_amount_minor <> 1790 or lower(p_currency) <> 'brl' then
    raise exception 'invalid_payment_amount_or_currency';
  end if;

  insert into public.viewer_payments (
    user_id, stripe_session_id, amount_minor, currency, status
  ) values (
    p_user_id, p_session_id, p_amount_minor, lower(p_currency), 'paid'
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
$$;
revoke all on function public.apply_telaviva_payment(uuid, text, bigint, text) from public, anon, authenticated;
grant execute on function public.apply_telaviva_payment(uuid, text, bigint, text) to service_role;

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
