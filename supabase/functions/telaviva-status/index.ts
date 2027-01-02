import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.0";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
  "Access-Control-Allow-Methods": "GET, OPTIONS",
};

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "GET") return Response.json({ error: "method_not_allowed" }, { status: 405, headers: cors });

  const url = Deno.env.get("SUPABASE_URL")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const token = (req.headers.get("authorization") || "").replace(/^Bearer\s+/i, "");
  if (!token) return Response.json({ error: "authentication_required" }, { status: 401, headers: cors });

  const admin = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: authData, error: authError } = await admin.auth.getUser(token);
  const user = authData?.user;
  if (authError || !user) {
    return Response.json({ error: "invalid_session" }, { status: 401, headers: cors });
  }

  const { data: entitlement, error } = await admin
    .from("viewer_entitlements")
    .select("trial_started_at,vip_expires_at,last_payment_at,stripe_customer_id,stripe_subscription_id,stripe_subscription_status,stripe_cancel_at_period_end")
    .eq("user_id", user.id)
    .maybeSingle();

  if (error) {
    return Response.json({ error: "viewer_entitlement_unavailable" }, { status: 502, headers: cors });
  }

  const effectiveEntitlement = entitlement ?? {
    trial_started_at: null,
    vip_expires_at: new Date(0).toISOString(),
    last_payment_at: null,
    stripe_customer_id: null,
    stripe_subscription_id: null,
    stripe_subscription_status: null,
    stripe_cancel_at_period_end: false,
  };

  const { data: manualGrants, error: grantsError } = await admin
    .from("viewer_admin_grants")
    .select("created_at,days_granted")
    .eq("viewer_user_id", user.id)
    .order("created_at", { ascending: false })
    .limit(1);

  if (grantsError) {
    return Response.json({ error: "viewer_grants_unavailable" }, { status: 502, headers: cors });
  }

  const latestGrantAt = manualGrants?.[0]?.created_at
    ? Date.parse(manualGrants[0].created_at)
    : 0;
  const lastPaymentAt = effectiveEntitlement.last_payment_at
    ? Date.parse(effectiveEntitlement.last_payment_at)
    : 0;
  const accessSource = !entitlement ? "none" : (latestGrantAt > lastPaymentAt
    ? "manual"
    : (effectiveEntitlement.last_payment_at ? "paid" : "trial"));
  const visibleEntitlement = {
    ...effectiveEntitlement,
    access_source: accessSource,
    manual_grant_at: manualGrants?.[0]?.created_at || null,
  };

  const expiresAt = Date.parse(effectiveEntitlement.vip_expires_at);
  return Response.json({
    user: {
      id: user.id,
      email: user.email || null,
      phone: user.phone || null,
      phoneVerified: Boolean(user.phone_confirmed_at),
      displayName: user.user_metadata?.full_name || "",
    },
    entitlement: visibleEntitlement,
    active: Number.isFinite(expiresAt) && expiresAt > Date.now(),
    serverTime: new Date().toISOString(),
  }, { headers: cors });
});
