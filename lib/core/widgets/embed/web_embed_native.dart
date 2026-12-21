import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';
import 'package:telaviva/core/widgets/embed/embed_sandbox_policy.dart';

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

    if (_isYouTubeEmbed(url)) {
      final parsed = Uri.parse(url);
      final embedUrl = parsed.replace(queryParameters: {
        ...parsed.queryParameters,
        'enablejsapi': '1',
        'controls': '0',
        'playsinline': '1',
        'autoplay': '0',
        'origin': 'https://lexo4k.github.io',
      });
      final safeUrl = _escapeHtml(embedUrl.toString());
      await _controller.loadHtmlString('''
<!doctype html>
<html lang="pt-BR">
<head>
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,viewport-fit=cover">
<style>
*{box-sizing:border-box}html,body,#player{margin:0;width:100%;height:100%;overflow:hidden;background:#000}
#player{position:relative;color:#fff;font:14px system-ui,sans-serif}
#stage{position:absolute;inset:0;background:#000}
iframe{position:absolute;inset:0;width:100%;height:100%;border:0;pointer-events:none}
#brand{position:absolute;top:14px;left:14px;padding:7px 11px;border-radius:20px;background:#0009;font-size:10px;font-weight:800;letter-spacing:2px;pointer-events:none}
#center{position:absolute;left:50%;top:50%;transform:translate(-50%,-50%);width:76px;height:76px;border-radius:50%;border:1px solid #ffffff66;background:#0008;color:#fff;font-size:30px}
#bar{position:absolute;left:12px;right:12px;bottom:12px;display:flex;align-items:center;justify-content:space-between;padding:10px 12px;border-radius:12px;background:linear-gradient(90deg,#08090be8,#08090bb8)}
button{color:#fff;background:#1b1b1bcc;border:1px solid #ffffff30;border-radius:9px;padding:10px 14px;font-weight:700}
#player.hidden #brand,#player.hidden #center,#player.hidden #bar{opacity:0;pointer-events:none;transition:opacity .2s}
#player.hidden{cursor:none}
</style>
</head>
<body>
<div id="player">
 <div id="stage"><iframe id="stream" src="$safeUrl" allow="autoplay; encrypted-media; picture-in-picture; fullscreen" allowfullscreen></iframe></div>
 <div id="brand">TELAVIVA · AO VIVO</div>
 <button id="center" aria-label="Reproduzir ou pausar">▶</button>
 <div id="bar"><span>Transmissão ao vivo</span><button id="full">Tela cheia</button></div>
</div>
<script>
(function(){
 const player=document.getElementById('player'),frame=document.getElementById('stream');
 const center=document.getElementById('center');let playing=false,timer=null;
 function command(name){frame.contentWindow.postMessage(JSON.stringify({event:'command',func:name,args:[]}), '*');}
 function show(){player.classList.remove('hidden');if(timer)clearTimeout(timer);if(playing)timer=setTimeout(()=>player.classList.add('hidden'),4000);}
 function toggle(){if(player.classList.contains('hidden'))show();else{if(timer)clearTimeout(timer);player.classList.add('hidden');}}
 function sync(){center.textContent=playing?'Ⅱ':'▶';center.setAttribute('aria-label',playing?'Pausar':'Reproduzir');}
 function togglePlay(){playing=!playing;command(playing?'playVideo':'pauseVideo');sync();show();}
 document.getElementById('stage').addEventListener('click',toggle);
 center.addEventListener('click',e=>{e.stopPropagation();togglePlay();});
 document.getElementById('full').addEventListener('click',e=>{e.stopPropagation();if(document.fullscreenElement)document.exitFullscreen();else player.requestFullscreen?.();show();});
 document.addEventListener('keydown',e=>{if(e.key===' '||e.key==='k'){e.preventDefault();togglePlay();}});
 show();
})();
</script>
</body>
</html>
''', baseUrl: 'https://lexo4k.github.io/Genese/');
    } else if (_isVidriftPage(url)) {
      // Vidrift displays a "remove sandboxing" warning when embedded.
      // Load its HTTPS page as the top-level WebView instead of nesting it
      // in another iframe. The browser build already creates an unsandboxed
      // iframe for this explicitly allowlisted provider.
      await _controller.loadRequest(Uri.parse(url));
    } else if (_isDirectVideoUrl(url)) {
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
      // Keep native Android/iOS embeds on the same provider-specific policy
      // as the browser: only documented providers run without sandbox.
      final sandboxAttribute = providerRequiresUnsandboxedIframe(url)
          ? ''
          : 'sandbox="allow-scripts allow-same-origin allow-forms allow-presentation"';
      final streamBetter = _isStreamBetterMediaPage(url);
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
<iframe id="frame" ${streamBetter ? 'data-url="$safeUrl"' : 'src="$safeUrl"'} $sandboxAttribute
  allow="autoplay; encrypted-media; picture-in-picture; fullscreen; accelerometer; gyroscope"
  allowfullscreen webkitallowfullscreen mozallowfullscreen
  referrerpolicy="strict-origin-when-cross-origin"></iframe>
${streamBetter ? _streamBetterFallbackScript() : ''}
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


bool _isStreamBetterMediaPage(String value) {
  final uri = Uri.tryParse(value);
  final host = uri?.host.toLowerCase() ?? '';
  return (host == 'streambetter.me' || host.endsWith('.streambetter.me')) &&
      (['/filme/', '/serie/', '/canal/', '/jogo/', '/evento/'].any((prefix) => uri?.path.startsWith(prefix) == true));
}

bool _isVidriftPage(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null || uri.scheme != 'https') return false;
  final host = uri.host.toLowerCase();
  return host == 'vidrift.in' ||
      host.endsWith('.vidrift.in') ||
      host == 'vidrift.net' ||
      host.endsWith('.vidrift.net');
}

