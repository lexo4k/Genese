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
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const digest = toHex(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(timestamp + "." + payload)));
  return signatures.some((candidate) => {
    if (candidate.length !== digest.length) return false;
    let mismatch = 0;
    for (let i = 0; i < digest.length; i++) mismatch |= digest.charCodeAt(i) ^ candidate.charCodeAt(i);
    return mismatch === 0;
  });
}

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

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

  const admin = createClient(supabaseUrl, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });

  if (event.type === "invoice.paid") {
    const invoice = event.data?.object;
    const rawSubscription = invoice?.subscription ||
      invoice?.parent?.subscription_details?.subscription || null;
    const subscriptionId = typeof rawSubscription === "string"
      ? rawSubscription
      : rawSubscription?.id || null;
    if (!subscriptionId || typeof invoice?.id !== "string") {
      return Response.json({ received: true, ignored: true });
    }
    const amountPaid = invoice.amount_paid;
    const currency = typeof invoice.currency === "string" ? invoice.currency.toLowerCase() : "";
    if (typeof amountPaid !== "number" || amountPaid <= 0 || currency !== "brl") {
      return Response.json({ received: true, ignored: true });
    }
    const { data: entitlement, error: entitlementError } = await admin
      .from("viewer_entitlements")
      .select("user_id")
      .eq("stripe_subscription_id", subscriptionId)
      .maybeSingle();
    if (entitlementError) {
      console.error("TelaViva invoice lookup failed", entitlementError.code || entitlementError.message);
      return Response.json({ error: "invoice_owner_lookup_failed" }, { status: 500 });
    }
    // Stripe does not guarantee delivery order. If invoice.paid arrives
    // before the subscription-created event links the subscription to the
    // viewer, return 500 so Stripe retries instead of silently losing revenue.
    if (!entitlement?.user_id) {
      console.error("TelaViva invoice owner not linked yet", subscriptionId);
      return Response.json({ error: "invoice_owner_link_pending" }, { status: 500 });
    }

    const paidAt = typeof invoice.status_transitions?.paid_at === "number"
      ? new Date(invoice.status_transitions.paid_at * 1000).toISOString()
      : new Date(event.created * 1000).toISOString();
    const { data, error } = await admin.rpc("record_telaviva_subscription_payment", {
      p_invoice_id: invoice.id,
      p_subscription_id: subscriptionId,
      p_user_id: entitlement.user_id,
      p_amount_minor: amountPaid,
      p_currency: currency,
      p_paid_at: paidAt,
    });
    if (error) {
      console.error("TelaViva invoice payment record failed", error.code || error.message);
      return Response.json({ error: "invoice_payment_record_failed" }, { status: 500 });
    }
    return Response.json({ received: true, recorded: data === true });
  }

  if (event.type === "checkout.session.completed" ||
      event.type === "checkout.session.async_payment_succeeded") {
    const session = event.data?.object;
    const metadata = session?.metadata || {};
    if (session?.mode !== "payment" ||
        metadata.application !== "telaviva" ||
        metadata.payment_type !== "vip_30_days") {
      return Response.json({ received: true, ignored: true });
    }
    // Pix is asynchronous: checkout.session.completed may arrive before
    // payment confirmation. Only the paid state or async success grants VIP.
    if (session.payment_status !== "paid") {
      return Response.json({ received: true, pending: true });
    }
    const userId = metadata.user_id;
    if (typeof userId !== "string" || !uuidPattern.test(userId) ||
        typeof session.id !== "string" ||
        typeof event.id !== "string" || typeof event.created !== "number" ||
        session.amount_total !== 1940 ||
        typeof session.currency !== "string" ||
        session.currency.toLowerCase() !== "brl") {
      return Response.json({ error: "invalid_telaviva_pix_session" }, { status: 400 });
    }
    const paidAt = new Date(event.created * 1000).toISOString();
    const { data, error } = await admin.rpc("apply_telaviva_pix_payment", {
      p_event_id: event.id,
      p_session_id: session.id,
      p_user_id: userId,
      p_amount: session.amount_total,
      p_currency: session.currency.toLowerCase(),
      p_paid_at: paidAt,
    });
    if (error) {
      console.error("TelaViva Pix payment record failed", error.code || error.message);
      return Response.json({ error: "pix_payment_record_failed" }, { status: 500 });
    }
    return Response.json({ received: true, recorded: data === true });
  }

  const supported = new Set([
    "customer.subscription.created",
    "customer.subscription.updated",
    "customer.subscription.deleted",
  ]);
  if (!supported.has(event.type)) return Response.json({ received: true });

  const subscription = event.data?.object;
  const metadata = subscription?.metadata || {};
  const userId = metadata.user_id;
  if (metadata.application !== "telaviva") return Response.json({ received: true });
  if (typeof userId !== "string" || !uuidPattern.test(userId) ||
      typeof subscription?.id !== "string" ||
      typeof subscription?.status !== "string" ||
      typeof event.id !== "string" || typeof event.created !== "number") {
    return Response.json({ error: "invalid_subscription_event" }, { status: 400 });
  }

  const periodEnd = typeof subscription.current_period_end === "number"
    ? new Date(subscription.current_period_end * 1000).toISOString()
    : null;
  if (["active", "trialing", "past_due"].includes(subscription.status) && !periodEnd) {
    return Response.json({ error: "subscription_period_missing" }, { status: 400 });
  }
  const endedAt = typeof subscription.ended_at === "number"
    ? new Date(subscription.ended_at * 1000).toISOString()
    : null;
  const customerId = typeof subscription.customer === "string"
    ? subscription.customer
    : subscription.customer?.id || null;

  const { data, error } = await admin.rpc("sync_telaviva_subscription", {
    p_event_id: event.id,
    p_event_type: event.type,
    p_event_created: event.created,
    p_user_id: userId,
    p_subscription_id: subscription.id,
    p_customer_id: customerId,
    p_status: subscription.status,
    p_current_period_end: periodEnd,
    p_ended_at: endedAt,
    p_cancel_at_period_end: subscription.cancel_at_period_end === true,
  });
  if (error) {
    console.error("TelaViva subscription sync failed", error.code || error.message);
    return Response.json({ error: "subscription_sync_failed" }, { status: 500 });
  }
  return Response.json({ received: true, applied: data === true });
});
