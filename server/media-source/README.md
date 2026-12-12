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

## Unified partner catalogue manifest

TelaViva supports one portable JSON manifest for the complete set of imported partner titles. The example structure is in `catalog-manifest.example.json`. Each row identifies its provider, movie/episode ID, Brazil territory, business model, authorized HTTPS playback URL, audio/subtitle languages, validity window, and rights reference. A series can have one row per episode; several sources for the same TMDB title are separate rows with different provider/source IDs.

- Export the current complete manifest: authenticated `GET /v1/admin/catalog/manifest`.
- Import a manifest: authenticated `POST /v1/admin/catalog/manifest` with the JSON body from the example.
- The importer validates each provider's configured CDN allowlist and the title's rights/territory fields. It reports imported and rejected counts per provider.
- The public `GET /v1/catalog` combines ready first-party assets and eligible partner titles. The player resolves sources for the exact movie or episode ID.

The manifest is a single interchange file; the service stores validated title records separately under its data directory so one update does not overwrite unrelated titles. An empty manifest means no provider title records have actually been delivered yet. The schema does not fabricate media URLs, rights records, feed credentials, or titles. Feed URL/token/host configuration still comes from each distributor's real delivery agreement and is saved through the admin provider configuration endpoint.

## SoFast and O2 Play partner catalog feeds

The media origin accepts a normalized partner feed after the provider has supplied its feed/API credentials and delivery specification. The importer is deliberately server-side: provider credentials and stream URLs are never compiled into the Flutter APK.

Configure the exact HTTPS CDN hostnames authorized by each provider:

```sh
SOFAST_STREAM_HOSTS=cdn.provider.example,video.provider.example
O2PLAY_STREAM_HOSTS=delivery.partner.example
SOFAST_CATALOG_FEED_URL=https://feed.provider.example/catalog.json
SOFAST_API_TOKEN=server-side-secret
SOFAST_FEED_HOSTS=feed.provider.example
O2PLAY_CATALOG_FEED_URL=https://feed.partner.example/catalog.json
O2PLAY_API_TOKEN=server-side-secret
O2PLAY_FEED_HOSTS=feed.partner.example
```

When the provider supplies a normalized JSON feed endpoint, trigger a server-side pull with `POST /v1/admin/partners/sofast/sync` or `POST /v1/admin/partners/o2play/sync`. The service reads the feed URL, bearer token and feed-host allowlist from server environment variables. Alternatively, push a normalized provider delivery to the catalog endpoint:

```http
POST /v1/admin/partners/sofast/catalog
Authorization: Bearer ADMIN_TOKEN
Content-Type: application/json

{
  "items": [{
    "id": "sofast-film-001",
    "providerAssetId": "provider-reference",
    "tmdbId": 12345,
    "kind": "movie",
    "title": "Licensed film title",
    "synopsis": "Synopsis supplied by the provider",
    "posterUrl": "https://artwork.example/poster.jpg",
    "businessModel": "AVOD",
    "territories": ["BR"],
    "validFrom": "2026-01-01T00:00:00Z",
    "validUntil": "2027-01-01T00:00:00Z",
    "format": "hls",
    "playbackUrl": "https://cdn.provider.example/title/master.m3u8",
    "audioLanguages": ["pt-BR"],
    "subtitleLanguages": ["pt-BR"],
    "rightsConfirmed": true,
    "rightsReference": "provider contract / title rights schedule reference"
  }]
}
```

Use `/v1/admin/partners/o2play/catalog` for O2 Play deliveries with the same normalized schema. Series episodes use `kind: "episode"`, plus `seasonNumber` and `episodeNumber`. Each record must include Brazil territory, a valid rights window, an internal rights reference and an HTTPS HLS, MP4, DASH or WebM URL hosted on the provider's configured allowlist. The feed may use `playbackUrl`, `fileUrl` or `downloadUrl`; signed URLs are preserved for the player redirect. The importer returns per-record errors instead of silently accepting malformed entries.

Imported metadata appears in `GET /v1/catalog`. The player can also request `GET /v1/public/movie/{tmdbId}/sources` or `GET /v1/public/tv/{tmdbId}/{season}/{episode}/sources` to list every healthy, rights-cleared AVOD/FVOD partner source for that exact title. Each returned opaque source ID can be opened through the matching `/sources/{sourceId}/master.m3u8` route, which revalidates availability and redirects to the provider's authorized playback URL. The Flutter watch screen displays each returned partner as its own source option; MyEmbed remains the initial source. Raw CDN URLs and partner credentials are not included in the source-list response. SVOD and TVOD entries remain catalogued but are not exposed through the public playback route until account entitlements and purchase/subscription checks are implemented. The SoFast and O2 Play feeds are not public APIs: their actual schema, credentials, permitted CDN hosts and title rights must be supplied through the commercial onboarding/delivery process. This adapter is ready for that provider handoff; it does not claim a live provider connection before credentials and a real feed have been configured.

## Generic partner adapter

In addition to the legacy SoFast and O2 Play names, the same server-side adapter now accepts any partner slug matching `[a-z0-9][a-z0-9_-]{1,39}`. This lets TelaViva onboard additional providers without another app release:

- `POST /v1/admin/partners/{provider}/config` — save the partner's HTTPS feed URL, bearer token, feed-host allowlist and stream/CDN allowlist.
- `POST /v1/admin/partners/{provider}/sync` — securely pull and validate that provider's feed.
- `POST /v1/admin/partners/{provider}/catalog` — push a normalized catalog using the same rights and territory validation.
- `GET /v1/partners/status` — see configured providers and imported playable-title counts.

