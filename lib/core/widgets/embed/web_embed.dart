import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:telaviva/core/config/app_config.dart';
import 'package:telaviva/core/widgets/embed/tela_viva_player.dart';
import 'package:telaviva/core/widgets/embed/web_embed_stub.dart'
    if (dart.library.js_interop) 'package:telaviva/core/widgets/embed/web_embed_web.dart'
    if (dart.library.io) 'package:telaviva/core/widgets/embed/web_embed_native.dart'
    as impl;

enum PlaybackAddressKind {
  progressive, hls, dash, providerPage, unknownHttp, nativeStream,
  unsupportedProtocol, invalid,
}

/// Routes direct media URLs to TelaViva's player and allows only the
/// explicitly configured provider pages as contained fallbacks (including MyEmbed, StreamBetter and BingeAPI).
class WebEmbed extends StatelessWidget {
  const WebEmbed({
    required this.url,
    this.headers = const {},
    this.onPlaybackError,
    this.onPlaybackEvent,
    this.fillScreen = false,
    super.key,
  });

  static bool get isSupported => impl.isEmbedSupported;

  static const _nativeProtocols = {
    'rtsp','rtp','rtmp','rtmps','rtmpe','rtmpt','rtmpte','rtmpts',
    'udp','udplite','tcp','sctp','srt','srtp','rist','ftp','ftps',
    'gopher','icecast','mmsh','mmst','mms','unix',
  };

