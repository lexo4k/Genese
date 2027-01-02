-- One free trial per verified CPF and verified phone. CPF is never stored in plaintext.
create schema if not exists telaviva_private;

create table if not exists telaviva_private.trial_claims (
  user_id uuid primary key references auth.users(id) on delete restrict,
  cpf_fingerprint bytea not null unique,
  phone_fingerprint bytea not null unique,
  claimed_at timestamptz not null default now()
);

revoke all on schema telaviva_private from public, anon, authenticated;
revoke all on table telaviva_private.trial_claims from public, anon, authenticated;

do $$
begin
  if not exists (
    select 1 from vault.decrypted_secrets
    where name = 'telaviva_trial_claim_hmac_v1'
  ) then
    perform vault.create_secret(
      encode(extensions.gen_random_bytes(32), 'hex'),
      'telaviva_trial_claim_hmac_v1',
      'HMAC key for one-time TelaViva free-trial identifiers'
    );
  end if;
end;
$$;

create or replace function public.claim_telaviva_trial(p_cpf text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_user auth.users%rowtype;
  v_cpf text := regexp_replace(coalesce(p_cpf, ''), '[^0-9]', '', 'g');
  v_digits integer[];
  v_sum integer := 0;
  v_check integer;
  v_secret text;
  v_phone text;
  v_cpf_fingerprint bytea;
  v_phone_fingerprint bytea;
  v_inserted integer;
  v_expiry timestamptz;
  i integer;
begin
  if v_user_id is null then
    raise exception 'trial_not_available' using errcode = '42501';
  end if;

  if length(v_cpf) <> 11 or v_cpf = repeat(substr(v_cpf, 1, 1), 11) then
    raise exception 'invalid_trial_data' using errcode = '22023';
  end if;

  select array_agg(substr(v_cpf, gs.pos, 1)::integer order by gs.pos)
  into v_digits
  from generate_series(1, 11) as gs(pos);

  for i in 1..9 loop
    v_sum := v_sum + v_digits[i] * (11 - i);
  end loop;
  v_check := mod(v_sum * 10, 11);
  if v_check = 10 then v_check := 0; end if;
  if v_digits[10] <> v_check then
    raise exception 'invalid_trial_data' using errcode = '22023';
  end if;

  v_sum := 0;
  for i in 1..10 loop
    v_sum := v_sum + v_digits[i] * (12 - i);
  end loop;
  v_check := mod(v_sum * 10, 11);
  if v_check = 10 then v_check := 0; end if;
  if v_digits[11] <> v_check then
    raise exception 'invalid_trial_data' using errcode = '22023';
  end if;

  select * into v_user from auth.users where id = v_user_id;
  if not found
     or coalesce(v_user.raw_user_meta_data ->> 'application', '') <> 'telaviva'
     or v_user.phone_confirmed_at is null
     or coalesce(v_user.phone, '') = '' then
    raise exception 'phone_verification_required' using errcode = '42501';
  end if;

  if exists (select 1 from public.viewer_entitlements where user_id = v_user_id) then
    raise exception 'trial_not_available' using errcode = '23505';
  end if;

  v_phone := regexp_replace(v_user.phone, '[^0-9]', '', 'g');
  if length(v_phone) < 10 or length(v_phone) > 15 then
    raise exception 'phone_verification_required' using errcode = '42501';
  end if;

  select decrypted_secret into v_secret
  from vault.decrypted_secrets
  where name = 'telaviva_trial_claim_hmac_v1'
  limit 1;

  if v_secret is null then
    raise exception 'trial_service_unavailable' using errcode = '55000';
  end if;

  v_cpf_fingerprint := extensions.hmac(convert_to(v_cpf, 'UTF8'), convert_to(v_secret, 'UTF8'), 'sha256');
  v_phone_fingerprint := extensions.hmac(convert_to(v_phone, 'UTF8'), convert_to(v_secret, 'UTF8'), 'sha256');

  insert into telaviva_private.trial_claims(user_id, cpf_fingerprint, phone_fingerprint)
  values (v_user_id, v_cpf_fingerprint, v_phone_fingerprint)
  on conflict do nothing;

  get diagnostics v_inserted = row_count;
  if v_inserted <> 1 then
    raise exception 'trial_not_available' using errcode = '23505';
  end if;

  insert into public.viewer_entitlements(user_id, trial_started_at, vip_expires_at, updated_at)
  values (v_user_id, now(), now() + interval '7 days', now())
  returning vip_expires_at into v_expiry;

  return jsonb_build_object('ok', true, 'expires_at', v_expiry);
end;
$$;

revoke all on function public.claim_telaviva_trial(text) from public, anon;
grant execute on function public.claim_telaviva_trial(text) to authenticated;

-- Keep profile creation, but stop automatically granting a trial at signup.
create or replace function telaviva_private.on_viewer_created()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if coalesce(new.raw_user_meta_data ->> 'application', '') <> 'telaviva' then
    return new;
  end if;

  insert into public.viewer_profiles (id, display_name)
  values (
    new.id,
    coalesce(nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''), '')
  )
  on conflict (id) do nothing;

  return new;
end;
$$;