The normalized feed schema is the same as the SoFast/O2 Play example above. Each provider must supply its own real feed credentials, permitted CDN hostnames, title-level Brazil rights, and playback URLs. The adapter deliberately does not guess endpoints or fabricate credentials. AVOD/FVOD titles can be resolved by the public player; SVOD/TVOD require account authentication and entitlement/billing integration before playback is enabled. No DRM is bypassed.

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


## Administraçao de feeds e títulos importados

Com o token administrativo no cabeçalho `Authorization: Bearer ADMIN_TOKEN`:

- Configure ou atualize um feed: `POST /v1/admin/partners/sofast/config` ou `POST /v1/admin/partners/o2play/config`.
- Corpo: `{"feedUrl":"https://feed.example/catalog.json","apiToken":"...","feedHosts":["feed.example"],"streamHosts":["cdn.example"]}`.
- A configuração é gravada em `/data/partner-feed-config.json` com permissões restritas. Variáveis de ambiente existentes têm precedência.
- Execute a sincronização: `POST /v1/admin/partners/sofast/sync` ou `POST /v1/admin/partners/o2play/sync`.
- Consulte o inventário administrativo importado: `GET /v1/admin/partners/titles`.
- O painel público continua em `GET /v1/catalog`; credenciais, URLs privadas e referências contratuais não são retornadas.

A configuração exige os dados reais fornecidos pelo parceiro. O formulário/API não cria credenciais nem inventa feeds. Monte o armazenamento persistente do serviço em `/data` para preservar configurações e títulos após reinicializações.


## Portal de criadores e registro de direitos

- Portal público de submissão: `GET /creators`.
- Envio de uma proposta: `POST /v1/creators/submissions`. Exige dados do criador/titular, link HTTPS para evidência, território BR, modelos de negócio e declaração expressa.
- Painel administrativo de análise: `GET /admin/rights`.
- Lista administrativa: `GET /v1/admin/rights/submissions` (Bearer ADMIN_TOKEN).
- Decisão administrativa: `POST /v1/admin/rights/{submissionId}/review` com `{"decision":"approved|needs_changes|rejected","note":"..." }` (Bearer ADMIN_TOKEN).
- O cadastro de um ativo exige `rightsSubmissionId` de uma submissão aprovada e título/tipo idênticos. A declaração enviada pelo criador não aprova a licença automaticamente.
- Depois da aprovação, a equipe cadastra o ativo em `POST /v1/admin/assets/{assetId}` com `rightsSubmissionId`, `tmdbId`, `title`, `kind` e metadados; em seguida envia o master em `PUT /v1/admin/assets/{assetId}/source`.
- O catálogo e o playback local só aceitam ativos prontos vinculados a direitos aprovados para Brasil e AVOD/FVOD. SVOD/TVOD ainda exigem autenticação, entitlement e cobrança antes de habilitar playback.

As submissões são armazenadas em `DATA_DIR/rights/submissions.json` no volume persistente. O endpoint de envio permanece bloqueado até `PERSISTENT_STORAGE_CONFIRMED=true`; só configure essa variável depois de montar e testar um volume persistente em `/data` no Render. Esta primeira entrega registra declarações e evidências para revisão humana; ela não verifica autenticidade de contratos automaticamente, não substitui análise jurídica e não fornece upload de master no portal público. O acesso administrativo deve usar HTTPS e o token deve permanecer somente no servidor.


## Áudio multilíngue e prioridade PT-BR

No envio de um master autorizado, o serviço consulta os metadados reais de cada faixa de áudio com FFprobe. O processamento gera um HLS master com rendições de áudio selecionáveis, preservando todas as faixas de áudio detectadas (transcodificadas para AAC estéreo nesta versão). A faixa identificada explicitamente como `pt-BR` recebe prioridade e é marcada como padrão; português genérico e `pt-PT` não são rotulados incorretamente como dublagem brasileira. O catálogo expõe `audioTracks` e `audioLanguages` com base no arquivo processado, não apenas na declaração do formulário.

Os manifests HLS reescrevem também os atributos `URI` dos grupos de áudio, incluindo os tokens de reprodução temporários, para que as playlists alternativas não falhem ao serem selecionadas. A seleção automática no player continua condicionada aos metadados de idioma fornecidos no arquivo original; faixas sem tags corretas aparecem como idioma não identificado e não são anunciadas como PT-BR.

## StreamBetter audio versions (server-side)

The app can request StreamBetter-hosted audio variants for the exact TMDB movie or episode. The adapter accepts only provider responses explicitly labelled `audio: "dublado"` or `audio: "legendado"`, with an HTTPS MP4 URL and a future `expires_at`. It does not scrape the embed, proxy third-party streams, or bypass DRM.

Configure the StreamBetter secret API key on the Render service as the server-only environment variable:

```sh
STREAMBETTER_API_KEY=sb_sk_...
```

Never add this key to Flutter `--dart-define`, `.env` used for web builds, Git, or the APK. The app calls the media service at `GET /v1/public/movie/{tmdbId}/audio-sources` or `GET /v1/public/tv/{tmdbId}/{season}/{episode}/audio-sources`. The media service calls StreamBetter's authenticated `/api/v1/stream` endpoint, returns only short-lived hosted MP4 variants, and disables caching. The client prefers the dubbed source when present; otherwise MyEmbed/BingeAPI/StreamBetter embeds remain available. A missing key returns no audio variants and does not interrupt normal playback.