  static PlaybackAddressKind classify(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null || !uri.hasScheme) return PlaybackAddressKind.invalid;
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'file') return kIsWeb
        ? PlaybackAddressKind.unsupportedProtocol : PlaybackAddressKind.progressive;
    if (uri.host.isEmpty) return PlaybackAddressKind.invalid;
    if (_nativeProtocols.contains(scheme)) return PlaybackAddressKind.nativeStream;
    if (scheme != 'http' && scheme != 'https') return PlaybackAddressKind.unsupportedProtocol;
    final host = uri.host.toLowerCase();
    final path = uri.path.toLowerCase();
    final mediaOrigin = Uri.tryParse(AppConfig.mediaSourceBaseUrl);
    final isFirstPartyProgressiveRedirect = mediaOrigin?.host.toLowerCase() == host &&
        (path.startsWith('/v1/public/movie/') || path.startsWith('/v1/public/tv/')) &&
        path.endsWith('/master.m3u8');
    // The media API's master.m3u8 compatibility route redirects to MP4.
    if (isFirstPartyProgressiveRedirect) return PlaybackAddressKind.progressive;
    if (path.endsWith('.m3u8')) return PlaybackAddressKind.hls;
    if (path.endsWith('.mpd')) return PlaybackAddressKind.dash;
    if (const ['.mp4','.m4v','.webm','.mov','.mkv','.avi','.ts','.m4s',
      '.m4a','.mp3','.aac','.flac','.ogg','.opus','.wav','.wma','.flv',
      '.mpeg','.mpg','.wmv','.3gp','.m2ts','.mts','.vob','.m3u'].any(path.endsWith)) {
      return PlaybackAddressKind.progressive;
    }
    final knownPlayerPath = path.contains('/embed/') || path.contains('/player/') ||
      path.startsWith('/filme/') || path.startsWith('/serie/');
    final knownVideoSite = host == 'youtube.com' || host.endsWith('.youtube.com') || host == 'youtu.be';
    // These integrations return provider-owned player pages rather than raw
    // media URLs. Route them to the contained embed surface; never pass them
    // to the direct-media engine as if they were HLS/MP4 streams.
    const providerHosts = {'myembed.biz','playerflix.ink','streambetter.me','streambetter.homes',
      'bingeapi.st','vidrift.in','vidrift.net','pluto.tv','plex.tv','play.mercadolivre.com.br',
      'globoplay.globo.com','telabrasil.cultura.gov.br','libreflix.org'};
    final knownProviderHost = providerHosts.any((domain)=>host==domain||host.endsWith('.$domain'));
    if (knownPlayerPath || knownVideoSite || knownProviderHost) return PlaybackAddressKind.providerPage;
    return PlaybackAddressKind.unknownHttp;
  }

  static bool isSupportedProviderEmbed(String value) {
    final host = Uri.tryParse(value.trim())?.host.toLowerCase() ?? '';
    const allowed = {'streambetter.me', 'streambetter.homes', 'bingeapi.st', 'vidrift.in', 'vidrift.net'};
    return allowed.any((domain) => host == domain || host.endsWith('.$domain'));
  }

  static bool isDirectVideoUrl(String value) {
    final kind = classify(value);
    return kind == PlaybackAddressKind.progressive || kind == PlaybackAddressKind.hls ||
      kind == PlaybackAddressKind.dash || kind == PlaybackAddressKind.nativeStream ||
      kind == PlaybackAddressKind.unknownHttp;
  }

  final String url;
  final Map<String, String> headers;
  final ValueChanged<String>? onPlaybackError;
  final void Function(String eventType, String sessionId, Duration position, Duration duration)? onPlaybackEvent;
  final bool fillScreen;

  @override
  Widget build(BuildContext context) {
    final kind = classify(url);
    switch (kind) {
      case PlaybackAddressKind.progressive:
      case PlaybackAddressKind.hls:
      case PlaybackAddressKind.dash:
      case PlaybackAddressKind.unknownHttp:
        if (kIsWeb) return impl.buildMediaPlayer(url, onPlaybackError: onPlaybackError);
        return TelaVivaPlayer(url: url, headers: headers, onPlaybackError: onPlaybackError, onPlaybackEvent: onPlaybackEvent, fillScreen: fillScreen);
      case PlaybackAddressKind.nativeStream:
        if (!kIsWeb) return TelaVivaPlayer(url: url, headers: headers, onPlaybackError: onPlaybackError, fillScreen: fillScreen);
        return const _SourceDiagnostic(title:'Protocolo não disponível no navegador',
          detail:'Este protocolo requer o mecanismo nativo do TelaViva. Abra a versão Android para tentar reproduzi-lo.');
      case PlaybackAddressKind.providerPage:
        if (isSupportedProviderEmbed(url)) {
          return impl.buildEmbed(url, onPlaybackError: onPlaybackError);
        }
        return const _SourceDiagnostic(
          title: 'Fonte externa não permitida',
          detail: 'Esta página de terceiros não está habilitada no player do TelaViva.',
        );
      case PlaybackAddressKind.unsupportedProtocol:
        return const _SourceDiagnostic(title:'Protocolo não suportado',
          detail:'O endereço usa um protocolo que não está habilitado nesta plataforma.');
      case PlaybackAddressKind.invalid:
        return const _SourceDiagnostic(title:'Endereço de transmissão inválido',
          detail:'A fonte não contém um endereço válido.');
    }
  }
}

