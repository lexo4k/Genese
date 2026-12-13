# TelaViva OTT Reference Architecture

## Request and playback flow

1. A client authenticates through the Identity service.
2. The client requests a title from the Catalog API.
3. The Playback API evaluates account status, subscription entitlement, title rights, territory, concurrency limits, and device policy.
4. If allowed, the Playback API issues a short-lived playback grant.
5. The CDN accepts media requests only when the grant is valid; origin storage remains private.
6. Playback telemetry reports startup, rendition changes, buffering, errors, and completion.

## Media supply chain

1. An operator registers a title and its rights window, territory, business model, language tracks, and permitted devices.
2. An authorized source asset is ingested into a private quarantine bucket.
3. Automated validation checks the file, codecs, duration, audio tracks, subtitles, and integrity.
4. Encoding workers generate an adaptive bitrate ladder and HLS/DASH outputs.
5. Packaging and DRM steps run according to the license and device requirements.
6. An operator reviews the asset and publishes it.
7. The catalog exposes the title only in eligible territories and playback is gated by the entitlement service.

## Service boundaries

- Edge/BFF: client-facing API aggregation, rate limits, request validation.
- Identity: accounts, sessions, devices, profiles.
- Catalog: title metadata, artwork, search, collections, localization.
- Rights: licenses, territories, windows, permitted business models.
- Entitlements: plans, purchases, subscription state, concurrent streams.
- Billing: checkout, provider webhooks, reconciliation, refunds.
- Playback: authorization, signed manifests/cookies, session control.
- Ingest: upload sessions, source validation, provenance.
- Encoding: job queue, FFmpeg workers, packaging, captions/audio validation.
- Operations: telemetry, audit logs, support tools, incident response.

## Security invariants

- Deny by default.
- No public object-storage buckets for premium media.
- Never trust client-supplied subscription state.
- Never issue long-lived public media URLs.
- Protect manifests and all child segments/keys.
- Keep provider secrets server-side.
- Verify and deduplicate payment webhooks.
- Record an audit trail for rights changes, publication, entitlement grants, and playback authorization.

## Scale strategy

Start with a modular monolith for transactional domains plus separate asynchronous media workers. Split services only when measured scale, independent deployment, or reliability boundaries justify it. Netflix's current microservice topology is a reference, not a sensible day-one requirement for a new small service.
