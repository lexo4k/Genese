# TelaViva — Commercial Content Onboarding

Status: integration preparation only. No commercial license, provider account, or delivery credentials are currently configured.

## Provider pathways

### Vuulr
- Buyer access is intended for acquisition teams to discover titles and negotiate rights with the seller.
- Vuulr is a transaction marketplace, not the distributor and not the media-delivery host.
- After a Deal Memo is agreed, buyer and seller handle invoicing, payment, and content delivery off-platform under the negotiated terms.
- For each acquired title, TelaViva must retain the executed deal memo/contract, rights holder, permitted territory (Brazil), license type (AVOD/FAST, SVOD, or TVOD), start/end dates, language assets, permitted devices/platforms, and delivery instructions.
- Official entry: https://vuulr.com/
- Buyer contracting explanation: https://support.vuulr.com/contracting
- Delivery/payment explanation: https://support.vuulr.com/payment-delivery

### Filmhub
- Filmhub provides a buyer/channel catalog; titles are licensable only when the rights are available for the channel's format and territories.
- A channel account must complete onboarding and become Active before normal deliveries begin.
- Filmhub documents S3 bucket or SFTP as delivery setup options; licensed assets are delivered to the configured destination.
- Each title's Avails must be checked for Brazil and the intended license type (ad-supported, subscription, or transactional), plus the license window.
- Official buyer page: https://filmhub.com/buyers
- Buyer onboarding: https://help.filmhub.com/channel-onboarding-guide
- Title availability/licensing: https://help.filmhub.com/en/articles/3031183-title-discovery-licensing
- Title rights details: https://help.filmhub.com/en/articles/8365280-licensing-title-page

## TelaViva integration requirements

1. Do not enable a title for playback until a signed license or binding deal memo is recorded and reviewed.
2. Store title metadata separately from playback assets. A catalogue listing, poster, screener, or availability result is not a playback authorization.
3. For each title, record: provider and provider title ID/SKU; rights holder and evidence document reference; permitted territory list (must include BR); permitted exploitation model (AVOD/FAST, SVOD, TVOD); license start and expiry timestamps; allowed platforms/devices and concurrency restrictions; languages, audio tracks, subtitle tracks, artwork and synopsis rights; delivery method, asset location, checksum, codec/container, and technical QC status.
4. Ingest delivered masters from provider-approved S3/SFTP or another expressly authorized delivery endpoint. Never scrape screeners or use consumer playback URLs as masters.
5. Store provider credentials only in server-side secrets. Never ship S3/SFTP passwords, API tokens, or permanent authorization headers in the Flutter app.
6. Generate short-lived playback URLs or signed CDN URLs from a backend after checking user entitlement, territory, license window, and title status.
7. Keep an audit trail for contract changes, takedowns, title availability, and playback authorization decisions.

## Proposed technical flow

Provider catalog/acquisition -> rights review and contract record -> provider delivery to controlled S3/SFTP -> ingest worker + checksum + malware scan + media QC -> metadata and asset registry -> transcoding/packaging (HLS and DASH as contract permits) -> private origin/CDN -> backend entitlement and rights-window check -> short-lived playback URL -> TelaViva player.

## Current implementation gap

The current Flutter app's TELAVIVA_SOURCES setting accepts URL templates for playback, but it is not a commercial content ingestion, rights-management, secure delivery, or entitlement system. Do not put provider secrets or permanent media URLs in this client-side build configuration.

## Activation checklist per provider

- [ ] Commercial buyer account approved
- [ ] Brazil rights and intended business model confirmed for each title
- [ ] Contract / Deal Memo executed
- [ ] Delivery endpoint configured (S3/SFTP or provider-approved method)
- [ ] Backend credentials stored as secrets
- [ ] Sample asset received and checksum verified
- [ ] Media QC passed; audio/subtitle tracks mapped
- [ ] Playback packaging and CDN configured
- [ ] Rights-window and territory enforcement tested
- [ ] Title enabled in production only after all checks pass
