create or replace function public.apply_telaviva_efi_pix_payment(
  p_txid text,
  p_end_to_end_id text,
  p_amount_minor integer
) returns boolean
language plpgsql
set search_path to 'public', 'pg_temp'
as $function$
declare
  v_user_id uuid;
  v_amount integer;
  v_status text;
  v_applied boolean;
begin
  select user_id, amount_minor, status
    into v_user_id, v_amount, v_status
    from public.telaviva_efi_pix_charges
    where txid = p_txid
    for update;

  if not found then
    return false;
  end if;

  if v_amount <> p_amount_minor or v_amount <> 1940 then
    raise exception 'PIX amount mismatch';
  end if;

  if v_status = 'paid' then
    return false;
  end if;

  update public.telaviva_efi_pix_charges
    set status = 'paid',
        paid_at = now(),
        end_to_end_id = p_end_to_end_id
    where txid = p_txid;

  select public.apply_telaviva_payment(
    v_user_id,
    'efi_pix:' || p_txid,
    p_amount_minor,
    'brl'
  ) into v_applied;

  return coalesce(v_applied, false);
end;
$function$;

revoke all on function public.apply_telaviva_efi_pix_payment(text, text, integer)
  from public, anon, authenticated;
grant execute on function public.apply_telaviva_efi_pix_payment(text, text, integer)
  to service_role;
