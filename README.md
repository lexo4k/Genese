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

TelaViva does not ship third-party embed pages as playback sources. Configure only licensed or self-hosted direct media endpoints using `TELAVIVA_SOURCES`:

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

The movie discovery layer searches Wikimedia Commons (Public Domain/CC0), the Library of Congress National Screening Room (records with explicit no-known-restrictions/public-domain/free-use advisories), and Internet Archive (Public Domain/CC0 metadata). Internet Archive discovery retains up to five matching items and now searches a TV episode by its individual episode title; an episode is never reused as every episode of a series. Other archive adapters remain film-only. This does not create access to commercial catalogues or guarantee that every title has an authorized public copy. If a source fails during playback, TelaViva automatically attempts the next source that has not yet failed for that title/episode. These records are candidate sources, not a blanket legal guarantee: the uploader-supplied rights statement and the specific asset's terms must still be checked. The player attempts extensionless HTTP(S) media URLs directly through TelaViva's playback engine. Third-party provider pages are blocked and are never opened as playback fallbacks; a provider-page URL is not a video stream and cannot provide an ad-free guarantee.

## Playback provider adapters

The playback resolver can use more than one provider without moving the viewer out of TelaViva. The configured-source pipeline accepts HTTPS embed pages and direct media manifests, and advances to the next candidate when the player reports a playback error. Provider-specific iframe isolation remains allowlisted: StreamBetter, BingeAPI and Vidrift are the only current third-party embed hosts allowed to run without the iframe sandbox. Unknown hosts remain sandboxed.

Supported integration roles:

- **StreamBetter:** the existing server-side audio-source adapter can return expiring, explicitly labelled dubbed/subtitled MP4 sources. Its API key belongs only in the media-source service environment (`STREAMBETTER_API_KEY`).
- **BingeAPI and Vidrift:** provider embed hosts are recognized by the iframe policy. A title-specific URL or official feed/API integration is still required; the app does not guess undocumented URL routes or scrape provider pages.
- **Bunny Stream:** supported as an embedded player URL in the form `https://player.mediadelivery.net/embed/{video_library_id}/{video_id}`. Bunny's library and video IDs must be mapped to the matching TelaViva title. The iframe remains sandboxed unless Bunny's documentation requires otherwise.
- **Mux:** supported through its HLS playback URL `https://stream.mux.com/{PLAYBACK_ID}.m3u8`. Use the Playback ID, not the Asset ID. Signed playback needs a short-lived server-generated token; never place Mux API credentials or signing secrets in the Flutter app.

Bunny Stream and Mux are hosting/delivery services, not public film catalogues. They only play assets uploaded to an account with the necessary distribution rights. For automatic per-title selection, a partner feed must map each TelaViva TMDB title/episode to the provider's actual video or playback ID and provide the authorized playback URL. The player must not substitute a provider's homepage or an undocumented URL pattern for a real stream.

