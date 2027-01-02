import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.0";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const reply = (body: unknown, status = 200) =>
  Response.json(body, { status, headers: cors });

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply({ error: "method_not_allowed" }, 405);

  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const token = (req.headers.get("authorization") || "").replace(/^Bearer\s+/i, "");
  if (!url || !serviceKey || !token) return reply({ error: "authentication_required" }, 401);

  const admin = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: authData, error: authError } = await admin.auth.getUser(token);
  const user = authData?.user;
  if (authError || !user) return reply({ error: "invalid_session" }, 401);

  let body: Record<string, unknown>;
  try { body = await req.json(); }
  catch { return reply({ error: "invalid_json" }, 400); }

  if (body.action === "list") {
    const { data, error } = await admin
      .from("viewer_device_slots")
      .select("slot,device_id,device_label,device_name,platform,device_model,room_name,created_at,last_seen_at")
      .eq("user_id", user.id)
      .order("slot", { ascending: true });
    if (error) return reply({ error: "device_list_unavailable" }, 502);
    return reply({ devices: data ?? [] });
  }

  if (body.action === "claim") {
    const deviceId = body.deviceId;
    if (typeof deviceId !== "string" || deviceId.length < 16 || deviceId.length > 128) {
      return reply({ error: "invalid_device_id" }, 400);
    }
    const { data, error } = await admin.rpc("claim_viewer_device_slot", {
      p_user_id: user.id,
      p_device_id: deviceId,
      p_device_name: typeof body.deviceName === "string" ? body.deviceName : "Aparelho",
      p_platform: typeof body.platform === "string" ? body.platform : "unknown",
      p_device_model: typeof body.deviceModel === "string" ? body.deviceModel : null,
    });
    if (error) return reply({ error: "device_registration_failed" }, 502);
    if (data?.ok !== true) {
      return reply({ error: "device_limit_reached", reason: data?.reason ?? "limit_reached" }, 409);
    }
    return reply({ device: data });
  }

  if (body.action === "check") {
    const deviceId = body.deviceId;
    if (typeof deviceId !== "string" || deviceId.length < 16 || deviceId.length > 128) {
      return reply({ error: "invalid_device_id" }, 400);
    }
    const { data, error } = await admin
      .from("viewer_device_slots")
      .update({ last_seen_at: new Date().toISOString() })
      .eq("user_id", user.id)
      .eq("device_id", deviceId)
      .select("slot,device_label")
      .maybeSingle();
    if (error) return reply({ error: "device_check_failed" }, 502);
    if (!data) return reply({ authorized: false, revoked: true }, 403);
    return reply({ authorized: true, slot: data.slot, label: data.device_label });
  }

  if (body.action === "release") {
    const slot = Number(body.slot);
    if (![1, 2, 3].includes(slot)) return reply({ error: "invalid_slot" }, 400);
    const { error } = await admin
      .from("viewer_device_slots")
      .delete()
      .eq("user_id", user.id)
      .eq("slot", slot);
    if (error) return reply({ error: "device_release_failed" }, 502);
    return reply({ released: true, slot });
  }

  return reply({ error: "unsupported_action" }, 400);
});
