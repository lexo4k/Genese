# TelaViva OTT Platform

This directory is the clean-room rebuild of TelaViva as an independent OTT product. It is intentionally separate from the existing Flutter app and Render services so the legacy implementation can remain available until the replacement passes acceptance tests.

## Product boundary

TelaViva owns the customer experience, identity, catalog metadata, subscription state, playback authorization, media ingest workflow, encoding orchestration, playback APIs, observability, and device applications.

TelaViva does **not** assume that TMDB, public embeds, provider listings, or third-party subscriptions grant video playback rights. A title becomes playable only after a documented content license and an authorized media asset are attached to it.

## Architecture baseline

- Cloud-native deployment target: AWS (region selected only after cost and latency review).
- API edge: a versioned API gateway/BFF for Web, Android, and Android TV.
- Core domains: Identity, Catalog, Rights, Entitlements, Billing, Playback, Media Ingest, Encoding, and Operations.
- Media: private object storage, asynchronous FFmpeg-based encoding, HLS/DASH packaging, DRM integration where required, and signed playback authorization.
- Delivery: CDN with origin access restricted to the playback authorization layer.
- Data: PostgreSQL for transactional records; Redis for short-lived state/cache; object storage for media and artwork.
- Delivery engineering: CI, infrastructure as code, automated integration tests, staged rollout, metrics, logs, traces, and rollback.

## Local development

Run the supporting services:

```sh
docker compose up -d
```

This compose file is for local development only. It is not a production deployment and must not be exposed to the public internet.

## Release gates

A production release is blocked until all of the following are true:

1. Content rights and territories are recorded and verified.
2. Playback is denied by default and authorized per user, title, device, territory, and subscription.
3. HLS/DASH manifests and every media segment are protected, not only the initial manifest.
4. Billing webhooks are signature-verified and idempotent.
5. Web, Android, and Android TV playback pass real-device tests.
6. Load, security, recovery, and cost tests pass.
7. Production cloud resources and recurring spend have explicit owner approval.

The legacy services must not be deleted until the replacement has passed these gates and the owner approves cutover.
