# TelaViva Cloudflare preflight — 2026-12-17

Status: read-only validation only. No production DNS, Render, Supabase, Resend, player, catalog, or payment settings were changed.

## Verified production reachability
- `https://telaviva.dev.br/` responds over HTTPS and serves the TelaViva landing page.
- `https://telaviva-web.onrender.com/` responds over HTTPS and serves the same landing page.
- `http://telaviva.dev.br/` redirects to `https://telaviva.dev.br/`.
- `http://telaviva-web.onrender.com/` redirects to its HTTPS URL.
- `https://www.telaviva.dev.br/` redirects to the apex HTTPS domain.
- The HTTP www probe did not return extractable content; its redirect behavior remains unverified.
- The isolated Cloudflare Worker reaches the fixed Render origin with HTTP 200 and HTML content.
- Worker `/ready` confirms Cloudflare Zone:Read and DNS:Read for `telaviva.dev.br`.

## Registro.br advanced DNS table — user-provided snapshot (2026-12-17)
The table shown by the user contains these five entries:
- TXT `resend._domainkey.telaviva.dev.br`: DKIM public key (value intentionally omitted).
- TLSA `_443._tcp.telaviva.dev.br`: `3 1 1` with a SHA-256 certificate association digest (digest intentionally omitted).
- CNAME `rsend.telaviva.dev.br` → `rsend-sae1.forge.rmta.net`.
- CNAME `send.telaviva.dev.br` → `send.forge.rmta.net`.
- CNAME `www.telaviva.dev.br` → `telaviva-web.onrender.com`.

Do not delete or edit these entries. In particular, preserve the TLSA record until its DANE/TLS implications have been checked against the actual TLS deployment.

## Public DNS snapshot (Google Public DNS, 2026-12-17)
- Apex A: `216.24.57.1` (TTL 3600) — publicly resolves, but was not present in the five-row table text supplied by the user. It may be outside the visible table or configured elsewhere; reconcile this directly in Registro.br before any changes.
- Apex AAAA: no answer observed.
- `www` CNAME: `telaviva-web.onrender.com.` (TTL 3600).
- Authoritative NS: `a.sec.dns.br.` and `b.sec.dns.br.` (Registro.br).
- Apex MX: no answer observed.
- Apex TXT: no answer observed.
- `send` CNAME: `send.forge.rmta.net.`; its target publishes SPF.
- `rsend` CNAME: `rsend-sae1.forge.rmta.net.`; its target publishes SPF.
- `resend._domainkey` TXT: DKIM key is published.
- `receive` CNAME: no answer observed.

The Registro.br snapshot is user-provided but may not show every row if the table is scrollable or partially captured. Public recursive DNS is not a complete authoritative export. Before any DNS migration, reconcile every record directly in Registro.br, including A/AAAA, MX, TXT, CAA, TLSA, and service-specific records. Confirm Resend's current required sending/receiving records in its dashboard; do not infer that absent public records are safe to delete.

## Branch isolation
Compared with production branch `telaviva-native-tv`, `cloudflare-integration-lab` is 21 commits ahead, 0 behind at the time of the original comparison. The diff showed only newly added Cloudflare preparation/workflow/documentation files; no existing production files were modified.

## Rollback / go-no-go
- Do not change nameservers or DNS records yet.
- Do not merge `cloudflare-integration-lab` into `telaviva-native-tv`.
- Current service remains on Render and Registro.br.
- The isolated Worker can be abandoned without changing production by leaving the integration branch unmerged and keeping the existing DNS unchanged.
- A production Cloudflare proxy/CDN cutover remains NO-GO until the complete Registro.br DNS inventory, apex A reconciliation, origin/TLS/DANE checks, mail-provider requirements, and tested rollback procedure are available and separately approved.