Official integration references: [Bunny Stream embedding](https://github.com/BunnyWay/documentation/blob/main/stream/embedding.mdx), [Mux playback IDs and HLS URLs](https://www.mux.com/docs/core/mux-fundamentals), [Mux signed playback](https://www.mux.com/docs/guides/secure-video-playback).

## Features

Home spotlight and trending rails; separate "Filmes já lançados" (TMDB now-playing feed, filtered to dates up to today) and "Próximas estreias" (TMDB upcoming feed, filtered to future dates); movie/series catalogue; advanced filters; multi-search; detail pages with cast, crew, seasons and episodes; recommendations; watchlist; watched history; continue watching; upcoming episodes; profile settings; random discovery; shareable deep links; configurable playback sources; responsive web, Android and iOS UI.

## Setup

Install Flutter 3.44.8. Copy `.env.example` to `.env` and set either `TMDB_API_READ_ACCESS_TOKEN` (v4 JWT) or `TMDB_API_KEY` (v3 key). Configure only authorized playback endpoints in `TELAVIVA_SOURCES`. Then run:

```sh
flutter pub get
flutter run
flutter build web --release --base-href "/Genese/"
flutter build apk --release
```

Upstream: https://github.com/iamnabink/Freeplix. Its MIT license and copyright notice are retained in LICENSE. See THIRD_PARTY_NOTICES.md for dependency notices. TMDB attribution: This product uses the TMDB API but is not endorsed or certified by TMDB.

## Distribuição multiplataforma

O projeto mantém uma única base Flutter para Android, iOS e Web:

- **Android / Android TV:** o manifesto declara suporte opcional a Leanback, remove a exigência de touchscreen e registra a categoria `LEANBACK_LAUNCHER`. O mesmo APK pode ser instalado em dispositivos Android TV compatíveis.
- **iPhone / iPad:** a versão Web/PWA pode ser adicionada à Tela de Início pelo Safari agora. O app iOS nativo foi compilado sem assinatura apenas para validação; instalação nativa e App Store ainda exigem assinatura Apple, provisioning profile e conta Apple Developer.
- **Samsung Tizen / LG webOS:** abra `https://lexo4k.github.io/Genese/` no navegador da TV se o modelo oferecer navegador compatível. O app não é ainda um pacote nativo Tizen/webOS instalado pela loja da TV; isso exige projetos e submissões separados.
- **Outras Smart TVs:** usar a versão Web quando o navegador da TV oferecer suporte suficiente ao Flutter Web e ao player.

### Builds de CI

O workflow `.github/workflows/telaviva-ios-web-tv.yml` valida testes e análise, gera o build Web/PWA e compila o app iOS sem assinatura em runner macOS. O workflow Android existente gera o APK que também declara entrada Android TV.

A geração de um IPA assinado, publicação na App Store, Samsung TV Store ou LG Content Store não pode ser concluída apenas pelo CI sem as contas, certificados, perfis e aprovações exigidos pelas plataformas. A versão Web pode ser publicada como PWA, mas a instalação em cada modelo de TV depende do navegador e do fabricante.

### Instalação no iPhone/iPad

Abra `https://lexo4k.github.io/Genese/` no Safari, toque em Compartilhar e escolha “Adicionar à Tela de Início”. Isso instala a experiência PWA no ícone da tela inicial; não é o mesmo que instalar um app nativo da App Store.

### Instalação em Smart TVs

Em Android TV / Google TV compatível, instale o APK Android por transferência USB ou por um método de sideload permitido pelo aparelho. Em Samsung, LG e outras TVs sem Android, abra `https://lexo4k.github.io/Genese/` no navegador integrado. A opção de adicionar à tela inicial e o suporte a vídeo variam por fabricante, modelo e versão do sistema; quando o navegador não oferece suporte ao Flutter Web ou ao formato do vídeo, a TV não será compatível com a PWA.

### Gerar o IPA nativo assinado para iPhone/iPad

O workflow manual `.github/workflows/telaviva-ios-signed.yml` gera um IPA de distribuição App Store Connect. Antes de executá-lo, configure em **GitHub → Settings → Secrets and variables → Actions** os seguintes *repository secrets*:

- `IOS_CERTIFICATE_P12_BASE64`: certificado Apple Distribution exportado em formato P12 e convertido para Base64.
- `IOS_CERTIFICATE_PASSWORD`: senha usada ao exportar o P12.
- `IOS_PROVISIONING_PROFILE_BASE64`: provisioning profile App Store para o identificador `com.telaviva.app`, convertido para Base64.
- `APPLE_TEAM_ID`: Team ID da conta Apple Developer proprietária do certificado e do perfil.

A conta precisa estar inscrita no Apple Developer Program. O certificado e o perfil devem pertencer à mesma equipe e o perfil deve corresponder ao Bundle ID `com.telaviva.app`. Não envie certificados, senhas, chaves privadas ou perfis por chat nem os grave no repositório. Depois de cadastrar os secrets, execute **Actions → TelaViva iOS signed IPA → Run workflow**. O arquivo `telaviva-ios-signed-ipa` será publicado como artifact da execução. A exportação App Store Connect gera o pacote para envio ao App Store Connect/TestFlight; a disponibilização pelo TestFlight ou App Store ainda exige a configuração e aprovação da Apple.
