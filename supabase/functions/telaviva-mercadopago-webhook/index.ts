import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.0";

function hex(bytes: ArrayBuffer): string {
  return [...new Uint8Array(bytes)].map((v) => v.toString(16).padStart(2, "0")).join("");
}

async function validSignature(dataId: string, requestId: string, signatureHeader: string, secret: string): Promise<boolean> {
  const parts = signatureHeader.split(",").map((part) => part.trim());
  const ts = parts.find((part) => part.startsWith("ts="))?.slice(3);
  const candidates = parts.filter((part) => part.startsWith("v1=")).map((part) => part.slice(3));
  if (!ts || candidates.length === 0 || !requestId || !dataId) return false;
  const manifest = "id:" + dataId.toLowerCase() + ";request-id:" + requestId + ";ts:" + ts + ";";
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const digest = hex(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(manifest)));
  return candidates.some((candidate) => {
    if (candidate.length !== digest.length) return false;
    let mismatch = 0;
    for (let i = 0; i < digest.length; i++) mismatch |= digest.charCodeAt(i) ^ candidate.charCodeAt(i);
    return mismatch === 0;
  });
}

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405 });
  const mpToken = Deno.env.get("MP_ACCESS_TOKEN");
  const webhookSecret = Deno.env.get("MP_WEBHOOK_SECRET");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  if (!mpToken || !webhookSecret || !serviceKey || !supabaseUrl) {
    console.error("TelaViva Mercado Pago webhook missing configuration", {
      mpToken: Boolean(mpToken), webhookSecret: Boolean(webhookSecret),
      serviceKey: Boolean(serviceKey), supabaseUrl: Boolean(supabaseUrl)
    });
    return Response.json({ error: "webhook_not_configured" }, { status: 503 });
  }

  console.info("TV_MP_WEBHOOK_CONFIG_OK", { webhookSecret: Boolean(webhookSecret), accessToken: Boolean(mpToken), serviceRole: Boolean(serviceKey) });

  const url = new URL(req.url);
  let body: any = {};
  try { body = await req.json(); } catch { /* query parameters may carry the event */ }
  const dataId = url.searchParams.get("data.id") || body?.data?.id || body?.id || "";
  const topic = url.searchParams.get("type") || url.searchParams.get("topic") || body?.type || body?.topic || "";
  if (topic && topic !== "payment" && topic !== "payment.updated" && topic !== "payment.created") {
    return Response.json({ received: true, ignored: true });
  }
  console.info("TV_MP_WEBHOOK_RECEIVED", { topic, hasDataId: Boolean(dataId), hasSignature: Boolean(req.headers.get("x-signature")), hasRequestId: Boolean(req.headers.get("x-request-id")) });
  if (!dataId) return Response.json({ error: "missing_payment_id" }, { status: 400 });

  const signature = req.headers.get("x-signature") || "";
  const requestId = req.headers.get("x-request-id") || "";
  if (!(await validSignature(String(dataId), requestId, signature, webhookSecret))) {
    console.error("TV_MP_WEBHOOK_SIGNATURE_INVALID", { hasDataId: Boolean(dataId), hasRequestId: Boolean(requestId), hasSignature: Boolean(signature) });
    return Response.json({ error: "invalid_signature" }, { status: 401 });
  }
  console.info("TV_MP_WEBHOOK_SIGNATURE_VALID");

  let payment: any;
  try {
    const response = await fetch("https://api.mercadopago.com/v1/payments/" + encodeURIComponent(String(dataId)), {
      headers: { Authorization: "Bearer " + mpToken }
    });
    payment = await response.json();
    if (!response.ok) {
      console.error("TelaViva Mercado Pago payment lookup failed", response.status, payment?.message || payment?.error || "unknown");
      return Response.json({ error: "payment_lookup_failed" }, { status: 502 });
    }
  } catch (error) {
    console.error("TelaViva Mercado Pago API request failed", String(error));
    return Response.json({ error: "mercadopago_connection_failed" }, { status: 503 });
  }

  if (payment?.status !== "approved") { console.info("TV_MP_WEBHOOK_PAYMENT_NOT_APPROVED", { status: payment?.status || "unknown" }); return Response.json({ received: true, pending: true }); }
  const externalReference = typeof payment.external_reference === "string" ? payment.external_reference : "";
  const match = /^telaviva\|([0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12})$/i.exec(externalReference);
  const userId = match?.[1];
  const amount = Number(payment.transaction_amount);
  const currency = String(payment.currency_id || "").toUpperCase();
  if (payment.live_mode !== true || !userId || !uuidPattern.test(userId) ||
      !Number.isFinite(amount) || Math.abs(amount - 19.40) > 0.001 || currency !== "BRL") {
    console.error("TelaViva Mercado Pago approved payment rejected by validation", {
      liveMode: payment.live_mode === true, hasUser: Boolean(userId), amount, currency
    });
    return Response.json({ error: "invalid_telaviva_payment" }, { status: 400 });
  }

  const admin = createClient(supabaseUrl, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data, error } = await admin.rpc("apply_telaviva_payment", {
    p_user_id: userId,
    p_session_id: "mercadopago:" + String(payment.id),
    p_amount_minor: 1940,
    p_currency: "brl"
  });
  if (error) {
    console.error("TelaViva Mercado Pago payment application failed", error.code || error.message);
    return Response.json({ error: "payment_application_failed" }, { status: 500 });
  }
  return Response.json({ received: true, recorded: data === true, duplicate: data === false });
});