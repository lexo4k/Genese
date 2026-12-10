import 'dart:async';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

const isEmbedSupported = true;

Widget buildEmbed(String url) => _NativeWebEmbed(url: url);
Widget buildMediaPlayer(String url, {ValueChanged<String>? onPlaybackError}) =>
    _NativeWebEmbed(url: url);

class _NativeWebEmbed extends StatefulWidget {
  const _NativeWebEmbed({required this.url});

  final String url;

  @override
  State<_NativeWebEmbed> createState() => _NativeWebEmbedState();
}

class _NativeWebEmbedState extends State<_NativeWebEmbed> {
  late final WebViewController _controller;
  late final Future<void> _configuration;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController();
    _configuration = _configureController();
    unawaited(_load(widget.url));
  }

  Future<void> _configureController() async {
    // Android WebView blocks media autoplay by default. That is especially
    // problematic on Android TV, where the embedded provider's play button
    // may not receive a touch event from the remote control.
    final platformController = _controller.platform;
    if (platformController is AndroidWebViewController) {
      await platformController.setMediaPlaybackRequiresUserGesture(false);
      // Embedded providers often start the actual video with window.open().
      // Keep popups in this WebView instead of spawning an unsupported window.
      await platformController.setJavaScriptCanOpenWindowsAutomatically(true);
      await platformController.setSupportMultipleWindows(false);
      await platformController.setDomStorageEnabled(true);
    }

    await _controller.setJavaScriptMode(JavaScriptMode.unrestricted);
    await _controller.setBackgroundColor(const Color(0xFF000000));
    await _controller.setNavigationDelegate(
      NavigationDelegate(
        onNavigationRequest: (request) {
          final uri = Uri.tryParse(request.url);
          if (uri == null ||
              (uri.scheme != 'https' && uri.scheme != 'http')) {
            return NavigationDecision.prevent;
          }
          return NavigationDecision.navigate;
        },
      ),
    );
  }

  Future<void> _load(String url) async {
    await _configuration;
    if (!mounted) return;

    if (_isDirectVideoUrl(url)) {
      final safeUrl = _escapeHtml(url);
      await _controller.loadHtmlString('''
<!doctype html>
<html lang="pt-BR">
<head>
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
<style>
html,body{margin:0;width:100%;height:100%;background:#000}
video{width:100%;height:100%;object-fit:contain;background:#000}
</style>
</head>
<body>
<video controls playsinline preload="metadata" autoplay src="$safeUrl"></video>
</body>
</html>
''');
    } else {
      await _controller.loadRequest(Uri.parse(url));
    }
  }

  String _escapeHtml(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('"', '&quot;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  @override
  void didUpdateWidget(covariant _NativeWebEmbed oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      unawaited(_load(widget.url));
    }
  }

  @override
  Widget build(BuildContext context) => WebViewWidget(
        controller: _controller,
        key: ValueKey(widget.url),
      );
}

bool _isDirectVideoUrl(String value) {
  final path = Uri.tryParse(value)?.path.toLowerCase() ?? '';
  return path.endsWith('.mp4') || path.endsWith('.webm');
}
