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
  if (!supabaseUrl || !anonKey || !stripeSecret) {
    return Response.json({ error: "billing_not_configured" }, { status: 503, headers: cors });
  }

  const token = (req.headers.get("authorization") || "").replace(/^Bearer\s+/i, "");
  if (!token) return Response.json({ error: "authentication_required" }, { status: 401, headers: cors });
  const supabase = createClient(supabaseUrl, anonKey, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data: authData, error: authError } = await supabase.auth.getUser(token);
  const user = authData?.user;
  if (authError || !user) return Response.json({ error: "invalid_session" }, { status: 401, headers: cors });

  const { data: entitlement, error } = await supabase
    .from("viewer_entitlements")
    .select("stripe_customer_id")
    .eq("user_id", user.id)
    .maybeSingle();
  if (error || !entitlement?.stripe_customer_id) {
    return Response.json({ error: "billing_customer_not_found" }, { status: 404, headers: cors });
  }

  const form = new URLSearchParams();
  form.set("customer", entitlement.stripe_customer_id);
  form.set("return_url", "https://telaviva.dev.br/account");
  const response = await fetch("https://api.stripe.com/v1/billing_portal/sessions", {
    method: "POST",
    headers: { Authorization: "Bearer " + stripeSecret, "Content-Type": "application/x-www-form-urlencoded" },
    body: form,
  });
  const result = await response.json();
  if (!response.ok || typeof result.url !== "string") {
    console.error("Stripe customer portal creation failed", result?.error?.type || response.status);
    return Response.json({ error: "portal_creation_failed", message: "O gerenciamento da assinatura ainda não está disponível." }, { status: 502, headers: cors });
  }
  return Response.json({ url: result.url }, { headers: cors });
});
