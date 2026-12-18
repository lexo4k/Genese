import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.0";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405, headers: cors });

  const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
  const stripeSecret = Deno.env.get("STRIPE_SECRET_KEY");
  if (!stripeSecret) {
    return Response.json({ error: "stripe_not_configured" }, { status: 503, headers: cors });
  }

  const token = (req.headers.get("authorization") || "").replace(/^Bearer\s+/i, "");
  if (!token) return Response.json({ error: "authentication_required" }, { status: 401, headers: cors });

  const supabase = createClient(supabaseUrl, anonKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: userData, error: userError } = await supabase.auth.getUser(token);
  const user = userData?.user;
  if (userError || !user) {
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

  const form = new URLSearchParams();
  form.set("mode", "payment");
  form.set("payment_method_types[0]", "card");
  form.set("payment_method_types[1]", "pix");
  form.set("line_items[0][price_data][currency]", "brl");
  form.set("line_items[0][price_data][unit_amount]", "1790");
  form.set("line_items[0][price_data][product_data][name]", "TelaViva VIP — 30 dias");
  form.set("line_items[0][price_data][product_data][description]", "Acesso individual ao TelaViva por mais 30 dias. Pagamento único, sem renovação automática.");
  form.set("line_items[0][quantity]", "1");
  form.set("client_reference_id", user.id);
  form.set("metadata[user_id]", user.id);
  form.set("metadata[application]", "telaviva");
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
    console.error("Stripe Checkout creation failed", result?.error?.type || response.status);
    return Response.json({ error: "checkout_creation_failed" }, { status: 502, headers: cors });
  }

  return Response.json({ url: result.url }, { headers: cors });
});
