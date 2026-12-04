import 'package:flutter/widgets.dart';
import 'package:telaviva/core/widgets/embed/tela_viva_player.dart';
import 'package:telaviva/core/widgets/embed/web_embed_stub.dart'
    if (dart.library.js_interop) 'package:telaviva/core/widgets/embed/web_embed_web.dart'
    if (dart.library.io) 'package:telaviva/core/widgets/embed/web_embed_native.dart'
    as impl;

/// Uses TelaViva's own player for direct media URLs and an in-app embed only
/// for providers that expose a player page rather than a media manifest.
class WebEmbed extends StatelessWidget {
  const WebEmbed({required this.url, super.key});

  static bool get isSupported => impl.isEmbedSupported;

  static bool isDirectVideoUrl(String value) {
    final path = Uri.tryParse(value)?.path.toLowerCase() ?? '';
    return path.endsWith('.mp4') ||
        path.endsWith('.webm') ||
        path.endsWith('.m3u8') ||
        path.endsWith('.mpd');
  }

  final String url;

  @override
  Widget build(BuildContext context) => isDirectVideoUrl(url)
      ? TelaVivaPlayer(url: url)
      : impl.buildEmbed(url);
}
