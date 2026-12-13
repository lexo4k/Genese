# TelaViva — target OTT architecture and delivery plan

## Architecture principles

- TelaViva owns product logic, identity, catalogue experience, entitlements and client applications.
- Cloud services are replaceable adapters. No business rule should depend on one cloud vendor's proprietary SDK.
- Metadata availability (TMDB/JustWatch) is separate from playback rights and video assets.
- Playback is deny-by-default: no asset is playable without a verified rights record, territory/window check and entitlement.
- Never proxy, scrape, unlock or repackage another streaming service's private playback.
- Secrets remain server-side. Client apps receive short-lived playback grants only.

## Target request path

1. Web/mobile/TV authenticates against TelaViva identity.
2. OTT API resolves profile, plan, device policy and title.
3. Rights service verifies title-level license, BR territory, SVOD/AVOD/TVOD mode and valid dates.
4. Playback session service issues a short-lived session bound to user/profile/device/title.
5. Packaging/origin provides HLS or DASH manifests, audio tracks and subtitles.
6. CDN delivers immutable media segments; signed cookies/URLs or edge token validation enforce session access.
7. Telemetry records player-reported start, errors, bitrate/buffering and completion where native player APIs expose those events.

## Logical components

| Component | Initial implementation | Scale-out target |
|---|---|---|
| Web/app hosting | Existing Render/static deployment | CDN-backed static hosting |
| OTT API | Existing Node media/API + Supabase | Independently scaled API services |
| Identity/database | Existing Supabase Auth/Postgres | Managed Postgres with read replicas |
| Metadata | TMDB | TMDB plus licensed availability feed |
| Rights registry | Existing rights/partner registry | Audited rights-management service |
| Ingest/transcode | FFmpeg/FFprobe worker | Queue-driven worker fleet; managed transcoder if cost-effective |
| Object storage | Persistent media volume today | Private S3-compatible object storage |
| CDN | Not yet configured for protected assets | CloudFront or equivalent, token-protected |
| DRM | Not implemented | Widevine/FairPlay/PlayReady according to device and license |
| Payments | Existing checkout integration requires end-to-end validation | Billing ledger, webhooks, reconciliation and entitlement events |
| Clients | Flutter Web/Android/TV | Same API contracts across clients |

## Environments and release gates

- Separate development, staging and production resources and credentials.
- Infrastructure as code; encrypted remote state and least-privilege deployment roles.
- No secrets in Git, Flutter defines, browser bundles or CI logs.
- Database migrations reviewed and tested before production.
- CI: formatting, static analysis, unit/integration tests, dependency and secret scanning.
- Release: staging deploy, smoke tests, real-device playback, rollback plan, then production.
- Observability: API latency/error rate, ingest queue age, transcode failures, CDN hit ratio, origin egress, playback session starts and cost per viewing hour.

## Non-negotiable production acceptance

- Playback authorization denies missing/expired/out-of-territory rights and expired subscriptions.
- CDN cannot expose paid assets without a valid short-lived playback grant.
- HLS/DASH manifests and all child segments are protected consistently.
- Audio PT-BR and subtitles survive packaging and are selectable in Web, Android and TV players.
- Uploads are authenticated, quota-limited, scanned, and stored privately.
- Backup/restore and disaster-recovery procedures are exercised.
- Load and failover tests are run from Brazil.
- Account, payment, entitlement, cancellation and refund flows are reconciled end-to-end.
- Each app can search, sign in, manage profile, browse, continue, save, and play authorized titles.

## Current blockers that require external action or credentials

- AWS account/billing owner and approval before provisioning billable resources.
- Distributor contracts and title-level rights schedules for SVOD/AVOD/TVOD.
- Partner feed credentials, delivery specifications, approved CDN hosts and DRM requirements.
- Payment provider production credentials and verified webhook flows.
- Custom domain/DNS ownership and certificate validation.
- App-store/TV distribution accounts and device certification where required.

These are not software tasks that can be safely fabricated. Engineering can prepare adapters and deployment definitions, but a production launch cannot be truthfully declared until these external dependencies are supplied and tested.
