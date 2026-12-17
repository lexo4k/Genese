# TelaViva Cloudflare Control Plane

This Worker is isolated from TelaViva production. It does not change DNS, nameservers, Render, Supabase, Resend, player, catalog, accounts, or payments.

## Read-only endpoints

- GET /health — health check.
- GET /ready — public readiness check for Zone:Read and DNS:Read. Returns only connection status and never exposes DNS record values or zone identifiers.
- GET /origin-check — fetches the fixed Render website origin and returns only HTTP status and content type; it does not proxy or cache visitor traffic.
- GET /v1/zones?page=1&per_page=50 — list zones with pagination (`per_page` 1–50).
- GET /v1/zones/{zone_id}/dns_records?page=1&per_page=100 — list DNS records with pagination (`per_page` 1–100). The Cloudflare response includes pagination metadata so every page can be retrieved.

All endpoints except /health and /ready require Authorization: Bearer <CONTROL_TOKEN>. Non-GET requests are rejected. No write endpoint is implemented.

## Secrets (never commit)

- CONTROL_TOKEN — long random caller credential.
- CLOUDFLARE_API_TOKEN — Cloudflare token limited to Zone:Read and DNS:Read, scoped only to the intended zone.

Do not use the Global API Key. Do not grant DNS:Edit, Zone:Edit, Workers:Edit, or billing permissions.

## Deployment boundary

Do not bind this Worker to telaviva.dev.br or any production hostname. Deploy only as a separate workers.dev Worker after confirming the account and token scope. This directory is not part of the Render production service.

## ChatGPT connection

Deploying this HTTP Worker does not automatically connect it to ChatGPT. Custom MCP connection availability depends on ChatGPT plan/product support. Do not claim ChatGPT is connected until a supported connector is configured and verified.

## Rollback

Disable or delete only this standalone Worker. Leave all TelaViva production DNS and Render settings untouched.
