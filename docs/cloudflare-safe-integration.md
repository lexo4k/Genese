# Cloudflare integration — isolated preparation

Status: preparation only. This branch is NOT connected to Render production and must not be deployed automatically.

## Production baseline to preserve
- Website: Render static site `telaviva-web`, branch `telaviva-native-tv`, URL `https://telaviva-web.onrender.com`.
- Media API: Render web service `telaviva-media-source`, branch `telaviva-core-integration`.
- Public domain: `telaviva.dev.br`; current DNS remains managed at Registro.br.
- Supabase remains the authentication/database provider.
- Resend remains the transactional email provider.

## Non-negotiable safety rules
1. Do not change nameservers, A/AAAA/CNAME/MX/TXT records, Render domains, Supabase URLs, or Resend records as part of this preparation.
2. Do not proxy production traffic through Cloudflare until a complete DNS export, origin verification, TLS validation, and rollback procedure exist.
3. Do not put API tokens, service-role keys, signing secrets, or credentials in source control or browser code.
4. Do not add Cloudflare Stream/R2 paid usage or change billing. Free-tier limits must be checked before activation.
5. Do not modify player, catalog, authentication, payment, or media-source behavior for the purpose of adding Cloudflare.
6. All experiments must stay on this branch and use a separate test hostname/account configuration. No Render production deploy.
7. If a change requires the owner to repeat domain, DNS, email, or Supabase setup, stop and redesign it.

## ChatGPT control-plane limitation
A custom MCP connection from ChatGPT requires a ChatGPT plan that supports custom connectors. This repository cannot bypass that product restriction. A standalone API-based agent would be a separate service and may incur OpenAI API charges; do not create or activate one without explicit cost approval.

## Intended staged design
- Stage 0: read-only inventory and backup (completed by creating a backup branch).
- Stage 1: prototype an isolated Cloudflare Worker/MCP-compatible service without production secrets or routes.
- Stage 2: test with a separate Cloudflare test zone and read-only credentials.
- Stage 3: only after explicit approval, add narrowly scoped write permissions and test rollback.
- Stage 4: production DNS/CDN changes are optional and require a separate explicit approval. The existing Render origin remains the fallback.

## Rollback
The production branch `telaviva-native-tv` is not changed by this branch. To abandon this experiment, do not merge or deploy `cloudflare-integration-lab`; continue serving the current Render deployment. The backup branch `backup/telaviva-native-tv-before-cloudflare-20261216` preserves the production branch starting point at the time this work began.