String _streamBetterFallbackScript() => '''
<script>
(function(){
 const frame=document.getElementById('frame');const original=new URL(frame.getAttribute('data-url'));const candidates=[original.href];
 const trailing=new URL(original.href);if(!trailing.pathname.endsWith('/'))trailing.pathname+='/';if(trailing.href!==original.href)candidates.push(trailing.href);
 const parts=original.pathname.split('/').filter(Boolean);
 if(parts.length===2&&parts[0]==='filme'&&Number.isInteger(Number(parts[1]))){const mirror=new URL(original.href);mirror.pathname='/v/'+parts[1];candidates.push(mirror.href);mirror.pathname+='/';candidates.push(mirror.href);}
 if(parts.length===4&&parts[0]==='serie'&&parts.slice(1).every(x=>Number.isInteger(Number(x)))){const mirror=new URL(original.href);mirror.pathname='/s/'+parts.slice(1).join('/');candidates.push(mirror.href);mirror.pathname+='/';candidates.push(mirror.href);}
 (async()=>{const controller=new AbortController();const deadline=setTimeout(()=>controller.abort(),1800);for(const candidate of [...new Set(candidates)]){try{const response=await fetch(candidate,{method:'HEAD',mode:'cors',cache:'no-store',signal:controller.signal});if(response.ok){frame.src=candidate;clearTimeout(deadline);return;}}catch(_){break;}}clearTimeout(deadline);frame.src=original.href;})();
})();
</script>
''';

bool _isYouTubeEmbed(String value) {
  final uri = Uri.tryParse(value);
  final host = uri?.host.toLowerCase() ?? '';
  return (host == 'youtube.com' || host.endsWith('.youtube.com') ||
          host == 'youtube-nocookie.com' || host.endsWith('.youtube-nocookie.com')) &&
      (uri?.path.startsWith('/embed/') ?? false);
}

bool _isDirectVideoUrl(String value) {
  final path = Uri.tryParse(value)?.path.toLowerCase() ?? '';
  return path.endsWith('.mp4') || path.endsWith('.webm');
}
