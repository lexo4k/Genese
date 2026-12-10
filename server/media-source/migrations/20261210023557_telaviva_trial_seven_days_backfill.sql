-- Existing unpaid TelaViva trial rows created before the seven-day
-- signup trigger was deployed must match the seven-day trial policy.
-- Paid VIP entitlements are never shortened by this backfill.
update public.viewer_entitlements
set vip_expires_at = trial_started_at + interval '7 days',
    updated_at = now()
where last_payment_at is null
  and vip_expires_at > trial_started_at + interval '7 days';