class _SourceDiagnostic extends StatelessWidget {
  const _SourceDiagnostic({required this.title, required this.detail});
  final String title;
  final String detail;
  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF000000),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.white70, size: 34),
              const SizedBox(height: 12),
              Text(title, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Text(detail, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
            ],
          ),
        ),
      ),
    );
  }
}
).hasMatch(path);
    // The media API's master.m3u8 compatibility route currently redirects to
    // the actual MP4 file. Treat it as progressive media, not an HLS manifest.
    if (isFirstPartyProgressiveRedirect) return PlaybackAddressKind.progressive;
    if (path.endsWith('.m3u8')) return PlaybackAddressKind.hls;
    if (path.endsWith('.mpd')) return PlaybackAddressKind.dash;
    if (const ['.mp4','.m4v','.webm','.mov','.mkv','.avi','.ts','.m4s',
      '.m4a','.mp3','.aac','.flac','.ogg','.opus','.wav','.wma','.flv',
      '.mpeg','.mpg','.wmv','.3gp','.m2ts','.mts','.vob','.m3u'].any(path.endsWith)) {
      return PlaybackAddressKind.progressive;
    }
    final knownPlayerPath = path.contains('/embed/') || path.contains('/player/') ||
      path.startsWith('/filme/') || path.startsWith('/serie/');
    final knownVideoSite = host == 'youtube.com' || host.endsWith('.youtube.com') || host == 'youtu.be';
    // These integrations return provider-owned player pages rather than raw
    // media URLs. Route them to the contained embed surface; never pass them
    // to the direct-media engine as if they were HLS/MP4 streams.
    const providerHosts = {'myembed.biz','playerflix.ink','streambetter.me','streambetter.homes',
      'bingeapi.st','vidrift.in','vidrift.net','pluto.tv','plex.tv','play.mercadolivre.com.br',
      'globoplay.globo.com','telabrasil.cultura.gov.br','libreflix.org'};
    final knownProviderHost = providerHosts.any((domain)=>host==domain||host.endsWith('.$domain'));
    if (knownPlayerPath || knownVideoSite || knownProviderHost) return PlaybackAddressKind.providerPage;
    return PlaybackAddressKind.unknownHttp;
  }

  static bool isSupportedProviderEmbed(String value) {
    final host = Uri.tryParse(value.trim())?.host.toLowerCase() ?? '';
    const allowed = {'streambetter.me', 'streambetter.homes', 'bingeapi.st', 'vidrift.in', 'vidrift.net'};
    return allowed.any((domain) => host == domain || host.endsWith('.$domain'));
  }

  static bool isDirectVideoUrl(String value) {
    final kind = classify(value);
    return kind == PlaybackAddressKind.progressive || kind == PlaybackAddressKind.hls ||
      kind == PlaybackAddressKind.dash || kind == PlaybackAddressKind.nativeStream ||
      kind == PlaybackAddressKind.unknownHttp;
  }

  final String url;
  final Map<String, String> headers;
  final ValueChanged<String>? onPlaybackError;
  final void Function(String eventType, String sessionId, Duration position, Duration duration)? onPlaybackEvent;
  final bool fillScreen;

  @override
  Widget build(BuildContext context) {
    final kind = classify(url);
    switch (kind) {
      case PlaybackAddressKind.progressive:
      case PlaybackAddressKind.hls:
      case PlaybackAddressKind.dash:
      case PlaybackAddressKind.unknownHttp:
        if (kIsWeb) return impl.buildMediaPlayer(url, onPlaybackError: onPlaybackError);
        return TelaVivaPlayer(url: url, headers: headers, onPlaybackError: onPlaybackError, onPlaybackEvent: onPlaybackEvent, fillScreen: fillScreen);
      case PlaybackAddressKind.nativeStream:
        if (!kIsWeb) return TelaVivaPlayer(url: url, headers: headers, onPlaybackError: onPlaybackError, fillScreen: fillScreen);
        return const _SourceDiagnostic(title:'Protocolo não disponível no navegador',
          detail:'Este protocolo requer o mecanismo nativo do TelaViva. Abra a versão Android para tentar reproduzi-lo.');
      case PlaybackAddressKind.providerPage:
        if (isSupportedProviderEmbed(url)) {
          return impl.buildEmbed(url, onPlaybackError: onPlaybackError);
        }
        return const _SourceDiagnostic(
          title: 'Fonte externa não permitida',
          detail: 'Esta página de terceiros não está habilitada no player do TelaViva.',
        );
      case PlaybackAddressKind.unsupportedProtocol:
        return const _SourceDiagnostic(title:'Protocolo não suportado',
          detail:'O endereço usa um protocolo que não está habilitado nesta plataforma.');
      case PlaybackAddressKind.invalid:
        return const _SourceDiagnostic(title:'Endereço de transmissão inválido',
          detail:'A fonte não contém um endereço válido.');
    }
  }
}

class _SourceDiagnostic extends StatelessWidget {
  const _SourceDiagnostic({required this.title, required this.detail});
  final String title;
  final String detail;
  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF000000),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.white70, size: 34),
              const SizedBox(height: 12),
              Text(title, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Text(detail, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
            ],
          ),
        ),
      ),
    );
  }
}
