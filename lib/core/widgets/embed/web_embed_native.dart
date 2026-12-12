import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

const isEmbedSupported = true;

Widget buildEmbed(String url, {ValueChanged<String>? onPlaybackError}) =>
    _NativeWebEmbed(url: url, onPlaybackError: onPlaybackError);

Widget buildMediaPlayer(
  String url, {
  ValueChanged<String>? onPlaybackError,
}) =>
    _NativeWebEmbed(url: url, onPlaybackError: onPlaybackError);

class _NativeWebEmbed extends StatefulWidget {
  const _NativeWebEmbed({
    required this.url,
    this.onPlaybackError,
  });

  final String url;
  final ValueChanged<String>? onPlaybackError;

  @override
  State<_NativeWebEmbed> createState() => _NativeWebEmbedState();
}

class _NativeWebEmbedState extends State<_NativeWebEmbed> {
  late final WebViewController _controller;
  late final Future<void> _configuration;
  bool _hasReportedError = false;

  @override
  void initState() {
    super.initState();
    if (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      // WKWebView otherwise forces HTML5 video into its own mode and can
      // reject inline playback inside provider iframes.
      _controller = WebViewController.fromPlatformCreationParams(
        WebKitWebViewControllerCreationParams(
          allowsInlineMediaPlayback: true,
          mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
        ),
      );
    } else {
      _controller = WebViewController();
    }
    _configuration = _configureController();
    unawaited(_load(widget.url));
  }

  Future<void> _configureController() async {
    // Android WebView blocks media autoplay by default. This setting is
    // supported by the installed plugin version and helps Android TV remotes.
    final platformController = _controller.platform;
    if (platformController is AndroidWebViewController) {
      await platformController.setMediaPlaybackRequiresUserGesture(false);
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
        onPageFinished: (_) {
          if (!_isDirectVideoUrl(widget.url)) {
            unawaited(_redirectPopupsIntoCurrentPage());
          }
        },
        onWebResourceError: (error) {
          if (error.isForMainFrame == true) {
            _reportPlaybackError(error.description);
          }
        },
        onHttpError: (error) {
          final response = error.response;
          final requestedUri = Uri.tryParse(widget.url);
          final failedUri = response?.uri;
          if (response != null &&
              response.statusCode >= 400 &&
              requestedUri != null &&
              failedUri != null &&
              failedUri.host == requestedUri.host) {
            _reportPlaybackError(
              'A fonte de vídeo respondeu HTTP ${response.statusCode}.',
            );
          }
        },
      ),
    );
  }

  /// Keeps provider popups and target=_blank links inside the TelaViva player.
  /// This prevents an embedded provider from replacing the app with a new page.
  /// Prevents provider popups and target=_blank ad links from taking over
  /// the in-app player. This does not remove ads rendered inside the provider's
  /// own video frame; those require an ad-free licensed source.
  Future<void> _redirectPopupsIntoCurrentPage() async {
    if (!mounted) return;
    try {
      await _controller.runJavaScript(r'''
(function () {
  // Provider popups frequently replace the playing page with an advert.
  // Keep the viewer in TelaViva instead of navigating the player to that page.
  try {
    Object.defineProperty(window, 'open', {
      configurable: true,
      writable: true,
      value: function () { return null; }
    });
  } catch (_) {}

  document.addEventListener('click', function (event) {
    var target = event.target;
    var link = target && target.closest
      ? target.closest('a[target="_blank"]')
      : null;
    if (link) {
      event.preventDefault();
      event.stopImmediatePropagation();
    }
  }, true);

  document.addEventListener('submit', function (event) {
    var form = event.target;
    if (form && form.target === '_blank') {
      event.preventDefault();
      event.stopImmediatePropagation();
    }
  }, true);
})();
''');
    } on Object {
      // Some cross-origin providers reject injected scripts; keep the page
      // running and let its own embedded player handle navigation.
    }
  }

  void _reportPlaybackError(String message) {
    if (!mounted || _hasReportedError) return;
    _hasReportedError = true;
    widget.onPlaybackError?.call(
      message.trim().isEmpty
          ? 'Não foi possível iniciar esta fonte de vídeo.'
          : message,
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
''', baseUrl: 'https://lexo4k.github.io/Genese/');
    } else {
      // Provider endpoints such as StreamBetter are iframe-only. Loading
      // them as the top-level WebView shows their "open inside iframe" page.
      // Host them inside a real responsive iframe with fullscreen permissions.
      final safeUrl = _escapeHtml(url);
      await _controller.loadHtmlString('''
<!doctype html>
<html lang="pt-BR">
<head>
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,viewport-fit=cover">
<meta name="color-scheme" content="dark">
<meta name="referrer" content="strict-origin-when-cross-origin">
<style>
*{box-sizing:border-box}
html,body{margin:0;width:100%;height:100%;overflow:hidden;background:#000}
#frame{position:fixed;inset:0;width:100%;height:100%;border:0;background:#000}
</style>
</head>
<body>
<iframe id="frame" src="$safeUrl"
  allow="autoplay; encrypted-media; picture-in-picture; fullscreen; accelerometer; gyroscope"
  allowfullscreen webkitallowfullscreen mozallowfullscreen
  referrerpolicy="strict-origin-when-cross-origin"></iframe>
</body>
</html>
''', baseUrl: 'https://lexo4k.github.io/Genese/');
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
      _hasReportedError = false;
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
