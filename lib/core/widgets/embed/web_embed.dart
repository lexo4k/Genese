import 'package:flutter/widgets.dart';
import 'package:telaviva/core/widgets/embed/web_embed_stub.dart'
    if (dart.library.js_interop) 'package:telaviva/core/widgets/embed/web_embed_web.dart'
    if (dart.library.io) 'package:telaviva/core/widgets/embed/web_embed_native.dart'
    as impl;

/// Renders a video provider inside the app on web and native mobile.
class WebEmbed extends StatelessWidget {
  const WebEmbed({required this.url, super.key});

  static bool get isSupported => impl.isEmbedSupported;

  /// Direct media files need a native HTML5 video element; provider pages
  /// continue to load as embedded documents.
  static bool isDirectVideoUrl(String value) {
    final path = Uri.tryParse(value)?.path.toLowerCase() ?? '';
    return path.endsWith('.mp4') || path.endsWith('.webm');
  }

  final String url;

  @override
  Widget build(BuildContext context) => impl.buildEmbed(url);
}
