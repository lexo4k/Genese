export interface Env {
  CONTROL_TOKEN: string;
  CLOUDFLARE_API_TOKEN: string;
}

const json = (data: unknown, status = 200) =>
  new Response(JSON.stringify(data), {
    status,
    headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" },
  });

function authorized(request: Request, env: Env): boolean {
  const supplied = request.headers.get("authorization") ?? "";
  return Boolean(env.CONTROL_TOKEN) && supplied === `Bearer ${env.CONTROL_TOKEN}`;
}

async function cfGet(path: string, env: Env): Promise<Response> {
  return fetch(`https://api.cloudflare.com/client/v4${path}`, {
    method: "GET",
    headers: { authorization: `Bearer ${env.CLOUDFLARE_API_TOKEN}`, accept: "application/json" },
  });
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    if (request.method === "GET" && url.pathname === "/health") {
      return json({ ok: true, service: "telaviva-cloudflare-control", mode: "read-only" });
    }
    if (!authorized(request, env)) return json({ error: "unauthorized" }, 401);
    if (!env.CLOUDFLARE_API_TOKEN) return json({ error: "cloudflare_api_token_not_configured" }, 503);
    if (request.method !== "GET") return json({ error: "read_only_endpoint" }, 405);

    let path: string | null = null;
    if (url.pathname === "/v1/zones") {
      path = `/zones?per_page=50&page=1`;
    } else {
      const match = url.pathname.match(/^\/v1\/zones\/([a-f0-9]{32})\/dns_records$/i);
      if (match) path = `/zones/${match[1]}/dns_records?per_page=100&page=1`;
    }
    if (!path) return json({ error: "not_found" }, 404);

    const upstream = await cfGet(path, env);
    const body = await upstream.json().catch(() => null);
    return json(body ?? { error: "invalid_cloudflare_response" }, upstream.status);
  },
};
