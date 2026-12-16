import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.0";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
};

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (!["GET", "POST"].includes(req.method)) {
    return Response.json({ error: "method_not_allowed" }, { status: 405, headers: cors });
  }

  const url = Deno.env.get("SUPABASE_URL")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const token = (req.headers.get("authorization") || "").replace(/^Bearer\s+/i, "");
  if (!token) return Response.json({ error: "authentication_required" }, { status: 401, headers: cors });

  const admin = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: authData, error: authError } = await admin.auth.getUser(token);
  const user = authData?.user;
  if (authError || !user?.email) {
    return Response.json({ error: "invalid_session" }, { status: 401, headers: cors });
  }

  const { data: adminRecord, error: adminError } = await admin
    .from("viewer_admins")
    .select("email")
    .eq("email", user.email.toLowerCase())
    .maybeSingle();

  if (adminError || !adminRecord) {
    return Response.json({ error: "admin_access_required" }, { status: 403, headers: cors });
  }

  if (req.method === "GET") {
    const { data: profiles, error: profilesError } = await admin
      .from("viewer_profiles")
      .select("id,display_name,created_at")
      .order("created_at", { ascending: false });

    if (profilesError) {
      return Response.json({ error: "viewer_profiles_unavailable" }, { status: 502, headers: cors });
    }

    // This Supabase project is shared with other apps. Only expose users whose
    // signup trigger created a TelaViva viewer profile.
    const ids = (profiles || []).map((profile: any) => profile.id);
    if (ids.length === 0) return Response.json({ users: [] }, { headers: cors });

    const allUsers: any[] = [];
    for (let page = 1; page <= 10; page++) {
      const { data, error } = await admin.auth.admin.listUsers({ page, perPage: 1000 });
      if (error) return Response.json({ error: "user_list_failed" }, { status: 502, headers: cors });
      allUsers.push(...data.users);
      if (data.users.length < 1000) break;
    }

    const viewerIds = new Set(ids);
    const viewerUsers = allUsers.filter((entry) => viewerIds.has(entry.id));
    const [entitlements, payments, grants] = await Promise.all([
      admin.from("viewer_entitlements").select("user_id,trial_started_at,vip_expires_at,last_payment_at").in("user_id", ids),
      admin.from("viewer_payments").select("user_id,amount_minor,currency,status,paid_at,stripe_session_id").in("user_id", ids).order("paid_at", { ascending: false }),
      admin.from("viewer_admin_grants").select("viewer_user_id,created_at,days_granted").in("viewer_user_id", ids).order("created_at", { ascending: false }),
    ]);

    if (entitlements.error || payments.error || grants.error) {
      return Response.json({ error: "viewer_records_unavailable" }, { status: 502, headers: cors });
    }

    const byProfile = new Map((profiles || []).map((item: any) => [item.id, item]));
    const byEntitlement = new Map((entitlements.data || []).map((item: any) => [item.user_id, item]));
    const byPayments = new Map<string, any[]>();
    for (const payment of payments.data || []) {
      const list = byPayments.get(payment.user_id) || [];
      list.push(payment);
      byPayments.set(payment.user_id, list);
    }
    const byGrants = new Map<string, any[]>();
    for (const grant of grants.data || []) {
      const list = byGrants.get(grant.viewer_user_id) || [];
      list.push(grant);
      byGrants.set(grant.viewer_user_id, list);
    }

    const now = Date.now();
    const users = viewerUsers.map((entry) => {
      const profile: any = byProfile.get(entry.id) || {};
      const entitlement: any = byEntitlement.get(entry.id) || null;
      const expiry = entitlement ? Date.parse(entitlement.vip_expires_at) : 0;
      const userGrants = byGrants.get(entry.id) || [];
      const latestGrantAt = userGrants[0]?.created_at
        ? Date.parse(userGrants[0].created_at)
        : 0;
      const lastPaymentAt = entitlement?.last_payment_at
        ? Date.parse(entitlement.last_payment_at)
        : 0;
      const manualGrantIsCurrent = latestGrantAt > lastPaymentAt;
      return {
        id: entry.id,
        name: profile.display_name || entry.user_metadata?.full_name || "",
        email: entry.email || null,
        phone: entry.phone || null,
        createdAt: entry.created_at || profile.created_at,
        trialStartedAt: entitlement?.trial_started_at || null,
        vipExpiresAt: entitlement?.vip_expires_at || null,
        lastPaymentAt: entitlement?.last_payment_at || null,
        status: expiry > now
          ? (manualGrantIsCurrent ? "manual" : (entitlement?.last_payment_at ? "vip" : "trial"))
          : "expired",
        manualGrantCount: userGrants.length,
        lastManualGrantAt: userGrants[0]?.created_at || null,
        payments: byPayments.get(entry.id) || [],
      };
    });

    return Response.json({ users }, { headers: cors });
  }

  let body: any;
  try { body = await req.json(); } catch {
    return Response.json({ error: "invalid_json" }, { status: 400, headers: cors });
  }
  const viewerId = body?.userId;
  if (typeof viewerId !== "string" ||
      !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(viewerId)) {
    return Response.json({ error: "valid_user_id_required" }, { status: 400, headers: cors });
  }

  const { data: expiry, error } = await admin.rpc("grant_telaviva_viewer_days", {
    p_admin_user_id: user.id,
    p_viewer_user_id: viewerId,
    p_note: String(body.note || "").slice(0, 500),
  });
  if (error) {
    return Response.json({ error: "grant_failed" }, { status: 400, headers: cors });
  }

  return Response.json({ grantedDays: 30, vipExpiresAt: expiry }, { headers: cors });
});
