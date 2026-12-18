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
  if (!supabaseUrl || !anonKey || !stripeSecret || !webhookSecret) {
    return Response.json({ error: "billing_not_configured", message: "A cobrança ainda não está configurada." }, { status: 503, headers: cors });
  }

  const token = (req.headers.get("authorization") || "").replace(/^Bearer\\s+/i, "");
  if (!token) return Response.json({ error: "authentication_required" }, { status: 401, headers: cors });

  const supabase = createClient(supabaseUrl, anonKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: authData, error: authError } = await supabase.auth.getUser(token);
  const user = authData?.user;
  if (authError || !user) {
    return Response.json({ error: "invalid_session" }, { status: 401, headers: cors });
  }

  const { data: entitlement, error: entitlementError } = await supabase
    .from("viewer_entitlements")
    .select("vip_expires_at")
    .eq("user_id", user.id)
    .maybeSingle();

  if (entitlementError || !entitlement) {
    return Response.json({ error: "viewer_entitlement_missing" }, { status: 403, headers: cors });
  }

  // Do not accept live charges until the merchant can accept payments and
  // receive payouts. No recurring subscription is created by this function.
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
  form.set("mode", "payment");
  // Let Stripe use the account's enabled dynamic payment methods. Card is
  // active now; Pix appears automatically after it is enabled in Dashboard.
  form.set("line_items[0][price_data][currency]", "brl");
  form.set("line_items[0][price_data][unit_amount]", "1940");
  form.set("line_items[0][price_data][product_data][name]", "TelaViva VIP — 30 dias");
  form.set("line_items[0][price_data][product_data][description]", "Pagamento único de acesso individual por 30 dias. Sem renovação automática.");
  form.set("line_items[0][quantity]", "1");
  form.set("client_reference_id", user.id);
  form.set("metadata[application]", "telaviva");
  form.set("metadata[user_id]", user.id);
  form.set("metadata[payment_type]", "vip_30_days");
  form.set("payment_intent_data[metadata][application]", "telaviva");
  form.set("payment_intent_data[metadata][user_id]", user.id);
  form.set("payment_intent_data[metadata][payment_type]", "vip_30_days");
  form.set("success_url", "https://telaviva.dev.br/account?payment=success&session_id={CHECKOUT_SESSION_ID}");
  form.set("cancel_url", "https://telaviva.dev.br/account?payment=cancelled");
  if (user.email) form.set("customer_email", user.email);

  const response = await fetch("https://api.stripe.com/v1/checkout/sessions", {
    method: "POST",
    headers: {
      Authorization: "Bearer " + stripeSecret,
      "Content-Type": "application/x-www-form-urlencoded",
    },
    body: form,
  });
  const result = await response.json();
  if (!response.ok || typeof result.url !== "string") {
    console.error("TelaViva one-time checkout failed", result?.error?.type || response.status);
    return Response.json({ error: "checkout_creation_failed", message: "Não foi possível abrir o pagamento agora." }, { status: 502, headers: cors });
  }

  return Response.json({ url: result.url }, { headers: cors });
});
