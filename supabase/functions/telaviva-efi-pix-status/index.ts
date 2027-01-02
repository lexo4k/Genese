import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.0";

const cors = {
  "Access-Control-Allow-Origin": "https://telaviva.dev.br",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
};

function pem(value: string): string {
  return value.replace(/\\r\\n/g, "\n").replace(/\\n/g, "\n").replace(/^\\uFEFF/, "").trim();
}

function fail(status: number, error: string, message: string) {
  return Response.json({ error, message }, {
    status,
    headers: { ...cors, "Cache-Control": "no-store" },
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return fail(405, "method_not_allowed", "Método não permitido.");

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const clientId = Deno.env.get("EFI_PIX_CLIENT_ID") || Deno.env.get("EFI_CLIENT_ID");
  const clientSecret = Deno.env.get("EFI_PIX_CLIENT_SECRET") || Deno.env.get("EFI_CLIENT_SECRET");
  const certificate = Deno.env.get("EFI_CERTIFICATE");
  const privateKey = Deno.env.get("EFI_PRIVATE_KEY");
  if (!supabaseUrl || !anonKey || !serviceKey || !clientId || !clientSecret || !certificate || !privateKey) {
    return fail(503, "efi_pix_not_configured", "A consulta segura da Efí não está configurada.");
  }

  const bearer = (req.headers.get("authorization") || "").replace(/^Bearer\\s+/i, "").trim();
  if (!bearer) return fail(401, "authentication_required", "Entre na sua conta para consultar o Pix.");

  const viewer = createClient(supabaseUrl, anonKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: authData, error: authError } = await viewer.auth.getUser(bearer);
  const user = authData?.user;
  if (authError || !user) return fail(401, "invalid_session", "Sua sessão expirou. Entre novamente.");

  const admin = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: charges, error: chargesError } = await admin
    .from("telaviva_efi_pix_charges")
    .select("txid,amount_minor,status,created_at")
    .eq("user_id", user.id)
    .eq("status", "pending")
    .gte("created_at", new Date(Date.now() - 24 * 60 * 60 * 1000).toISOString())
    .order("created_at", { ascending: false })
    .limit(10);

  if (chargesError) {
    console.error("TV_EFI_PIX_STATUS_CHARGES_FAILED", chargesError.code || "query_failed");
    return fail(503, "pix_status_unavailable", "Não foi possível localizar suas cobranças Pix.");
  }
  if (!charges?.length) {
    return Response.json({ status: "pending", processed: 0 }, {
      headers: { ...cors, "Cache-Control": "no-store" },
    });
  }

  let httpClient: Deno.HttpClient | null = null;
  try {
    httpClient = Deno.createHttpClient({ cert: pem(certificate), key: pem(privateKey) });
    const oauthResponse = await fetch("https://pix.api.efipay.com.br/oauth/token", {
      method: "POST",
      client: httpClient,
      headers: {
        Authorization: "Basic " + btoa(clientId + ":" + clientSecret),
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ grant_type: "client_credentials" }),
    });
    const oauth = await oauthResponse.json().catch(() => ({}));
    if (!oauthResponse.ok || typeof oauth.access_token !== "string") {
      console.error("TV_EFI_PIX_STATUS_OAUTH_FAILED", oauthResponse.status, oauth.error || "oauth_error");
      return fail(502, "efi_authorization_failed", "A Efí não autorizou a consulta do pagamento.");
    }

    let processed = 0;
    for (const item of charges) {
      if (item.amount_minor !== 1940 || typeof item.txid !== "string") continue;
      const response = await fetch(
        "https://pix.api.efipay.com.br/v2/cob/" + encodeURIComponent(item.txid),
        {
          method: "GET",
          client: httpClient,
          headers: {
            Authorization: "Bearer " + oauth.access_token,
            Accept: "application/json",
          },
        },
      );
      const charge = await response.json().catch(() => ({}));
      if (!response.ok) {
        console.warn("TV_EFI_PIX_STATUS_LOOKUP_FAILED", response.status, item.txid);
        continue;
      }
      if (charge.status !== "CONCLUIDA" || Number(charge.valor?.original) !== 19.4) continue;

      const pixEntries = Array.isArray(charge.pix) ? charge.pix : [];
      const payment = pixEntries.find((entry: any) =>
        entry?.txid === item.txid && typeof entry?.endToEndId === "string"
      ) || pixEntries.find((entry: any) => typeof entry?.endToEndId === "string");
      const endToEndId = payment?.endToEndId;
      if (typeof endToEndId !== "string" || !endToEndId) {
        console.warn("TV_EFI_PIX_STATUS_MISSING_END_TO_END", item.txid);
        continue;
      }

      const { data: applied, error: applyError } = await admin.rpc("apply_telaviva_efi_pix_payment", {
        p_txid: item.txid,
        p_end_to_end_id: endToEndId,
        p_amount_minor: 1940,
      });
      if (applyError) {
        console.error("TV_EFI_PIX_STATUS_APPLY_FAILED", applyError.code || "rpc_failed");
        return fail(500, "payment_application_failed", "A Efí confirmou o Pix, mas a liberação do VIP falhou. Tente novamente.");
      }
      if (applied === true) processed++;
    }

    return Response.json({
      status: processed > 0 ? "paid" : "pending",
      processed,
    }, { headers: { ...cors, "Cache-Control": "no-store" } });
  } catch (error) {
    console.error("TV_EFI_PIX_STATUS_EXCEPTION", String(error));
    return fail(502, "efi_pix_status_failed", "Não foi possível consultar a confirmação na Efí agora.");
  } finally {
    try { httpClient?.close(); } catch { /* ignore */ }
  }
});
