create table if not exists public.telaviva_efi_pix_charges (
  txid text primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  amount_minor integer not null check (amount_minor = 1940),
  status text not null default 'pending'
    check (status in ('pending', 'paid', 'expired', 'cancelled')),
  created_at timestamptz not null default now(),
  paid_at timestamptz,
  end_to_end_id text unique
);

alter table public.telaviva_efi_pix_charges enable row level security;
revoke all on table public.telaviva_efi_pix_charges from anon, authenticated;
grant all on table public.telaviva_efi_pix_charges to service_role;
