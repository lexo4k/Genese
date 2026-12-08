const SUPABASE_URL = (process.env.SUPABASE_URL || '').replace(/\/$/, '');
const SUPABASE_ANON_KEY = process.env.SUPABASE_ANON_KEY || '';

export async function resolveViewer(req) {
  const authorization = req.headers.authorization || '';
  const token = authorization.startsWith('Bearer ')
    ? authorization.slice(7).trim()
    : '';

  if (!token) return { ok: false, status: 401, error: 'viewer_auth_required' };
  if (!SUPABASE_URL || !SUPABASE_ANON_KEY) {
    return { ok: false, status: 503, error: 'viewer_access_not_configured' };
  }

  const headers = {
    apikey: SUPABASE_ANON_KEY,
    authorization: 'Bearer ' + token,
    accept: 'application/json',
  };

  const userResponse = await fetch(SUPABASE_URL + '/auth/v1/user', {
    headers,
    signal: AbortSignal.timeout(8000),
  });
  if (!userResponse.ok) {
    return { ok: false, status: 401, error: 'viewer_session_invalid' };
  }

  const user = await userResponse.json();
  if (!user || typeof user.id !== 'string') {
    return { ok: false, status: 401, error: 'viewer_session_invalid' };
  }

  const entitlementUrl = new URL(SUPABASE_URL + '/rest/v1/viewer_entitlements');
  entitlementUrl.searchParams.set('select', 'trial_started_at,vip_expires_at,last_payment_at');
  entitlementUrl.searchParams.set('user_id', 'eq.' + user.id);
  const entitlementResponse = await fetch(entitlementUrl, {
    headers,
    signal: AbortSignal.timeout(8000),
  });
  if (!entitlementResponse.ok) {
    return { ok: false, status: 503, error: 'viewer_entitlement_unavailable' };
  }

  const rows = await entitlementResponse.json();
  const entitlement = Array.isArray(rows) ? rows[0] : null;
  if (!entitlement || typeof entitlement.vip_expires_at !== 'string') {
    return { ok: false, status: 403, error: 'viewer_entitlement_missing' };
  }

  const expiresAt = Date.parse(entitlement.vip_expires_at);
  const active = Number.isFinite(expiresAt) && expiresAt > Date.now();
  return {
    ok: true,
    user: {
      id: user.id,
      email: user.email || null,
      phone: user.phone || null,
      displayName: user.user_metadata?.full_name || '',
    },
    entitlement,
    active,
  };
}
