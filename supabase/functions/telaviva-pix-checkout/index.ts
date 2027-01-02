import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.0";

const cors = {
  "Access-Control-Allow-Origin": "https://telaviva.dev.br",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin"
};
function pem(value: string): string { return value.replace(/\\r\\n/g, "\n").replace(/\\n/g, "\n").replace(/^\uFEFF/, "").trim(); }
function fail(status: number, error: string, message: string) {
  return Response.json({ error, message }, { status, headers: { ...cors, "Cache-Control": "no-store" } });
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
  const pixKey = (Deno.env.get("EFI_PIX_KEY") || "70658080000152").replace(/[.\\/-]/g, "");

  const missing = [
    ["SUPABASE_URL", supabaseUrl], ["SUPABASE_ANON_KEY", anonKey],
    ["SUPABASE_SERVICE_ROLE_KEY", serviceKey], ["EFI_PIX_CLIENT_ID", clientId],
    ["EFI_PIX_CLIENT_SECRET", clientSecret], ["EFI_CERTIFICATE", certificate],
    ["EFI_PRIVATE_KEY", privateKey], ["EFI_PIX_KEY", pixKey]
  ].filter(([, value]) => !value).map(([name]) => name);
  if (missing.length) {
    console.error("TV_EFI_PIX_MISSING_CONFIG", missing);
    return fail(503, "pix_not_configured", "A integração Pix ainda não está completamente configurada.");
  }

  const bearer = (req.headers.get("authorization") || "").replace(/^Bearer\s+/i, "").trim();
  if (!bearer) return fail(401, "authentication_required", "Entre na sua conta para continuar.");

  const sb = createClient(supabaseUrl!, anonKey!, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: "Bearer " + bearer } }
  });
  const { data: authData, error: authError } = await sb.auth.getUser(bearer);
  const user = authData?.user;
  if (authError || !user) return fail(401, "invalid_session", "Sua sessão expirou. Entre novamente.");

  const { data: entitlement, error: entitlementError } = await sb
    .from("viewer_entitlements")
    .select("user_id,vip_expires_at")
    .eq("user_id", user.id)
    .maybeSingle();
  if (entitlementError) {
    console.error("TV_EFI_PIX_ENTITLEMENT_ERROR", entitlementError.code || "query_failed");
    return fail(502, "vip_status_unavailable", "Não foi possível consultar a validade desta conta. Tente novamente.");
  }
  if (entitlement) {
    const vipExpiresAt = Date.parse(entitlement.vip_expires_at);
    if (!Number.isFinite(vipExpiresAt)) {
      return fail(503, "vip_status_unavailable", "Não foi possível confirmar a validade do seu VIP. Tente novamente.");
    }
    if (vipExpiresAt > Date.now()) {
      return fail(409, "vip_already_active", "Seu acesso TelaViva VIP já está ativo. Nenhuma nova cobrança será gerada enquanto sua validade estiver vigente.");
    }
  }

  let httpClient: Deno.HttpClient | null = null;
  try {
    httpClient = Deno.createHttpClient({ cert: pem(certificate!), key: pem(privateKey!) });
    const oauthResponse = await fetch("https://pix.api.efipay.com.br/oauth/token", {
      method: "POST", client: httpClient,
      headers: { Authorization: "Basic " + btoa(clientId + ":" + clientSecret), "Content-Type": "application/json" },
      body: JSON.stringify({ grant_type: "client_credentials" })
    });
    const oauth = await oauthResponse.json().catch(() => ({}));
    if (!oauthResponse.ok || typeof oauth.access_token !== "string") {
      console.error("TV_EFI_PIX_OAUTH_FAILED", oauthResponse.status, oauth.error || oauth.error_description || "oauth_error");
      return fail(502, "efi_pix_authorization_failed", "A Efí não autorizou a API Pix. Verifique as credenciais Pix e o certificado de produção.");
    }
    const token = oauth.access_token;

    const webhookUrl = "https://yyktbudzdjkjgcrtbeid.supabase.co/functions/v1/telaviva-efi-webhook?ignorar=";
    const webhookResponse = await fetch("https://pix.api.efipay.com.br/v2/webhook/" + encodeURIComponent(pixKey), {
      method: "PUT", client: httpClient,
      headers: { Authorization: "Bearer " + token, "Content-Type": "application/json", Accept: "application/json", "x-skip-mtls-checking": "true" },
      body: JSON.stringify({ webhookUrl })
    });
    if (!webhookResponse.ok) {
      const detail = await webhookResponse.text().catch(() => "");
      console.warn("TV_EFI_PIX_WEBHOOK_REGISTER_FAILED", webhookResponse.status, detail.slice(0, 500));
    }

    const cobResponse = await fetch("https://pix.api.efipay.com.br/v2/cob", {
      method: "POST", client: httpClient,
      headers: { Authorization: "Bearer " + token, "Content-Type": "application/json", Accept: "application/json" },
      body: JSON.stringify({
        calendario: { expiracao: 3600 },
        valor: { original: "19.40" },
        chave: pixKey,
        solicitacaoPagador: "TelaViva Play VIP - 30 dias",
        infoAdicionais: [{ nome: "Pedido", valor: "TelaViva VIP 30 dias" }]
      })
    });
    const cob = await cobResponse.json().catch(() => ({}));
    if (!cobResponse.ok || typeof cob.txid !== "string" || !cob.loc?.id) {
      console.error("TV_EFI_PIX_COB_CREATE_FAILED", cobResponse.status, cob.nome || cob.title || cob.detail || cob.mensagem || "cob_creation_failed");
      return fail(502, "pix_charge_creation_failed", "A Efí não conseguiu criar a cobrança Pix. Nenhuma cobrança foi confirmada.");
    }

    const admin = createClient(supabaseUrl!, serviceKey!, { auth: { persistSession: false, autoRefreshToken: false } });
    const { error: saveError } = await admin.from("telaviva_efi_pix_charges").insert({
      txid: cob.txid, user_id: user.id, amount_minor: 1940, status: "pending"
    });
    if (saveError) {
      console.error("TV_EFI_PIX_CHARGE_SAVE_FAILED", saveError.code || saveError.message);
      return fail(503, "pix_charge_tracking_failed", "A cobrança foi criada, mas o sistema não conseguiu vinculá-la à conta. Não faça o pagamento; solicite uma nova cobrança.");
    }

    const qrResponse = await fetch("https://pix.api.efipay.com.br/v2/loc/" + encodeURIComponent(String(cob.loc.id)) + "/qrcode", {
      method: "GET", client: httpClient,
      headers: { Authorization: "Bearer " + token, Accept: "application/json" }
    });
    const qr = await qrResponse.json().catch(() => ({}));
    const copyPaste = typeof qr.qrcode === "string" && qr.qrcode.length > 0 ? qr.qrcode :
      (typeof cob.pixCopiaECola === "string" ? cob.pixCopiaECola : null);
    const image = typeof qr.imagemQrcode === "string" && qr.imagemQrcode.startsWith("data:image/") ? qr.imagemQrcode : null;

    if (!qrResponse.ok || !copyPaste || !image) {
      console.error("TV_EFI_PIX_QR_FAILED", qrResponse.status, qr.nome || qr.mensagem || "qr_data_missing", {
        hasCopyPaste: Boolean(copyPaste), hasImage: Boolean(image), hasLocation: Boolean(cob.loc?.id)
      });
      return fail(502, "pix_qr_generation_failed", "A cobrança foi criada, mas a Efí não retornou a imagem do QR Code. Não pague por esta tentativa; gere outra cobrança após a correção.");
    }

    console.info("TV_EFI_PIX_QR_CREATED", {
      txid: cob.txid, userId: user.id, amount: 1940, hasImage: true, webhookRegistered: webhookResponse.ok
    });
    return Response.json({
      provider: "efi", payment_method: "pix", charge_id: cob.txid, txid: cob.txid,
      url: typeof qr.linkVisualizacao === "string" ? qr.linkVisualizacao : null,
      pix: {
        available: true, copy_paste: copyPaste, qr_code_image: image,
        qrcode: copyPaste, imagemQrcode: image,
        link_visualizacao: typeof qr.linkVisualizacao === "string" ? qr.linkVisualizacao : null
      },
      amount_minor: 1940, currency: "BRL", expires_in: 3600
    }, { headers: { ...cors, "Cache-Control": "no-store" } });
  } catch (error) {
    console.error("TV_EFI_PIX_CHECKOUT_EXCEPTION", String(error));
    return fail(503, "efi_pix_connection_failed", "Não foi possível concluir a comunicação segura com a Efí. Verifique o certificado e as credenciais da API Pix.");
  } finally {
    try { httpClient?.close(); } catch { /* ignore */ }
  }
});