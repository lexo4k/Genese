import 'package:flutter/widgets.dart';
import 'package:telaviva/core/widgets/embed/web_embed_stub.dart'
    if (dart.library.js_interop) 'package:telaviva/core/widgets/embed/web_embed_web.dart'
    if (dart.library.io) 'package:telaviva/core/widgets/embed/web_embed_native.dart'
    as impl;

/// Renders a video provider inside the app on web and native mobile.
class WebEmbed extends StatelessWidget {
  const WebEmbed({required this.url, super.key});

  static bool get isSupported => impl.isEmbedSupported;

  final String url;

  @override
  Widget build(BuildContext context) => impl.buildEmbed(url);
}
