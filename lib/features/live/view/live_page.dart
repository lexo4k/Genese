import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:telaviva/core/theme/app_colors.dart';
import 'package:telaviva/core/theme/app_spacing.dart';
import 'package:telaviva/core/theme/app_typography.dart';
import 'package:telaviva/core/widgets/embed/tela_viva_player.dart';
import 'package:telaviva/shell/view/page_padding.dart';

class _TvChannel {
  const _TvChannel({
    required this.name,
    required this.url,
    this.logo,
    this.group = 'Outros',
    this.tvgId = '',
    this.isOfficialEmbed = false,
    this.playbackUrl,
  });

  final String name;
  final String url;
  final String? logo;
  final String group;
  final String tvgId;
  final bool isOfficialEmbed;
  final String? playbackUrl;
}

class LivePage extends StatefulWidget {
  const LivePage({super.key});

  @override
  State<LivePage> createState() => _LivePageState();
}

class _LivePageState extends State<LivePage> {
  final _searchController = TextEditingController();
  final _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 12),
    receiveTimeout: const Duration(seconds: 25),
    sendTimeout: const Duration(seconds: 12),
    followRedirects: true,
    maxRedirects: 5,
    responseType: ResponseType.plain,
  ));

  List<_TvChannel> _channels = const [];
  _TvChannel? _selected;
  String _group = 'Todos';
  String _query = '';
  bool _loading = false;
  String? _error;
  final Map<String, String> _channelErrors = {};
  int _playerAttempt = 0;

  @override
  void initState() {
    super.initState();
    const defaultPlaylist = 'https://iptv-org.github.io/iptv/countries/br.m3u';
    unawaited(_loadPlaylist(defaultPlaylist));
  }

  void _retrySelectedChannel() {
    final selected = _selected;
    if (selected == null) return;
    setState(() {
      _channelErrors.remove(selected.url);
      _playerAttempt++;
    });
  }

  Future<void> _loadPlaylist([String? raw]) async {
    final value = (raw ?? 'https://iptv-org.github.io/iptv/countries/br.m3u').trim();
    final uri = Uri.tryParse(value);
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty) {
      setState(() => _error = 'Informe uma URL M3U/M3U8 válida começando com http:// ou https://.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final response = await _dio.get<String>(
        value,
        options: Options(
          headers: const {'Accept': 'application/x-mpegURL, application/vnd.apple.mpegurl, text/plain, */*'},
          validateStatus: (status) => status != null && status >= 200 && status < 300,
        ),
      );
      final body = response.data ?? '';
      if (body.length > 5 * 1024 * 1024) {
        throw const FormatException('A lista excede o limite de 5 MB.');
      }
      final parsed = _parseM3u(body);
      if (parsed.isEmpty) {
        throw const FormatException('A lista foi recebida, mas nenhum canal M3U válido foi encontrado.');
      }
      if (!mounted) return;
      setState(() {
        _channels = [
          ...parsed,
          const _TvChannel(
            name: 'GE TV · Futebol gratuito',
            url: 'https://www.youtube.com/@getv/live',
            playbackUrl: 'https://www.youtube.com/embed/live_stream?channel=UCgCKagVhzGnZcuP9bSMgMCg',
            group: 'Futebol',
            isOfficialEmbed: true,
          ),
          const _TvChannel(
            name: 'CazéTV · Futebol gratuito',
            url: 'https://www.youtube.com/@CazeTV/live',
            playbackUrl: 'https://www.youtube.com/embed/live_stream?channel=UCZiYbVptd3PVPf4f6eR6UaQ',
            group: 'Futebol',
            isOfficialEmbed: true,
          ),
        ];
        _selected = null;
        _group = 'Todos';
        _loading = false;
      });
    } on DioException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.response?.statusCode == 403
            ? 'O servidor recusou a lista (403). Verifique a autorização e o endereço.'
            : error.response?.statusCode == 404
                ? 'Lista não encontrada (404). Confira o endereço M3U.'
                : 'Não foi possível acessar a lista. Verifique a URL, a conexão e se o servidor permite acesso externo.';
      });
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Falha ao importar a lista. Confira o endereço e tente novamente.';
      });
    }
  }

  String _normalizeGroup(String raw, {String channelName = ''}) {
    final value = '$raw $channelName'
        .toLowerCase()
        .replaceAll(RegExp(r'[_-]+'), ' ')
        .trim();
    if (RegExp(r'\b(ufc|mma|combate|fight|fighting|boxe|boxing|wwe|wrestling|luta|lutas)\b').hasMatch(value)) {
      return 'UFC e lutas';
    }
    if (RegExp(r'\b(futebol|football|soccer|brasileirao|brasileirão|premiere|sportv|espn|fox sports|fifa|cbf)\b').hasMatch(value)) {
      return 'Futebol';
    }
    if (value.contains('news') || value.contains('noticia') || value.contains('jornal')) return 'Notícias';
    if (value.contains('sport') || value.contains('esport')) return 'Esportes';
    if (value.contains('movie') || value.contains('filme') || value.contains('cinema') || value.contains('series') || value.contains('série')) return 'Filmes e séries';
    if (value.contains('kid') || value.contains('infantil') || value.contains('child') || value.contains('cartoon')) return 'Infantil';
    if (value.contains('document') || value.contains('nature') || value.contains('history')) return 'Documentários';
    if (value.contains('music') || value.contains('musica') || value.contains('música')) return 'Música';
    if (value.contains('entertain') || value.contains('variety') || value.contains('entretenimento')) return 'Entretenimento';
    if (value.contains('relig') || value.contains('gospel') || value.contains('faith')) return 'Religião';
    if (value.contains('radio')) return 'Rádio';
    return 'Outros';
  }
  List<_TvChannel> _parseM3u(String source) {
    final lines = source.replaceAll('\r', '').split('\n');
    final result = <_TvChannel>[];
    String? pendingInfo;
    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('#EXTINF:')) {
        pendingInfo = line;
        continue;
      }
      if (line.startsWith('#') || pendingInfo == null) continue;
      final uri = Uri.tryParse(line);
      if (uri == null ||
          (uri.scheme != 'https' && uri.scheme != 'http') ||
          uri.host.isEmpty) {
        pendingInfo = null;
        continue;
      }

      final info = pendingInfo;
      final comma = info.lastIndexOf(',');
      final name = comma >= 0 && comma < info.length - 1
          ? info.substring(comma + 1).trim()
          : _attribute(info, 'tvg-name') ?? 'Canal ${result.length + 1}';
      final rawGroup = _attribute(info, 'group-title') ?? 'Outros';
      final group = _normalizeGroup(rawGroup, channelName: name);
      final logo = _attribute(info, 'tvg-logo');
      final tvgId = _attribute(info, 'tvg-id') ?? '';
      result.add(_TvChannel(
        name: name.isEmpty ? 'Canal ${result.length + 1}' : name,
        url: line,
        logo: logo != null && Uri.tryParse(logo)?.hasScheme == true ? logo : null,
        group: group.isEmpty ? 'Outros' : group,
        tvgId: tvgId,
      ));
      pendingInfo = null;
      if (result.length >= 3000) break;
    }
    return result;
  }

  String? _attribute(String line, String name) {
    final match = RegExp('${RegExp.escape(name)}="([^"]*)"').firstMatch(line);
    return match?.group(1);
  }

  List<String> get _groups {
    const order = [
      'Notícias', 'UFC e lutas', 'Futebol', 'Esportes', 'Filmes e séries', 'Infantil',
      'Documentários', 'Música', 'Entretenimento', 'Religião', 'Rádio', 'Outros',
    ];
    final available = _channels.map((channel) => channel.group).toSet();
    return ['Todos', ...order.where(available.contains)];
  }

  List<_TvChannel> get _visibleChannels => _channels.where((channel) {
        final matchesGroup = _group == 'Todos' || channel.group == _group;
        final matchesQuery = _query.isEmpty ||
            channel.name.toLowerCase().contains(_query.toLowerCase());
        return matchesGroup && matchesQuery;
      }).toList(growable: false);

  Future<void> _removePlaylist() async {
    if (!mounted) return;
    setState(() {
      _channels = const [];
      _selected = null;
      _error = null;
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _dio.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: PagePadding(
            vertical: Insets.xl,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: Insets.xl),
                Row(
                  children: [
                    const Icon(Icons.live_tv_rounded, color: AppColors.lamp, size: 18),
                    const SizedBox(width: 9),
                    Text('TELAVIVA  ·  TV AO VIVO',
                        style: AppTypography.monoStyle(
                          size: 11, letterSpacing: 1.3, color: AppColors.lamp)),
                    const Spacer(),
                    if (_channels.isNotEmpty)
                      _statusPill('${_channels.length} canais', Icons.sensors_rounded),
                  ],
                ),
                const SizedBox(height: Insets.sm),
                Text('Sua televisão.\nDo seu jeito.',
                    style: AppTypography.displayStyle(size: 34)),
                const SizedBox(height: Insets.xs),
                Text(
                  'Canais ao vivo em uma experiência única, com o player TelaViva.',
                  style: AppTypography.bodyStyle(size: 14, color: AppColors.screenDim),
                ),
                const SizedBox(height: Insets.lg),
                _sourceStatusPanel(),
                if (selected != null) ...[
                  const SizedBox(height: Insets.lg),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(Radii.lg),
                    child: ColoredBox(
                      color: Colors.black,
                      child: AspectRatio(
                        aspectRatio: 16 / 9,
                        child: selected.isOfficialEmbed
                            ? _OfficialYoutubePlayer(
                                url: selected.url,
                                embedUrl: selected.playbackUrl!,
                              )
                            : TelaVivaPlayer(
                                key: ValueKey('${selected.url}:$_playerAttempt'),
                                url: selected.url,
                                onPlaybackError: (error) {
                                  if (!mounted || _selected?.url != selected.url) return;
                                  setState(() => _channelErrors[selected.url] = error);
                                },
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(height: Insets.md),
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: AppColors.lamp, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(selected.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.bodyStyle(
                              size: 17, weight: 700, color: AppColors.emulsion)),
                      ),
                      _statusPill(
                        _channelErrors.containsKey(selected.url) ? 'FALHA NA FONTE' : 'CANAL SELECIONADO',
                        _channelErrors.containsKey(selected.url) ? Icons.error_outline : Icons.radio_button_checked,
                        live: _channelErrors.containsKey(selected.url),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(selected.group,
                      style: AppTypography.bodyStyle(size: 12, color: AppColors.screenDim)),
                  if (_channelErrors[selected.url] != null) ...[
                    const SizedBox(height: Insets.sm),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(Insets.md),
                      decoration: BoxDecoration(
                        color: AppColors.soot,
                        borderRadius: BorderRadius.circular(Radii.md),
                        border: Border.all(color: Colors.orangeAccent.withValues(alpha: 0.45)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Esta transmissão não iniciou ou perdeu a conexão.',
                            style: AppTypography.bodyStyle(size: 13, weight: 600, color: Colors.orangeAccent)),
                          const SizedBox(height: 4),
                          Text(_channelErrors[selected.url]!,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.bodyStyle(size: 11, color: AppColors.screenDim)),
                          const SizedBox(height: Insets.sm),
                          OutlinedButton.icon(
                            onPressed: _retrySelectedChannel,
                            icon: const Icon(Icons.refresh_rounded, size: 17),
                            label: const Text('Tentar transmissão novamente'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
                if (_channels.isNotEmpty) ...[
                  const SizedBox(height: Insets.xl),
                  Text('CANAIS DA SUA LISTA',
                      style: AppTypography.monoStyle(
                        size: 10, letterSpacing: 1.2, color: AppColors.screenDim)),
                  const SizedBox(height: Insets.sm),
                  TextField(
                    controller: _searchController,
                    onChanged: (value) => setState(() => _query = value.trim()),
                    style: const TextStyle(color: AppColors.emulsion),
                    decoration: InputDecoration(
                      hintText: 'Buscar canal...',
                      prefixIcon: const Icon(Icons.search, color: AppColors.screenDim),
                      filled: true,
                      fillColor: AppColors.soot,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(Radii.md),
                        borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: Insets.sm),
                  SizedBox(
                    height: 42,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _groups.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 7),
                      itemBuilder: (context, index) {
                        final group = _groups[index];
                        return ChoiceChip(
                          label: Text(group),
                          selected: _group == group,
                          onSelected: (_) => setState(() => _group = group),
                          selectedColor: AppColors.lamp,
                          backgroundColor: AppColors.soot,
                          labelStyle: TextStyle(
                            color: _group == group ? AppColors.ink : AppColors.screen,
                            fontWeight: FontWeight.w600,
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: Insets.md),
                  if (_visibleChannels.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Center(
                        child: Text('Nenhum canal encontrado.',
                            style: AppTypography.bodyStyle(size: 13, color: AppColors.screenDim)),
                      ),
                    )
                  else
                    SizedBox(
                      height: 520,
                      child: ListView.builder(
                        itemCount: _visibleChannels.length,
                        cacheExtent: 360,
                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                        itemBuilder: (context, index) => _channelTile(_visibleChannels[index]),
                      ),
                    ),
                ],
                const SizedBox(height: Insets.xl),
                Text(
                  'Compatível com listas M3U e transmissões HTTP/HTTPS. A disponibilidade, os direitos de exibição e a estabilidade dependem do fornecedor da lista. O TelaViva não fornece canais pagos nem contorna assinaturas.',
                  style: AppTypography.bodyStyle(size: 11, color: AppColors.screenDim),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _sourceStatusPanel() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.soot,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: AppColors.ash),
      ),
      child: Row(
        children: [
          if (_loading)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            Icon(
              _error == null ? Icons.sensors_rounded : Icons.info_outline_rounded,
              color: _error == null ? AppColors.lamp : Colors.orangeAccent,
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _loading
                      ? 'Carregando canais automaticamente'
                      : _error == null
                          ? 'Canais públicos disponíveis'
                          : 'Não foi possível carregar os canais',
                  style: AppTypography.bodyStyle(
                    size: 14, weight: 700, color: AppColors.emulsion),
                ),
                const SizedBox(height: 4),
                Text(
                  _loading
                      ? 'Aguarde enquanto o catálogo de TV ao vivo é atualizado.'
                      : _error ?? '${_channels.length} canais encontrados. Escolha um canal para iniciar a transmissão.',
                  style: AppTypography.bodyStyle(
                    size: 11, color: AppColors.screenDim),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: _loading ? null : () => _loadPlaylist(),
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Tentar novamente'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _channelTile(_TvChannel channel) {
    final selected = _selected?.url == channel.url;
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Material(
        color: selected ? AppColors.lamp.withValues(alpha: 0.12) : AppColors.soot,
        borderRadius: BorderRadius.circular(Radii.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.md),
          onTap: () => setState(() => _selected = channel),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Radii.md),
              border: Border.all(color: selected ? AppColors.lamp : AppColors.ash),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 42, height: 42,
                    child: channel.logo == null
                        ? const ColoredBox(
                            color: AppColors.ink,
                            child: Icon(Icons.tv_rounded, color: AppColors.screenDim))
                        : Image.network(
                            channel.logo!,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const ColoredBox(
                              color: AppColors.ink,
                              child: Icon(Icons.tv_rounded, color: AppColors.screenDim)),
                          ),
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(channel.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodyStyle(
                            size: 13, weight: 700, color: AppColors.emulsion)),
                      const SizedBox(height: 3),
                      Text(channel.group,
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodyStyle(
                            size: 10, color: AppColors.screenDim)),
                    ],
                  ),
                ),
                Icon(
                  selected ? Icons.graphic_eq_rounded : Icons.play_circle_outline_rounded,
                  color: selected ? AppColors.lamp : AppColors.screenDim,
                  size: 23,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _statusPill(String label, IconData icon, {bool live = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: live ? AppColors.lamp.withValues(alpha: 0.13) : AppColors.soot,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: live ? AppColors.lamp.withValues(alpha: 0.5) : AppColors.ash),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: live ? AppColors.lamp : AppColors.screenDim),
          const SizedBox(width: 5),
          Text(label, style: AppTypography.monoStyle(
            size: 9, color: live ? AppColors.lamp : AppColors.screenDim)),
        ],
      ),
    );
  }
}


/// Plays a broadcaster's own public YouTube channel inside the app on
/// Android/iOS. The web build opens the same official channel in a browser tab,
/// because Flutter WebView is not supported by this package on web.
class _OfficialYoutubePlayer extends StatefulWidget {
  const _OfficialYoutubePlayer({required this.url, required this.embedUrl});

  final String url;
  final String embedUrl;

  @override
  State<_OfficialYoutubePlayer> createState() => _OfficialYoutubePlayerState();
}

class _OfficialYoutubePlayerState extends State<_OfficialYoutubePlayer> {
  late final WebViewController _controller;
  bool _ready = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) return;
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) {
          if (mounted) setState(() => _ready = true);
        },
        onWebResourceError: (error) {
          if (mounted && error.isForMainFrame == true) {
            setState(() => _error = 'Não foi possível carregar a transmissão oficial.');
          }
        },
      ))
      ..loadHtmlString(
        '<!doctype html><html><head><meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">'
        '<style>html,body{margin:0;padding:0;width:100%;height:100%;background:#000;overflow:hidden}'
        'iframe{position:absolute;inset:0;width:100%;height:100%;border:0}</style></head><body>'
        '<iframe src="${widget.embedUrl}?autoplay=1&playsinline=1" '
        'title="Transmissão oficial" allow="autoplay; encrypted-media; picture-in-picture; fullscreen" '
        'referrerpolicy="strict-origin-when-cross-origin" allowfullscreen></iframe>'
        '</body></html>',
        baseUrl: 'https://telaviva.dev.br/',
      );
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      return ColoredBox(
        color: Colors.black,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.sports_soccer, color: Colors.white, size: 36),
              const SizedBox(height: 10),
              const Text('Transmissão oficial do YouTube',
                  style: TextStyle(color: Colors.white)),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () => launchUrl(Uri.parse(widget.url),
                    mode: LaunchMode.platformDefault),
                icon: const Icon(Icons.play_arrow),
                label: const Text('Assistir GE TV / CazéTV'),
              ),
            ],
          ),
        ),
      );
    }
    if (_error != null) {
      return ColoredBox(
        color: Colors.black,
        child: Center(
          child: Text(_error!, style: const TextStyle(color: Colors.white)),
        ),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        WebViewWidget(controller: _controller),
        if (!_ready)
          const ColoredBox(
            color: Colors.black,
            child: Center(child: CircularProgressIndicator()),
          ),
      ],
    );
  }
}
