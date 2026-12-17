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
- Apex A record `telaviva.dev.br` → `216.24.57.1` is also present in Registro.br, as the user has now explicitly confirmed; this matches the public DNS result.

Do not delete or edit these entries. In particular, preserve the TLSA record until its DANE/TLS implications have been checked against the actual TLS deployment.

## Public DNS snapshot (Google Public DNS, 2026-12-17)
- Apex A: `216.24.57.1` (TTL 3600) — publicly resolves and user confirms the matching A record is present in Registro.br.
- Apex AAAA: no answer observed.
- `www` CNAME: `telaviva-web.onrender.com.` (TTL 3600).
- Authoritative NS: `a.sec.dns.br.` and `b.sec.dns.br.` (Registro.br).
- Apex MX: no answer observed.
- Apex TXT: no answer observed.
- `send` CNAME: `send.forge.rmta.net.`; its target publishes SPF.
- `rsend` CNAME: `rsend-sae1.forge.rmta.net.`; its target publishes SPF.
- `resend._domainkey` TXT: DKIM key is published.
- `receive` CNAME: no answer observed.

The user-provided inventory confirms the apex A record as well as the five entries listed above. Public recursive DNS is not a complete authoritative export. Before any DNS migration, reconcile every remaining record directly in Registro.br, including AAAA, MX, TXT, CAA, TLSA, and service-specific records. Confirm Resend's current required sending/receiving records in its dashboard; do not infer that absent public records are safe to delete.

## TLSA / Cloudflare proxy compatibility — verified documentation review
- The user-provided apex TLSA record is `_443._tcp.telaviva.dev.br` with usage/selector/matching type `3 1 1`.
- Cloudflare documents that only A, AAAA, and CNAME records serving HTTP(S) can be proxied; TLSA itself is not a proxied record.
- When a web record is proxied, TLS terminates at Cloudflare and Cloudflare creates a separate TLS connection to the origin. A DANE-EE TLSA association for the public endpoint can therefore fail for DANE-validating clients if it still identifies the Render/origin key rather than the Cloudflare edge certificate.
- RFC 6698 explicitly warns that TLS-intercepting proxies can cause TLSA certificate associations not to match.
- Decision: do not enable the orange-cloud proxy for the apex while this TLSA record remains unexplained and unvalidated. Keep web records DNS-only during any DNS-only migration, or obtain a deliberate TLSA/DANE redesign and validate it before proxy activation. Do not delete or rewrite TLSA as a shortcut.
- References: https://developers.cloudflare.com/dns/proxy-status/ ; https://developers.cloudflare.com/dns/proxy-status/use-cases/ ; https://datatracker.ietf.org/doc/rfc6698/

## Branch isolation
Compared with production branch `telaviva-native-tv`, `cloudflare-integration-lab` was 21 commits ahead, 0 behind at the time of the original comparison; subsequent isolated integration commits have been added. The diff showed only newly added Cloudflare preparation/workflow/documentation files; no existing production files were modified.

## Rollback / go-no-go
- Do not change nameservers or DNS records yet.
- Do not merge `cloudflare-integration-lab` into `telaviva-native-tv`.
- Current service remains on Render and Registro.br.
- The isolated Worker can be abandoned without changing production by leaving the integration branch unmerged and keeping the existing DNS unchanged.
- A production Cloudflare proxy/CDN cutover remains NO-GO until the complete Registro.br DNS inventory, origin/TLS/DANE checks, mail-provider requirements, and tested rollback procedure are available and separately approved.

## Latest isolated Worker verification — 2026-12-17
- Deployment run `49972001484` completed successfully; Node dependency installation, TypeScript type-check, and Worker deployment all passed.
- `/health` returned `ok: true` and `mode: read-only`.
- `/ready` returned Cloudflare API connected, zone found, and DNS records readable.
- `/origin-check` returned Render upstream HTTP 200 with `text/html; charset=utf-8`.
- Unauthenticated requests to `/v1/zones` returned HTTP 401, confirming the inventory route is protected by the bearer token.
- Pagination input validation is implemented (`page` positive integer; `per_page` bounded to 1–50 for zones and 1–100 for DNS records). Authenticated multi-page retrieval has not yet been exercised because the bearer token must remain private.
- Production comparison against `telaviva-native-tv` shows only nine added integration/workflow/documentation files; no existing production files are modified. Do not merge or change DNS as part of this verification.


## Fixed-zone DNS inventory endpoint — 2026-12-17
- Added protected `GET /v1/telaviva/dns_records?page=1&per_page=100`.
- The endpoint looks up only the exact Cloudflare zone name `telaviva.dev.br`; the caller does not need to supply or discover a zone ID.
- It rejects unauthenticated requests, accepts only GET, validates positive integer page numbers and `per_page` from 1 to 100, and makes Cloudflare API GET requests only.
- It does not create, update, delete, or proxy DNS records. The response is marked `mode: read-only` and includes the Cloudflare DNS-record response for the requested page.
- Initial source commit: `87889888d719f2eb5d1155667ec2992b5395c609`; pagination declaration-order fix: `54d41ead887f75c04fbb89c689fb934e53f77976`.
- Deployment run `49972545826` completed its TypeScript type-check and separate Worker deployment successfully. Live checks confirm `/health`, `/ready`, and `/origin-check` still work; the new endpoint returns HTTP 401 without authorization. Authenticated record retrieval remains untested because the bearer token must remain private.

- Latest isolated Worker verification: `/health` returned `ok: true`; `/ready` confirmed Cloudflare API, exact zone lookup, and DNS read access; `/origin-check` returned Render HTTP 200; unauthenticated `/v1/telaviva/dns_records` returned HTTP 401.


## Public Resend / email DNS checks — 2026-12-17
- Google Public DNS confirms the root domain has no published MX answer. This means Resend inbound receiving is not currently visible as configured at the apex; inbound receiving is optional and requires the exact MX record shown in the Resend dashboard. Do not add it at the apex without confirming that no existing mailbox service would be displaced.
- Google Public DNS confirms no root TXT answer and no `_dmarc.telaviva.dev.br` TXT answer. DMARC is not currently published at the root; Resend recommends adding DMARC after domain verification. Do not invent a policy or publish one without deciding how mail from all legitimate senders is handled.
- The `send` CNAME resolves to Resend's regional sending host, whose SPF TXT is publicly visible. The `rsend` CNAME resolves to the regional feedback host, whose SPF TXT is publicly visible.
- `resend._domainkey.telaviva.dev.br` TXT is publicly visible. The public key value is intentionally not copied into this report.
- `_443._tcp.telaviva.dev.br` TLSA is publicly visible with usage/selector/matching type `3 1 1`. Its digest is intentionally not copied into this report. Keep the record unchanged until the certificate it authenticates and the TLS deployment are verified.
- These are recursive public DNS observations, not a full authoritative export of the Registro.br zone. No DNS record was changed.
- Official Resend references: https://resend.com/docs/add-a-domain and https://resend.com/docs/dashboard/receiving/custom-domains
