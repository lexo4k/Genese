import "jsr:@supabase/functions-js/edge-runtime.d.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const DEFAULT_PIN = "0000";
const LEGACY_DEFAULT_PIN = "400000";
const ITERATIONS = 210000;

function json(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });
}
function toHex(bytes: Uint8Array): string {
  return Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
}
function fromHex(hex: string): Uint8Array {
  const out = new Uint8Array(hex.length / 2);
  for (let i = 0; i < out.length; i++) out[i] = parseInt(hex.slice(i * 2, i * 2 + 2), 16);
  return out;
}
async function hashPin(pin: string, saltHex: string): Promise<string> {
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(pin), "PBKDF2", false, ["deriveBits"]);
  const bits = await crypto.subtle.deriveBits(
    { name: "PBKDF2", hash: "SHA-256", salt: fromHex(saltHex), iterations: ITERATIONS }, key, 256,
  );
  return toHex(new Uint8Array(bits));
}
function safeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Método não permitido." }, 405);

  const url = Deno.env.get("SUPABASE_URL") ?? "";
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ?? "";
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? Deno.env.get("SUPABASE_SECRET_KEY") ?? "";
  const authorization = req.headers.get("authorization") ?? "";
  const token = authorization.replace(/^Bearer\s+/i, "");
  if (!url || !anonKey || !serviceKey || !token) return json({ error: "Sessão inválida." }, 401);

  const authResponse = await fetch(`${url}/auth/v1/user`, { headers: { apikey: anonKey, Authorization: `Bearer ${token}` } });
  if (!authResponse.ok) return json({ error: "Entre novamente na sua conta." }, 401);
  const authUser = await authResponse.json();
  const userId = authUser?.id;
  if (typeof userId !== "string") return json({ error: "Conta não identificada." }, 401);

  let body: Record<string, unknown>;
  try { body = await req.json(); } catch { return json({ error: "Dados inválidos." }, 400); }
  const action = body.action;
  const pin = typeof body.pin === "string" ? body.pin : "";
  if (!/^\d{4}$/.test(pin)) return json({ error: "O código precisa ter 4 números." }, 400);

  const restHeaders = {
    apikey: serviceKey, Authorization: `Bearer ${serviceKey}`,
    "Content-Type": "application/json", Prefer: "return=representation",
  };
  const query = `${url}/rest/v1/telaviva_adult_pin?user_id=eq.${encodeURIComponent(userId)}&select=user_id,pin_hash,pin_salt,failed_attempts,locked_until`;
  const read = await fetch(query, { headers: restHeaders });
  if (!read.ok) return json({ error: "Não foi possível validar o código." }, 503);
  const rows = await read.json();
  let row = Array.isArray(rows) ? rows[0] : null;

  if (!row) {
    const salt = toHex(crypto.getRandomValues(new Uint8Array(16)));
    const hash = await hashPin(DEFAULT_PIN, salt);
    const create = await fetch(`${url}/rest/v1/telaviva_adult_pin`, {
      method: "POST",
      headers: { ...restHeaders, Prefer: "resolution=ignore-duplicates,return=representation" },
      body: JSON.stringify({ user_id: userId, pin_hash: hash, pin_salt: salt }),
    });
    if (!create.ok) return json({ error: "Não foi possível iniciar o bloqueio da área." }, 503);
    const reread = await fetch(query, { headers: restHeaders });
    const freshRows = await reread.json();
    row = Array.isArray(freshRows) ? freshRows[0] : null;
    if (!row) return json({ error: "Não foi possível iniciar o bloqueio da área." }, 503);
  }

  const lockedUntil = row.locked_until ? Date.parse(row.locked_until) : 0;
  if (lockedUntil > Date.now()) {
    const seconds = Math.ceil((lockedUntil - Date.now()) / 1000);
    return json({ error: `Muitas tentativas. Tente novamente em ${Math.ceil(seconds / 60)} minuto(s).` }, 429);
  }

  let suppliedHash = await hashPin(pin, row.pin_salt);
  let valid = safeEqual(suppliedHash, row.pin_hash);

  // Migrate only accounts still using the old built-in default. Custom PINs remain untouched.
  if (!valid && action === "verify" && pin === DEFAULT_PIN) {
    const legacyHash = await hashPin(LEGACY_DEFAULT_PIN, row.pin_salt);
    if (safeEqual(legacyHash, row.pin_hash)) {
      const salt = toHex(crypto.getRandomValues(new Uint8Array(16)));
      const migratedHash = await hashPin(DEFAULT_PIN, salt);
      const migrated = await fetch(`${url}/rest/v1/telaviva_adult_pin?user_id=eq.${encodeURIComponent(userId)}`, {
        method: "PATCH", headers: restHeaders,
        body: JSON.stringify({ pin_hash: migratedHash, pin_salt: salt, failed_attempts: 0, locked_until: null, updated_at: new Date().toISOString() }),
      });
      if (!migrated.ok) return json({ error: "Não foi possível atualizar o código padrão." }, 503);
      suppliedHash = migratedHash;
      valid = true;
    }
  }

  if (action === "verify") {
    if (!valid) {
      const attempts = Number(row.failed_attempts ?? 0) + 1;
      const lock = attempts >= 5 ? new Date(Date.now() + 15 * 60 * 1000).toISOString() : null;
      await fetch(`${url}/rest/v1/telaviva_adult_pin?user_id=eq.${encodeURIComponent(userId)}`, {
        method: "PATCH", headers: restHeaders,
        body: JSON.stringify({ failed_attempts: Math.min(attempts, 5), locked_until: lock, updated_at: new Date().toISOString() }),
      });
      return json({ error: "Código incorreto." }, 403);
    }
    await fetch(`${url}/rest/v1/telaviva_adult_pin?user_id=eq.${encodeURIComponent(userId)}`, {
      method: "PATCH", headers: restHeaders,
      body: JSON.stringify({ failed_attempts: 0, locked_until: null, updated_at: new Date().toISOString() }),
    });
    return json({ ok: true });
  }

  if (action === "change") {
    let authTime = 0;
    try {
      const payload = token.split(".")[1].replace(/-/g, "+").replace(/_/g, "/");
      const decoded = JSON.parse(atob(payload.padEnd(Math.ceil(payload.length / 4) * 4, "=")));
      authTime = Number(decoded.auth_time ?? 0);
    } catch {
      return json({ error: "Não foi possível confirmar a autenticação pelo e-mail." }, 401);
    }
    if (!authTime || Date.now() / 1000 - authTime > 10 * 60) {
      return json({ error: "Confirme o código enviado ao seu e-mail antes de alterar o PIN." }, 403);
    }
    if (typeof authUser.email !== "string" || !authUser.email_confirmed_at) {
      return json({ error: "A conta precisa ter um e-mail confirmado." }, 403);
    }
    const newPin = typeof body.newPin === "string" ? body.newPin : "";
    if (!valid) return json({ error: "Código atual incorreto." }, 403);
    if (!/^\d{4}$/.test(newPin)) return json({ error: "O novo código precisa ter 4 números." }, 400);
    if (newPin === pin) return json({ error: "Escolha um código diferente do atual." }, 400);
    const salt = toHex(crypto.getRandomValues(new Uint8Array(16)));
    const hash = await hashPin(newPin, salt);
    const update = await fetch(`${url}/rest/v1/telaviva_adult_pin?user_id=eq.${encodeURIComponent(userId)}`, {
      method: "PATCH", headers: restHeaders,
      body: JSON.stringify({ pin_hash: hash, pin_salt: salt, failed_attempts: 0, locked_until: null, updated_at: new Date().toISOString() }),
    });
    if (!update.ok) return json({ error: "Não foi possível alterar o código." }, 503);
    return json({ ok: true });
  }
  return json({ error: "Ação inválida." }, 400);
});