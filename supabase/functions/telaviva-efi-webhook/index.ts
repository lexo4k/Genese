import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.0";

function pem(value: string): string { return value.replace(/\\n/g, "\n").trim(); }

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return Response.json({ error: "method_not_allowed" }, { status: 405 });

  const clientId = Deno.env.get("EFI_PIX_CLIENT_ID") || Deno.env.get("EFI_CLIENT_ID");
  const clientSecret = Deno.env.get("EFI_PIX_CLIENT_SECRET") || Deno.env.get("EFI_CLIENT_SECRET");
  const certificate = Deno.env.get("EFI_CERTIFICATE");
  const privateKey = Deno.env.get("EFI_PRIVATE_KEY");
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!clientId || !clientSecret || !certificate || !privateKey || !supabaseUrl || !serviceKey) {
    console.error("TV_EFI_PIX_WEBHOOK_MISSING_CONFIG");
    return Response.json({ error: "webhook_not_configured" }, { status: 503 });
  }

  let body: any;
  try { body = await req.json(); } catch { return Response.json({ error: "invalid_json" }, { status: 400 }); }
  if (!Array.isArray(body?.pix) || body.pix.length === 0) {
    return Response.json({ received: true, processed: 0 });
  }

  let client: Deno.HttpClient | null = null;
  try {
    client = Deno.createHttpClient({ cert: pem(certificate), key: pem(privateKey) });
    const oauthResponse = await fetch("https://pix.api.efipay.com.br/oauth/token", {
      method: "POST", client,
      headers: { Authorization: "Basic " + btoa(clientId + ":" + clientSecret), "Content-Type": "application/json" },
      body: JSON.stringify({ grant_type: "client_credentials" })
    });
    const oauth = await oauthResponse.json().catch(() => ({}));
    if (!oauthResponse.ok || typeof oauth.access_token !== "string") {
      console.error("TV_EFI_PIX_WEBHOOK_OAUTH_FAILED", oauthResponse.status, oauth.error || "oauth_error");
      return Response.json({ error: "efi_authorization_failed" }, { status: 502 });
    }

    const admin = createClient(supabaseUrl, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
    let processed = 0;
    for (const event of body.pix.slice(0, 50)) {
      const txid = typeof event?.txid === "string" ? event.txid : "";
      const endToEndId = typeof event?.endToEndId === "string" ? event.endToEndId : "";
      if (!txid || !endToEndId || txid.length > 35 || endToEndId.length > 40) continue;

      const verifyResponse = await fetch("https://pix.api.efipay.com.br/v2/cob/" + encodeURIComponent(txid), {
        method: "GET", client,
        headers: { Authorization: "Bearer " + oauth.access_token, Accept: "application/json" }
      });
      const charge = await verifyResponse.json().catch(() => ({}));
      if (!verifyResponse.ok || charge.status !== "CONCLUIDA" || Number(charge.valor?.original) !== 19.4) {
        console.warn("TV_EFI_PIX_WEBHOOK_NOT_CONFIRMED", verifyResponse.status, txid, charge.status || "unknown");
        continue;
      }

      const amountMinor = Math.round(Number(charge.valor.original) * 100);
      const { data, error } = await admin.rpc("apply_telaviva_efi_pix_payment", {
        p_txid: txid,
        p_end_to_end_id: endToEndId,
        p_amount_minor: amountMinor
      });
      if (error) {
        console.error("TV_EFI_PIX_PAYMENT_APPLY_FAILED", error.code || error.message);
        return Response.json({ error: "payment_application_failed" }, { status: 500 });
      }
      if (data === true) processed++;
    }

    console.info("TV_EFI_PIX_WEBHOOK_PROCESSED", { received: body.pix.length, processed });
    return Response.json({ received: true, processed });
  } catch (error) {
    console.error("TV_EFI_PIX_WEBHOOK_EXCEPTION", String(error));
    return Response.json({ error: "webhook_processing_failed" }, { status: 502 });
  } finally {
    try { client?.close(); } catch { /* ignore */ }
  }
});