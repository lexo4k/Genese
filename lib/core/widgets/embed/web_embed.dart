import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:telaviva/core/widgets/embed/tela_viva_player.dart';
import 'package:telaviva/core/widgets/embed/web_embed_stub.dart'
    if (dart.library.js_interop) 'package:telaviva/core/widgets/embed/web_embed_web.dart'
    if (dart.library.io) 'package:telaviva/core/widgets/embed/web_embed_native.dart'
    as impl;

enum PlaybackAddressKind {
  progressive,
  hls,
  dash,
  providerPage,
  unknownHttp,
  nativeStream,
  unsupportedProtocol,
  invalid,
}

/// Classifies known formats and uses an in-app media-first fallback for
/// extensionless HTTP streams (including signed URLs). Provider pages are
/// embedded only after the media engine reports that the URL is not playable.
class WebEmbed extends StatelessWidget {
  const WebEmbed({
    required this.url,
    this.headers = const {},
    this.onPlaybackError,
    super.key,
  });

  static bool get isSupported => impl.isEmbedSupported;

  static const _nativeProtocols = {
    'rtsp',
    'rtp',
    'rtmp',
    'rtmps',
    'rtmpe',
    'rtmpt',
    'rtmpte',
    'rtmpts',
    'udp',
    'udplite',
    'tcp',
    'sctp',
    'srt',
    'srtp',
    'rist',
    'ftp',
    'ftps',
    'gopher',
    'icecast',
    'mmsh',
    'mmst',
    'mms',
    'unix',
  };

  static PlaybackAddressKind classify(String value) {
    final normalized = value.trim();
    final uri = Uri.tryParse(normalized);
    if (uri == null || !uri.hasScheme) {
      return PlaybackAddressKind.invalid;
    }

    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'file') {
      return kIsWeb
          ? PlaybackAddressKind.unsupportedProtocol
          : PlaybackAddressKind.progressive;
    }
    if (uri.host.isEmpty) return PlaybackAddressKind.invalid;
    if (_nativeProtocols.contains(scheme)) {
      return PlaybackAddressKind.nativeStream;
    }
    if (scheme != 'http' && scheme != 'https') {
      return PlaybackAddressKind.unsupportedProtocol;
    }

    final path = uri.path.toLowerCase();
    if (path.endsWith('.m3u8')) return PlaybackAddressKind.hls;
    if (path.endsWith('.mpd')) return PlaybackAddressKind.dash;
    if (const [
      '.mp4', '.m4v', '.webm', '.mov', '.mkv', '.avi', '.ts', '.m4s',
      '.m4a', '.mp3', '.aac', '.flac', '.ogg', '.opus', '.wav', '.wma',
      '.flv', '.mpeg', '.mpg', '.wmv', '.3gp', '.m2ts', '.mts', '.vob', '.m3u',
    ].any(path.endsWith)) {
      return PlaybackAddressKind.progressive;
    }

    final host = uri.host.toLowerCase();
    final knownPlayerPath =
        path.contains('/embed/') || path.contains('/player/');
    final knownVideoSite = host == 'youtube.com' ||
        host.endsWith('.youtube.com') ||
        host == 'youtu.be';
    const providerHosts = {
      'pluto.tv',
      'plex.tv',
      'play.mercadolivre.com.br',
      'globoplay.globo.com',
      'telabrasil.cultura.gov.br',
      'libreflix.org',
    };
    final knownProviderHost = providerHosts.any(
      (domain) => host == domain || host.endsWith('.$domain'),
    );
    if (knownPlayerPath || knownVideoSite || knownProviderHost) {
      return PlaybackAddressKind.providerPage;
    }
    return PlaybackAddressKind.unknownHttp;
  }

  static bool isDirectVideoUrl(String value) {
    final kind = classify(value);
    return kind == PlaybackAddressKind.progressive ||
        kind == PlaybackAddressKind.hls ||
        kind == PlaybackAddressKind.dash ||
        kind == PlaybackAddressKind.nativeStream ||
        kind == PlaybackAddressKind.unknownHttp;
  }

  final String url;
  final Map<String, String> headers;
  final ValueChanged<String>? onPlaybackError;

  @override
  Widget build(BuildContext context) {
    final kind = classify(url);
    switch (kind) {
      case PlaybackAddressKind.progressive:
      case PlaybackAddressKind.hls:
      case PlaybackAddressKind.dash:
        return TelaVivaPlayer(
          url: url,
          headers: headers,
          onPlaybackError: onPlaybackError,
        );
      case PlaybackAddressKind.nativeStream:
        if (!kIsWeb) {
          return TelaVivaPlayer(
            url: url,
            headers: headers,
            onPlaybackError: onPlaybackError,
          );
        }
        return const _SourceDiagnostic(
          title: 'Protocolo não disponível no navegador',
          detail: 'Este protocolo requer o mecanismo nativo do TelaViva. '
              'Abra a versão Android para tentar reproduzi-lo.',
        );
      case PlaybackAddressKind.unknownHttp:
        return _MediaFirstFallback(
          url: url,
          headers: headers,
          onPlaybackError: onPlaybackError,
        );
      case PlaybackAddressKind.providerPage:
        return impl.buildEmbed(url);
      case PlaybackAddressKind.unsupportedProtocol:
        return const _SourceDiagnostic(
          title: 'Protocolo não suportado',
          detail: 'O endereço usa um protocolo que não está habilitado '
              'nesta plataforma.',
        );
      case PlaybackAddressKind.invalid:
        return const _SourceDiagnostic(
          title: 'Endereço de transmissão inválido',
          detail: 'A fonte não contém um endereço válido.',
        );
    }
  }
}

class _MediaFirstFallback extends StatefulWidget {
  const _MediaFirstFallback({
    required this.url,
    required this.headers,
    this.onPlaybackError,
  });

  final String url;
  final Map<String, String> headers;
  final ValueChanged<String>? onPlaybackError;

  @override
  State<_MediaFirstFallback> createState() => _MediaFirstFallbackState();
}

class _MediaFirstFallbackState extends State<_MediaFirstFallback> {
  bool _useProviderEmbed = false;

  @override
  Widget build(BuildContext context) {
    if (_useProviderEmbed) return impl.buildEmbed(widget.url);
    return TelaVivaPlayer(
      url: widget.url,
      headers: widget.headers,
      onPlaybackError: (error) {
        widget.onPlaybackError?.call(error);
        if (widget.onPlaybackError == null && mounted) {
          setState(() => _useProviderEmbed = true);
        }
      },
    );
  }
}

class _SourceDiagnostic extends StatelessWidget {
  const _SourceDiagnostic({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: const Color(0xFF000000),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.warning_amber_rounded,
                    color: Colors.white70, size: 34),
                const SizedBox(height: 12),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  detail,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
        ),
      );
}
