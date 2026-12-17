const json = (data, status = 200) => new Response(JSON.stringify(data), {
  status,
  headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" }
});

export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    if (request.method === "GET" && url.pathname === "/health") {
      return json({ ok: true, service: "telaviva-cloudflare-control-plane", mode: "read-only" });
    }

    if (request.method !== "GET") {
      return json({ error: "read_only", message: "This service does not permit changes." }, 405);
    }

    if (!env.CONTROL_TOKEN || !env.CLOUDFLARE_API_TOKEN) {
      return json({ error: "not_configured", message: "Required secrets are not configured." }, 503);
    }

    const supplied = request.headers.get("authorization") || "";
    if (supplied !== `Bearer ${env.CONTROL_TOKEN}`) {
      return json({ error: "unauthorized" }, 401);
    }

    let endpoint;
    if (url.pathname === "/v1/zones") {
      endpoint = "zones?per_page=50";
    } else {
      const match = url.pathname.match(/^\/v1\/zones\/([a-f0-9]{32})\/dns-records$/i);
      if (!match) return json({ error: "not_found" }, 404);
      endpoint = `zones/${match[1]}/dns_records?per_page=100`;
    }

    const upstream = await fetch(`https://api.cloudflare.com/client/v4/${endpoint}`, {
      headers: { authorization: `Bearer ${env.CLOUDFLARE_API_TOKEN}`, accept: "application/json" }
    });

    const payload = await upstream.json().catch(() => null);
    if (!upstream.ok || !payload?.success) {
      return json({ error: "cloudflare_api_error", status: upstream.status, details: payload?.errors || [] }, 502);
    }

    return json({ success: true, result: payload.result || [], result_info: payload.result_info || null });
  }
};
