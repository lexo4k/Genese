# TelaViva Media Source

Private-origin media ingestion and HLS VOD delivery for content TelaViva is authorized to host or distribute. This service does not discover, scrape, unlock or proxy third-party streaming services.

## What it does

- Registers a movie or episode with a rights reference and explicit operator confirmation.
- Accepts the original media file through an authenticated upload endpoint.
- Uses FFprobe to validate a video stream and FFmpeg to package H.264/AAC HLS VOD.
- Publishes only assets whose processing completed successfully.
- Issues short-lived HMAC-signed playback URLs; child segment URLs inherit the same expiry and signature.
- Exposes a minimal catalogue endpoint for ready assets.

## Run with Docker

Build and run with persistent storage mounted at `/data`:

```sh
docker build -t telaviva-media-source .
docker run --rm -p 8080:8080 -v telaviva-media:/data \
  -e ADMIN_TOKEN="$(openssl rand -hex 32)" \
  -e SIGNING_SECRET="$(openssl rand -hex 32)" \
  -e PUBLIC_BASE_URL="https://media.example.com" \
  telaviva-media-source
```

Put HTTPS in front of the service using a reverse proxy or managed ingress. Keep `ADMIN_TOKEN` and `SIGNING_SECRET` server-side. Never put either secret in the Flutter app or a public build variable. Use a durable volume; this first version stores assets on local persistent disk.

## API

All admin routes require `Authorization: Bearer ADMIN_TOKEN`.

1. Register metadata:

```http
POST /v1/admin/assets/{assetId}
Content-Type: application/json

{
  "title": "Example licensed film",
  "kind": "movie",
  "tmdbId": 12345,
  "synopsis": "",
  "posterUrl": "",
  "audioLanguages": ["pt-BR"],
  "subtitleLanguages": ["pt-BR"],
  "rightsConfirmed": true,
  "rightsReference": "Internal contract / license record identifier"
}
```

2. Upload the authorized source file as the raw request body:

```http
PUT /v1/admin/assets/{assetId}/source
Content-Type: application/octet-stream

<file bytes>
```

3. Browse ready items: `GET /v1/catalog`.

4. Publicly cleared assets are served through stable catalogue routes: movie `/v1/public/movie/{tmdbId}/master.m3u8`; episode `/v1/public/tv/{tmdbId}/{season}/{episode}/master.m3u8`. Only processed assets with a registered rights reference are exposed. These URLs are public: upload only content whose license permits public streaming.

## Production hardening before public launch

- Replace operator-supplied rights confirmation with a verified rights-management workflow and audit trail.
- Add user authentication, entitlement checks, rate limits, upload quotas, malware scanning, and abuse reporting.
- Store originals and HLS outputs in object storage/CDN rather than a single local disk.
- Add multi-bitrate renditions, audio-language preservation, subtitle extraction/sidecar ingestion, thumbnails, and captions.
- Add an authenticated playback-session endpoint that checks subscription/territory/window rights and mints a short-lived signed URL.
- Configure CORS to the exact TelaViva web origin instead of wildcard.
- Add automated tests and real Android/web playback tests.

This service transcodes to H.264/AAC and therefore does not preserve every source audio track or subtitle track yet. It does not implement DRM. The rights reference is an audit field, not legal verification.

## Connect the Flutter app

Build the app with `--dart-define=TELAVIVA_MEDIA_SOURCE_URL=https://media.example.com`. TelaViva then adds its own origin as a playback source for movies and episodes. The source returns 404 until the corresponding authorized asset has been ingested and processed. Keep the media origin URL public, but never put the admin token or signing secret in the Flutter build.
