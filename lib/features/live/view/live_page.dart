import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
  });

  final String name;
  final String url;
  final String? logo;
  final String group;
  final String tvgId;
}

class LivePage extends StatefulWidget {
  const LivePage({super.key});

  @override
  State<LivePage> createState() => _LivePageState();
}

class _LivePageState extends State<LivePage> {
  static const _playlistKey = 'telaviva_live_m3u_url';
  final _urlController = TextEditingController();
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
  String? _playlistHost;

  @override
  void initState() {
    super.initState();
    _restorePlaylist();
  }

  Future<void> _restorePlaylist() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_playlistKey);
    if (!mounted || saved == null || saved.isEmpty) return;
    _urlController.text = saved;
    await _loadPlaylist(saved, persist: false);
  }

  Future<void> _loadPlaylist([String? raw, bool persist = true]) async {
    final value = (raw ?? _urlController.text).trim();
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
      if (persist) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_playlistKey, value);
      }
      if (!mounted) return;
      setState(() {
        _channels = parsed;
        _selected = parsed.first;
        _group = 'Todos';
        _playlistHost = uri.host;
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
      final group = _attribute(info, 'group-title') ?? 'Outros';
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

  List<String> get _groups => [
        'Todos',
        ...(_channels.map((channel) => channel.group).toSet().toList()..sort()),
      ];

  List<_TvChannel> get _visibleChannels => _channels.where((channel) {
        final matchesGroup = _group == 'Todos' || channel.group == _group;
        final matchesQuery = _query.isEmpty ||
            channel.name.toLowerCase().contains(_query.toLowerCase());
        return matchesGroup && matchesQuery;
      }).toList(growable: false);

  Future<void> _removePlaylist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_playlistKey);
    if (!mounted) return;
    setState(() {
      _channels = const [];
      _selected = null;
      _playlistHost = null;
      _urlController.clear();
      _error = null;
    });
  }

  @override
  void dispose() {
    _urlController.dispose();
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
                _playlistPanel(),
                if (selected != null) ...[
                  const SizedBox(height: Insets.lg),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(Radii.lg),
                    child: ColoredBox(
                      color: Colors.black,
                      child: AspectRatio(
                        aspectRatio: 16 / 9,
                        child: TelaVivaPlayer(
                          key: ValueKey(selected.url),
                          url: selected.url,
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
                      _statusPill('AO VIVO', Icons.circle, live: true),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(selected.group,
                      style: AppTypography.bodyStyle(size: 12, color: AppColors.screenDim)),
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
                            style: AppTypography.bodyStyle(color: AppColors.screenDim)),
                      ),
                    )
                  else
                    ..._visibleChannels.map(_channelTile),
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

  Widget _playlistPanel() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.soot,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: AppColors.ash),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.playlist_play_rounded, color: AppColors.lamp, size: 22),
              const SizedBox(width: 9),
              Expanded(
                child: Text('Adicionar lista M3U',
                    style: AppTypography.bodyStyle(
                      size: 16, weight: 700, color: AppColors.emulsion)),
              ),
              if (_playlistHost != null)
                IconButton(
                  tooltip: 'Remover lista salva',
                  onPressed: _removePlaylist,
                  icon: const Icon(Icons.delete_outline, color: AppColors.screenDim),
                ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            _playlistHost == null
                ? 'Cole o endereço M3U/M3U8 fornecido pelo seu serviço de TV.'
                : 'Lista conectada: $_playlistHost',
            style: AppTypography.bodyStyle(size: 12, color: AppColors.screenDim),
          ),
          const SizedBox(height: Insets.md),
          TextField(
            controller: _urlController,
            keyboardType: TextInputType.url,
            style: const TextStyle(color: AppColors.emulsion, fontSize: 13),
            decoration: InputDecoration(
              hintText: 'https://servidor.com/lista.m3u',
              hintStyle: const TextStyle(color: AppColors.screenDim),
              prefixIcon: const Icon(Icons.link_rounded, color: AppColors.screenDim),
              filled: true,
              fillColor: AppColors.ink,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(Radii.md),
                borderSide: BorderSide(color: AppColors.ash)),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(Radii.md),
                borderSide: BorderSide(color: AppColors.ash)),
            ),
            onSubmitted: (_) => _loadPlaylist(),
          ),
          const SizedBox(height: Insets.sm),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _loading ? null : _loadPlaylist,
              icon: _loading
                  ? const SizedBox(width: 16, height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.wifi_tethering_rounded),
              label: Text(_loading ? 'Conectando...' : 'Conectar lista'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.lamp,
                foregroundColor: AppColors.ink,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: Insets.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.error_outline, color: Colors.orangeAccent, size: 17),
                const SizedBox(width: 7),
                Expanded(child: Text(_error!,
                  style: AppTypography.bodyStyle(size: 12, color: Colors.orangeAccent))),
              ],
            ),
          ],
          if (_playlistHost != null && _channels.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Sua lista é salva neste dispositivo para a próxima abertura.',
                  style: AppTypography.bodyStyle(size: 10, color: AppColors.screenDim)),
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
