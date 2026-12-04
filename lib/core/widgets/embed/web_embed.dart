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
  nativeStream,
  unsupportedProtocol,
  invalid,
}

/// Classifies the transport before routing to the native engine or browser.
/// MediaKit/libmpv handles a broader set of network protocols on native
/// platforms; browser playback remains restricted to browser-supported media.
class WebEmbed extends StatelessWidget {
  const WebEmbed({required this.url, super.key});

  static bool get isSupported => impl.isEmbedSupported;

  static const _nativeProtocols = {
    'rtsp',
    'rtmp',
    'rtmps',
    'udp',
    'tcp',
    'srt',
    'rist',
  };

  static PlaybackAddressKind classify(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return PlaybackAddressKind.invalid;
    }

    final scheme = uri.scheme.toLowerCase();
    if (_nativeProtocols.contains(scheme)) {
      return PlaybackAddressKind.nativeStream;
    }
    if (scheme != 'http' && scheme != 'https') {
      return PlaybackAddressKind.unsupportedProtocol;
    }

    final path = uri.path.toLowerCase();
    if (path.endsWith('.m3u8')) return PlaybackAddressKind.hls;
    if (path.endsWith('.mpd')) return PlaybackAddressKind.dash;
    if (const ['.mp4', '.m4v', '.webm', '.mov', '.mkv', '.avi', '.ts', '.m4s']
        .any(path.endsWith)) {
      return PlaybackAddressKind.progressive;
    }
    return PlaybackAddressKind.providerPage;
  }

  static bool isDirectVideoUrl(String value) {
    final kind = classify(value);
    return kind == PlaybackAddressKind.progressive ||
        kind == PlaybackAddressKind.hls ||
        kind == PlaybackAddressKind.dash ||
        kind == PlaybackAddressKind.nativeStream;
  }

  final String url;

  @override
  Widget build(BuildContext context) {
    final kind = classify(url);
    switch (kind) {
      case PlaybackAddressKind.progressive:
      case PlaybackAddressKind.hls:
      case PlaybackAddressKind.dash:
        return TelaVivaPlayer(url: url);
      case PlaybackAddressKind.nativeStream:
        if (!kIsWeb) return TelaVivaPlayer(url: url);
        return const _SourceDiagnostic(
          title: 'Protocolo não disponível no navegador',
          detail: 'Este protocolo requer o mecanismo nativo do TelaViva. '
              'Abra a versão Android para tentar reproduzi-lo.',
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
