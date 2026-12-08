# TelaViva

TelaViva is a cross-platform movie and series discovery app built with Flutter. TMDB supplies catalogue metadata and artwork only; it does not provide film, series or live-event video streams.

## Playback engine

The native Android/iOS/desktop player uses MediaKit with libmpv/FFmpeg for broad container, codec and network-protocol support. It includes:

- MP4, MOV, MKV, WebM, MPEG-TS and other media containers supported by the bundled FFmpeg build.
- HLS and DASH playback where the stream and platform support them.
- Native RTSP/RTP, RTMP variants, UDP/UDPLite, TCP/SCTP, SRT/SRTP, RIST, FTP/FTPS, Icecast, MMSH/MMST and other bundled FFmpeg protocol attempts.
- Native local-file URI playback where Android grants the app access to the file.
- Play/pause, seeking, fullscreen and playback speed.
- Audio-track and subtitle-track selection, external audio/subtitle URLs, and subtitle rendering.
- HLS bitrate policy selection on native platforms.
- A bounded source-open timeout and an in-player retry action for transient network failures.
- Per-source HTTP headers for authorized endpoints that require authentication, a referrer or a custom user agent.

On the web, playback is handled by browser media capabilities. Browser codec support, HLS/DASH support, cross-origin rules and autoplay policies vary. Native protocols such as RTSP and RTMP are not available in ordinary browser playback.

**No player can guarantee compatibility with every source.** DRM-protected services require their own licensed DRM systems and credentials; provider sites can block embedding or require authentication. TelaViva does not bypass DRM, paywalls, access controls or provider restrictions. Playback success depends on the actual stream, codecs, network, headers, permissions and platform.

## Configure authorized playback sources

TelaViva intentionally ships without third-party stream URLs. Configure licensed or self-hosted sources at build time using `TELAVIVA_SOURCES`:

```json
[
  {
    "id": "my-library",
    "name": "My Library",
    "movie": "https://media.example.com/movie/{id}/master.m3u8",
    "tv": "https://media.example.com/tv/{id}/{season}/{episode}/master.m3u8",
    "headers": {
      "Authorization": "Bearer SHORT_LIVED_TOKEN",
      "Referer": "https://media.example.com/"
    }
  }
]
```

Headers are forwarded by the native player to the configured stream server. Do not embed permanent secrets in a distributed client. Use short-lived tokens or a server-side authorization service.

The movie discovery layer searches Wikimedia Commons (Public Domain/CC0), the Library of Congress National Screening Room (records with explicit no-known-restrictions/public-domain/free-use advisories), and Internet Archive (Public Domain/CC0 metadata). Internet Archive discovery retains up to five matching items and now searches a TV episode by its individual episode title; an episode is never reused as every episode of a series. Other archive adapters remain film-only. This does not create access to commercial catalogues or guarantee that every title has an authorized public copy. If a source fails during playback, TelaViva automatically attempts the next source that has not yet failed for that title/episode. These records are candidate sources, not a blanket legal guarantee: the uploader-supplied rights statement and the specific asset's terms must still be checked. The player attempts extensionless HTTP(S) media URLs before falling back to an in-app provider embed. Provider pages remain subject to the provider's own embedding policy.

### Optional provider-page embeds

TelaViva recognizes the EmbedMovies-style provider pages on `myembed.biz` as external iframe players (rather than treating the page URL as a direct MP4/HLS stream). Configure the provider as an explicit source in `TELAVIVA_SOURCES` only after verifying that the provider and each linked title are authorized for your service:

```json
[
  {
    "id": "myembed",
    "name": "MyEmbed · player externo",
    "movie": "https://myembed.biz/filme/{id}",
    "tv": "https://myembed.biz/serie/{id}/{season}/{episode}"
  }
]
```

The `{id}` placeholder is populated with the catalogue item's TMDB ID: TMDB 550 resolves to `https://myembed.biz/filme/550`. A series episode needs all three identifiers: series ID, season and episode; Breaking Bad S01E01 (TMDB 1396) resolves to `https://myembed.biz/serie/1396/1/1`. Although the provider documents IMDb IDs as accepted too, this TelaViva adapter currently supplies TMDB IDs; IMDb-ID lookup/mapping is not yet implemented. Provider embeds load content from a third party; availability, playback controls, cookies, ads, CORS and embedding permissions remain controlled by that provider. This adapter does not extract media URLs, bypass DRM, or grant distribution rights.

## Features

Home spotlight and trending rails; movie/series catalogue; advanced filters; multi-search; detail pages with cast, crew, seasons and episodes; recommendations; watchlist; watched history; continue watching; upcoming episodes; profile settings; random discovery; shareable deep links; configurable playback sources; responsive web, Android and iOS UI.

## Setup

Install Flutter 3.44.8. Copy `.env.example` to `.env` and set either `TMDB_API_READ_ACCESS_TOKEN` (v4 JWT) or `TMDB_API_KEY` (v3 key). Configure only authorized playback endpoints in `TELAVIVA_SOURCES`. Then run:

```sh
flutter pub get
flutter run
flutter build web --release --base-href "/Genese/"
flutter build apk --release
```

Upstream: https://github.com/iamnabink/Freeplix. Its MIT license and copyright notice are retained in LICENSE. See THIRD_PARTY_NOTICES.md for dependency notices. TMDB attribution: This product uses the TMDB API but is not endorsed or certified by TMDB.
