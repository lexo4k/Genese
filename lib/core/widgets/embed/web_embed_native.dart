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
      )
      ..loadRequest(Uri.parse(widget.url));
  }

  @override
  void didUpdateWidget(covariant _NativeWebEmbed oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _controller.loadRequest(Uri.parse(widget.url));
    }
  }

  @override
  Widget build(BuildContext context) => WebViewWidget(
    controller: _controller,
    key: ValueKey(widget.url),
  );
}
