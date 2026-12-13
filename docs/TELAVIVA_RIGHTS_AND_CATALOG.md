# TelaViva — Rights & Catalog Governance

## Purpose
This module defines the evidence gate for titles that may be shown as playable in TelaViva. It is an operational control, not a copyright licence and not a substitute for legal review.

## Non-negotiable rule
A TelaViva-created policy, certificate, database record, or company registration does not grant rights in third-party films or series. Never fabricate a licence, authorization, signature, contract, territory, term, or rights holder. A title is not commercially playable merely because TMDB lists it or a URL responds.

## Allowed evidence classes
- `SIGNED_LICENSE`: executed agreement or written authorization from the verified rights holder or authorized distributor. Store the document reference and evidence of the signer's authority.
- `PUBLIC_DOMAIN`: documented public-domain status applicable to the intended territory and use.
- `OPEN_LICENSE`: exact licence and version, source evidence, attribution obligations, commercial-use permission, and any share-alike or other conditions.
- `NOT_VERIFIED`: default state. Metadata may be displayed only if otherwise permitted; playback and subscription inclusion are blocked.

## Required checks before enabling playback
1. Verify the licensor's identity and chain of title / authority to sublicense.
2. Record the work and version covered (film, season, episode, cut, language assets).
3. Record permitted exploitation: SVOD, territory, platforms, term, exclusivity, downloads, marketing, and any restrictions.
4. Confirm separate rights for dubbed audio, subtitles, artwork, trailers, and promotional clips.
5. Confirm the delivery source is supplied or approved by the licensor and is technically safe.
6. Validate that the licence is active for the viewer's territory and date.
7. Preserve the contract/evidence reference and an audit trail of who approved the record.

## Playback gate
The backend must deny playback when evidence is missing, expired, outside territory, outside the permitted business model, or does not cover the requested asset/platform. A reachable URL, successful HTTP response, or TMDB ID is never proof of rights.

## Initial catalog
The existing public-domain starter entries remain subject to individual evidence review and playback testing. Do not expand the playable catalog by scraping unauthorized streaming sites or reusing personal subscription access.

## Commercial launch
Before paid SVOD launch, obtain legal review of contracts, Brazilian regulatory obligations, consumer terms, privacy, taxation, and any applicable ANCINE/CONDECINE requirements. No legal conclusion is made by this technical policy.
