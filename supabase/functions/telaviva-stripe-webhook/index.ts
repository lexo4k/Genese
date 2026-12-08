import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.0";

function toHex(bytes: ArrayBuffer): string {
  return [...new Uint8Array(bytes)].map((v) => v.toString(16).padStart(2, "0")).join("");
}

async function verifySignature(payload: string, signatureHeader: string, secret: string): Promise<boolean> {
  const parts = signatureHeader.split(",").map((part) => part.trim());
  const timestamp = parts.find((part) => part.startsWith("t="))?.slice(2);
  const signatures = parts.filter((part) => part.startsWith("v1=")).map((part) => part.slice(3));
  if (!timestamp || !/^\d+$/.test(timestamp) || signatures.length === 0) return false;
  if (Math.abs(Date.now() / 1000 - Number(timestamp)) > 300) return false;

  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const digest = toHex(await crypto.subtle.sign(
    "HMAC",
    key,
    new TextEncoder().encode(timestamp + "." + payload),
  ));
  return signatures.some((candidate) => {
    if (candidate.length !== digest.length) return false;
    let mismatch = 0;
    for (let i = 0; i < digest.length; i++) mismatch |= digest.charCodeAt(i) ^ candidate.charCodeAt(i);
    return mismatch === 0;
  });
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405 });

  const webhookSecret = Deno.env.get("STRIPE_WEBHOOK_SECRET");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  if (!webhookSecret || !serviceKey || !supabaseUrl) {
    return Response.json({ error: "webhook_not_configured" }, { status: 503 });
  }

  const raw = await req.text();
  const signature = req.headers.get("stripe-signature") || "";
  if (!(await verifySignature(raw, signature, webhookSecret))) {
    return Response.json({ error: "invalid_signature" }, { status: 400 });
  }

  let event: any;
  try { event = JSON.parse(raw); } catch {
    return Response.json({ error: "invalid_payload" }, { status: 400 });
  }

  if (!["checkout.session.completed", "checkout.session.async_payment_succeeded"].includes(event.type)) {
    return Response.json({ received: true });
  }

  const session = event.data?.object;
  if (!session || session.metadata?.application !== "telaviva") {
    return Response.json({ received: true });
  }
  if (session.mode !== "payment" || session.payment_status !== "paid") {
    return Response.json({ received: true });
  }

  const userId = session.client_reference_id || session.metadata?.user_id;
  if (
    typeof userId !== "string" ||
    !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(userId) ||
    session.amount_total !== 1790 ||
    String(session.currency).toLowerCase() !== "brl"
  ) {
    return Response.json({ error: "payment_does_not_match_tela_viva_offer" }, { status: 400 });
  }

  const admin = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data, error } = await admin.rpc("apply_telaviva_payment", {
    p_user_id: userId,
    p_session_id: session.id,
    p_amount_minor: session.amount_total,
    p_currency: session.currency,
  });

  if (error) {
    console.error("Could not apply TelaViva payment", error.code || error.message);
    return Response.json({ error: "entitlement_update_failed" }, { status: 500 });
  }

  return Response.json({ received: true, applied: data === true });
});
