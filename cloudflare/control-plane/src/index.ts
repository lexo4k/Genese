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
    if (request.method === "GET" && url.pathname === "/origin-check") {
      try {
        const origin = await fetch("https://telaviva-web.onrender.com/", {
          method: "GET",
          redirect: "follow",
          signal: AbortSignal.timeout(10000),
        });
        const result = {
          ok: origin.ok,
          origin: "render",
          upstream_status: origin.status,
          content_type: origin.headers.get("content-type") ?? "unknown",
        };
        await origin.body?.cancel();
        return json(result, origin.ok ? 200 : 502);
      } catch {
        return json({ ok: false, origin: "render", error: "origin_unreachable_or_timeout" }, 502);
      }
    }
    if (request.method === "GET" && url.pathname === "/ready") {
      if (!env.CLOUDFLARE_API_TOKEN) return json({ ok: false, cloudflare_api: "missing" }, 503);
      const upstream = await cfGet("/zones?name=telaviva.dev.br&per_page=1", env);
      const body = await upstream.json().catch(() => null) as { success?: boolean; result?: Array<{ id?: string }> } | null;
      if (!upstream.ok || body?.success !== true) {
        return json({ ok: false, cloudflare_api: "rejected", status: upstream.status }, 502);
      }
      const zone = Array.isArray(body.result) ? body.result[0] : undefined;
      if (!zone?.id) {
        return json({ ok: true, cloudflare_api: "connected", zone_found: false, dns_api: "not_checked" });
      }
      const dns = await cfGet(`/zones/${zone.id}/dns_records?per_page=1&page=1`, env);
      const dnsBody = await dns.json().catch(() => null) as { success?: boolean; result?: unknown[] } | null;
      if (!dns.ok || dnsBody?.success !== true) {
        return json({ ok: false, cloudflare_api: "connected", zone_found: true, dns_api: "rejected", status: dns.status }, 502);
      }
      return json({
        ok: true,
        cloudflare_api: "connected",
        zone_found: true,
        dns_api: "connected",
        dns_records_readable: true,
      });
    }
    if (!authorized(request, env)) return json({ error: "unauthorized" }, 401);
    if (!env.CLOUDFLARE_API_TOKEN) return json({ error: "cloudflare_api_token_not_configured" }, 503);
    if (request.method !== "GET") return json({ error: "read_only_endpoint" }, 405);

    const page = Number(url.searchParams.get("page") ?? "1");
    if (!Number.isSafeInteger(page) || page < 1) {
      return json({ error: "invalid_page", expected: "positive_integer" }, 400);
    }

    if (url.pathname === "/v1/telaviva/dns_records") {
      const perPage = Number(url.searchParams.get("per_page") ?? "100");
      if (!Number.isSafeInteger(perPage) || perPage < 1 || perPage > 100) {
        return json({ error: "invalid_per_page", expected: "integer_1_to_100" }, 400);
      }
      const zoneResponse = await cfGet("/zones?name=telaviva.dev.br&per_page=1", env);
      const zoneBody = await zoneResponse.json().catch(() => null) as {
        success?: boolean;
        result?: Array<{ id?: string; name?: string }>;
      } | null;
      if (!zoneResponse.ok || zoneBody?.success !== true) {
        return json({ error: "zone_lookup_failed", status: zoneResponse.status }, 502);
      }
      const zone = Array.isArray(zoneBody.result)
        ? zoneBody.result.find((item) => item.name === "telaviva.dev.br" && typeof item.id === "string")
        : undefined;
      if (!zone?.id) return json({ error: "telaviva_zone_not_found" }, 404);

      const recordsResponse = await cfGet(
        `/zones/${zone.id}/dns_records?per_page=${perPage}&page=${page}`,
        env,
      );
      const recordsBody = await recordsResponse.json().catch(() => null);
      if (!recordsResponse.ok) {
        return json({ error: "dns_records_lookup_failed", status: recordsResponse.status }, 502);
      }
      return json({
        zone: "telaviva.dev.br",
        mode: "read-only",
        records: recordsBody,
      });
    }

    let path: string | null = null;
    if (url.pathname === "/v1/zones") {
      const perPage = Number(url.searchParams.get("per_page") ?? "50");
      if (!Number.isSafeInteger(perPage) || perPage < 1 || perPage > 50) {
        return json({ error: "invalid_per_page", expected: "integer_1_to_50" }, 400);
      }
      path = `/zones?per_page=${perPage}&page=${page}`;
    } else {
      const match = url.pathname.match(/^\/v1\/zones\/([a-f0-9]{32})\/dns_records$/i);
      if (match) {
        const perPage = Number(url.searchParams.get("per_page") ?? "100");
        if (!Number.isSafeInteger(perPage) || perPage < 1 || perPage > 100) {
          return json({ error: "invalid_per_page", expected: "integer_1_to_100" }, 400);
        }
        path = `/zones/${match[1]}/dns_records?per_page=${perPage}&page=${page}`;
      }
    }
    if (!path) return json({ error: "not_found" }, 404);

    const upstream = await cfGet(path, env);
    const body = await upstream.json().catch(() => null);
    return json(body ?? { error: "invalid_cloudflare_response" }, upstream.status);
  },
};