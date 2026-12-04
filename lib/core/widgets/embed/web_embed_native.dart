import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

const isEmbedSupported = true;

Widget buildEmbed(String url) => _NativeWebEmbed(url: url);

class _NativeWebEmbed extends StatefulWidget {
  const _NativeWebEmbed({required this.url});

  final String url;

  @override
  State<_NativeWebEmbed> createState() => _NativeWebEmbedState();
}

class _NativeWebEmbedState extends State<_NativeWebEmbed> {
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF000000))
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      );
    _load(widget.url);
  }

  void _load(String url) {
    if (_isDirectVideoUrl(url)) {
      final safeUrl = _escapeHtml(url);
      _controller.loadHtmlString('''
<!doctype html>
<html>
<head>
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">
<style>
html, body { margin: 0; width: 100%; height: 100%; background: #000; }
video { width: 100%; height: 100%; object-fit: contain; background: #000; }
</style>
</head>
<body>
<video controls playsinline preload="metadata" autoplay src="$safeUrl"></video>
</body>
</html>
''');
      return;
    }
    _controller.loadRequest(Uri.parse(url));
  }

  String _escapeHtml(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('"', '&quot;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  @override
  void didUpdateWidget(covariant _NativeWebEmbed oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) _load(widget.url);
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
