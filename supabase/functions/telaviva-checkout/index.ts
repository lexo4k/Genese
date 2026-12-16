import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.0";

const cors = {
  "Access-Control-Allow-Origin": "https://telaviva.dev.br",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
};

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return Response.json({ error: "method_not_allowed" }, { status: 405, headers: cors });

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const stripeSecret = Deno.env.get("STRIPE_SECRET_KEY");
  const webhookSecret = Deno.env.get("STRIPE_WEBHOOK_SECRET");
  if (!supabaseUrl || !anonKey || !stripeSecret) {
    return Response.json({ error: "billing_not_configured", message: "A cobrança ainda não está configurada." }, { status: 503, headers: cors });
  }
  // Do not start a live checkout until the signed webhook is configured; otherwise
  // a customer could pay without the VIP entitlement being updated automatically.
  if (!webhookSecret) {
    return Response.json({ error: "billing_webhook_not_configured", message: "A ativação segura das assinaturas está sendo finalizada." }, { status: 503, headers: cors });
  }

  const token = (req.headers.get("authorization") || "").replace(/^Bearer\s+/i, "");
  if (!token) return Response.json({ error: "authentication_required" }, { status: 401, headers: cors });

  const supabase = createClient(supabaseUrl, anonKey, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data: authData, error: authError } = await supabase.auth.getUser(token);
  const user = authData?.user;
  if (authError || !user) return Response.json({ error: "invalid_session" }, { status: 401, headers: cors });

  const { data: entitlement, error: entitlementError } = await supabase
    .from("viewer_entitlements")
    .select("stripe_customer_id,stripe_subscription_id,stripe_subscription_status,vip_expires_at,last_payment_at")
    .eq("user_id", user.id)
    .maybeSingle();

  if (entitlementError || !entitlement) {
    return Response.json({ error: "viewer_entitlement_missing" }, { status: 403, headers: cors });
  }
  if (entitlement.stripe_subscription_id &&
      ["active", "trialing", "past_due", "incomplete"].includes(entitlement.stripe_subscription_status || "")) {
    return Response.json({ error: "subscription_already_exists", message: "Sua assinatura já existe. Use Gerenciar assinatura." }, { status: 409, headers: cors });
  }

  // Do not expose a checkout that cannot accept charges or pay out funds.
  // Stripe onboarding/verification must be completed before customers are
  // sent to a live payment page.
  const accountResponse = await fetch("https://api.stripe.com/v1/account", {
    headers: { Authorization: "Bearer " + stripeSecret },
  });
  const stripeAccount = await accountResponse.json();
  if (!accountResponse.ok ||
      stripeAccount.charges_enabled !== true ||
      stripeAccount.payouts_enabled !== true) {
    return Response.json({
      error: "stripe_verification_pending",
      message: "Os pagamentos estão temporariamente indisponíveis enquanto a Stripe conclui a verificação da conta TelaViva.",
    }, { status: 503, headers: cors });
  }

  const form = new URLSearchParams();
  form.set("mode", "subscription");
  form.set("line_items[0][price]", "price_1Un05CCfMlec2Aknd8JEzXx0");
  form.set("line_items[0][quantity]", "1");
  form.set("client_reference_id", user.id);
  form.set("metadata[application]", "telaviva");
  form.set("metadata[user_id]", user.id);
  form.set("subscription_data[metadata][application]", "telaviva");
  form.set("subscription_data[metadata][user_id]", user.id);
  const nowSeconds = Math.floor(Date.now() / 1000);
  const entitlementExpiry = Math.floor(Date.parse(entitlement.vip_expires_at) / 1000);
  if (Number.isFinite(entitlementExpiry) && entitlementExpiry > nowSeconds) {
    // Stripe requires a timestamp trial_end to be at least 48 hours ahead.
    // If the viewer is in the final 48 hours, preserve access for 48 hours
    // rather than charging before the current free/manual entitlement expires.
    form.set(
      "subscription_data[trial_end]",
      String(Math.max(entitlementExpiry, nowSeconds + 48 * 60 * 60)),
    );
  } else {
    // The free/manual access has already expired: override the Price's
    // default seven-day trial so there is no second free period.
    form.set("subscription_data[trial_end]", "now");
  }
  form.set("subscription_data[trial_settings][end_behavior][missing_payment_method]", "cancel");
  form.set("success_url", "https://telaviva.dev.br/account?billing=success");
  form.set("cancel_url", "https://telaviva.dev.br/account?billing=cancelled");
  if (entitlement.stripe_customer_id) {
    form.set("customer", entitlement.stripe_customer_id);
  } else if (user.email) {
    form.set("customer_email", user.email);
  }

  const response = await fetch("https://api.stripe.com/v1/checkout/sessions", {
    method: "POST",
    headers: { Authorization: "Bearer " + stripeSecret, "Content-Type": "application/x-www-form-urlencoded" },
    body: form,
  });
  const result = await response.json();
  if (!response.ok || typeof result.url !== "string") {
    console.error("Stripe subscription checkout failed", result?.error?.type || response.status);
    return Response.json({ error: "checkout_creation_failed", message: "Não foi possível abrir a assinatura agora." }, { status: 502, headers: cors });
  }
  return Response.json({ url: result.url }, { headers: cors });
});
