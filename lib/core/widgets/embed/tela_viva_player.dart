import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:collection/collection.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:telaviva/core/widgets/embed/player_platform_controls_stub.dart'
    if (dart.library.io) 'package:telaviva/core/widgets/embed/player_platform_controls_native.dart'
    as platformControls;

/// TelaViva's advanced playback engine.
///
/// Native platforms use libmpv/FFmpeg through MediaKit. Browser playback uses
/// the browser media stack and remains subject to browser codec/protocol limits.
class TelaVivaPlayer extends StatefulWidget {
  const TelaVivaPlayer({
    required this.url,
    this.headers = const {},
    this.onPlaybackError,
    super.key,
  });

  final String url;
  final Map<String, String> headers;
  final ValueChanged<String>? onPlaybackError;

  @override
  State<TelaVivaPlayer> createState() => _TelaVivaPlayerState();
}

class _TelaVivaPlayerState extends State<TelaVivaPlayer> {
  late final Player _player;
  late final VideoController _videoController;
  bool _opening = true;
  String? _openError;
  double _rate = 1;
  StreamSubscription<String>? _errorSubscription;
  int _openGeneration = 0;
  String? _pendingPlayerError;

  @override
  void initState() {
    super.initState();
    _player = Player(
      configuration: const PlayerConfiguration(
        title: 'TelaViva',
        libass: true,
        pitch: true,
        protocolWhitelist: [
          'udp', 'udplite', 'rtp', 'tcp', 'sctp', 'tls', 'data', 'file',
          'http', 'https', 'crypto', 'rtsp', 'rtmp', 'rtmps', 'rtmpe',
          'rtmpt', 'rtmpte', 'rtmpts', 'srt', 'srtp', 'rist', 'ftp',
          'ftps', 'gopher', 'icecast', 'mmsh', 'mmst', 'mms', 'unix',
        ],
      ),
    );
    _videoController = VideoController(_player);
    _errorSubscription = _player.stream.error.listen((error) {
      if (error.isEmpty || !mounted) return;
      if (_opening) {
        _pendingPlayerError = error;
      } else {
        _reportError(error);
      }
    });
    _openSource();
  }

  Future<void> _openSource() async {
    final generation = ++_openGeneration;
    if (mounted) {
      setState(() {
        _opening = true;
        _openError = null;
      });
    }
    _pendingPlayerError = null;
    try {
      // Stop a timed-out or previous open before retrying. Without this,
      // overlapping open requests can race and leave the old source active.
      await _player.stop();
      if (!mounted || generation != _openGeneration) return;
      _pendingPlayerError = null;
      await _player
          .open(Media(widget.url, httpHeaders: widget.headers))
          .timeout(const Duration(seconds: 35));
      if (!mounted || generation != _openGeneration) return;
      await _preferPortugueseAudio();
      if (!mounted || generation != _openGeneration) return;
      final pendingError = _pendingPlayerError;
      if (pendingError != null && pendingError.isNotEmpty) {
        _reportError(pendingError);
      } else {
        setState(() => _opening = false);
      }
    } on Object catch (error) {
      if (!mounted || generation != _openGeneration) return;
      _reportError(error.toString());
    }
  }

  /// Prefer a Portuguese dub whenever the source exposes one. Keep the
  /// provider's automatic/default track when no Portuguese track is available.
  Future<void> _preferPortugueseAudio() async {
    bool isPortuguese(AudioTrack track) {
      final language = (track.language ?? '').toLowerCase().replaceAll('_', '-');
      final title = (track.title ?? '').toLowerCase();
      return language == 'pt' ||
          language.startsWith('pt-') ||
          title.contains('português') ||
          title.contains('portugues') ||
          title.contains('portuguese') ||
          title.contains('brasil') ||
          title.contains('brazil');
    }

    var tracks = _player.state.tracks.audio;
    if (!tracks.any(isPortuguese)) {
      try {
        final updated = await _player.stream.tracks
            .firstWhere((value) => value.audio.any(isPortuguese))
            .timeout(const Duration(seconds: 4));
        tracks = updated.audio;
      } on TimeoutException {
        return;
      } on Object {
        return;
      }
    }
    final preferred = tracks.where(isPortuguese).firstOrNull;
    if (preferred != null) {
      try {
        await _player.setAudioTrack(preferred);
      } on Object {
        // A stream can disappear while its tracks are being enumerated.
      }
    }
  }

  void _reportError(String error) {
    if (!mounted || _openError != null) return;
    setState(() {
      _opening = false;
      _openError = error;
    });
    widget.onPlaybackError?.call(error);
  }

  @override
  void didUpdateWidget(covariant TelaVivaPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url || !mapEquals(oldWidget.headers, widget.headers)) {
      _rate = 1;
      _openSource();
    }
  }

  @override
  void dispose() {
    _openGeneration++;
    unawaited(_errorSubscription?.cancel());
    unawaited(_player.dispose());
    super.dispose();
  }

  String _time(Duration value) {
    final hours = value.inHours;
    final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }

  String _videoLabel(VideoTrack track) {
    final resolution = track.h == null ? '' : ' · ${track.h}p';
    final title = track.title ?? track.language ?? 'Vídeo';
    return '$title$resolution';
  }

  String _friendlyLanguage(String? raw) {
    final value = raw?.trim() ?? '';
    if (value.isEmpty) return '';
    final normalized = value.toLowerCase().replaceAll('_', '-');
    const names = <String, String>{
      'pt': 'Português',
      'português': 'Português',
      'portugues': 'Português',
      'portuguese': 'Português',
      'pt-br': 'Português (Brasil)',
      'pt-pt': 'Português (Portugal)',
      'por': 'Português',
      'en': 'Inglês',
      'en-us': 'Inglês (EUA)',
      'en-gb': 'Inglês (Reino Unido)',
      'eng': 'Inglês',
      'english': 'Inglês',
      'es': 'Espanhol',
      'spa': 'Espanhol',
      'spanish': 'Espanhol',
      'español': 'Espanhol',
      'fr': 'Francês',
      'fra': 'Francês',
      'fre': 'Francês',
      'french': 'Francês',
      'de': 'Alemão',
      'deu': 'Alemão',
      'ger': 'Alemão',
      'german': 'Alemão',
      'it': 'Italiano',
      'ita': 'Italiano',
      'ja': 'Japonês',
      'jpn': 'Japonês',
      'ko': 'Coreano',
      'kor': 'Coreano',
      'zh': 'Chinês',
      'zho': 'Chinês',
      'chi': 'Chinês',
      'ru': 'Russo',
      'rus': 'Russo',
      'ar': 'Árabe',
      'ara': 'Árabe',
      'hi': 'Hindi',
      'hin': 'Hindi',
    };
    return names[normalized] ?? names[normalized.split('-').first] ?? value;
  }

  String _trackLabel({
    required String? title,
    required String? language,
    required String fallback,
  }) {
    final cleanTitle = title?.trim() ?? '';
    final languageName = _friendlyLanguage(language);
    final genericTitle = RegExp(
      r'^(track|audio|subtitle|stream)\s*\d*$',
      caseSensitive: false,
    ).hasMatch(cleanTitle);
    if (cleanTitle.isEmpty || genericTitle) {
      return languageName.isNotEmpty ? languageName : fallback;
    }
    final titleName = _friendlyLanguage(cleanTitle);
    if (titleName != cleanTitle) return titleName;
    if (languageName.isNotEmpty &&
        languageName.toLowerCase() != cleanTitle.toLowerCase()) {
      return '$languageName · $cleanTitle';
    }
    return cleanTitle;
  }

  String _audioLabel(AudioTrack track) => _trackLabel(
        title: track.title,
        language: track.language,
        fallback: track.codec ?? 'Áudio ${track.id}',
      );

  String _subtitleLabel(SubtitleTrack track) => _trackLabel(
        title: track.title,
        language: track.language,
        fallback: 'Legenda ${track.id}',
      );
  Future<void> _showExternalTrackDialog({required bool subtitle}) async {
    final field = TextEditingController();
    final uri = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF202020),
        title: Text(
          subtitle ? 'Adicionar legenda' : 'Adicionar áudio',
          style: const TextStyle(color: Colors.white),
        ),
        content: TextField(
          controller: field,
          keyboardType: TextInputType.url,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'https://...',
            hintStyle: TextStyle(color: Colors.white54),
            labelText: 'URL do arquivo',
            labelStyle: TextStyle(color: Colors.white70),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, field.text.trim()),
            child: const Text('Adicionar'),
          ),
        ],
      ),
    );
    field.dispose();
    if (uri == null || uri.isEmpty) return;
    final parsed = Uri.tryParse(uri);
    if (parsed == null ||
        (parsed.scheme != 'https' && parsed.scheme != 'http')) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Informe um endereço HTTP ou HTTPS válido.')),
        );
      }
      return;
    }
    if (subtitle) {
      await _player.setSubtitleTrack(
        SubtitleTrack.uri(uri, title: 'Legenda externa'),
      );
    } else {
      await _player.setAudioTrack(
        AudioTrack.uri(uri, title: 'Áudio externo'),
      );
    }
  }

  Future<void> _openFullscreen() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _TelaVivaFullscreen(
          controller: _videoController,
          player: _player,
        ),
      ),
    );
  }

  Widget _qualityControls() {
    final isHls = Uri.tryParse(widget.url)?.path.toLowerCase().endsWith('.m3u8') ?? false;
    if (kIsWeb || !isHls) {
      return const SizedBox.shrink();
    }
    return PopupMenuButton<String>(
      tooltip: 'Qualidade da transmissão HLS',
      color: const Color(0xFF202020),
      onSelected: (value) async {
        await platformControls.setHlsBitrate(_player, value);
      },
      itemBuilder: (context) => const [
        PopupMenuItem<String>(
          value: 'max',
          child: Text('Automático / melhor disponível', style: TextStyle(color: Colors.white)),
        ),
        PopupMenuItem<String>(
          value: 'min',
          child: Text('Economia de dados', style: TextStyle(color: Colors.white)),
        ),
        PopupMenuItem<String>(
          value: '1500000',
          child: Text('Até 1,5 Mbps', style: TextStyle(color: Colors.white)),
        ),
        PopupMenuItem<String>(
          value: '3000000',
          child: Text('Até 3 Mbps', style: TextStyle(color: Colors.white)),
        ),
        PopupMenuItem<String>(
          value: '5000000',
          child: Text('Até 5 Mbps', style: TextStyle(color: Colors.white)),
        ),
      ],
      icon: const Icon(Icons.hd_rounded, color: Colors.white),
    );
  }

  Widget _trackControls(Tracks tracks) {
    final videos = tracks.video.where((track) => track.id != 'auto' && track.id != 'no').toList();
    final audios = tracks.audio.where((track) => track.id != 'auto' && track.id != 'no').toList();
    final subtitles = tracks.subtitle.where((track) => track.id != 'auto' && track.id != 'no').toList();

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (videos.length > 1)
          PopupMenuButton<VideoTrack>(
            tooltip: 'Qualidade / faixa de vídeo',
            color: const Color(0xFF202020),
            onSelected: _player.setVideoTrack,
            itemBuilder: (context) => videos
                .map((track) => PopupMenuItem<VideoTrack>(
                      value: track,
                      child: Text(_videoLabel(track), style: const TextStyle(color: Colors.white)),
                    ))
                .toList(),
            icon: const Icon(Icons.high_quality_outlined, color: Colors.white),
          ),
        PopupMenuButton<String>(
          tooltip: 'Idioma do áudio',
          color: const Color(0xFF202020),
          onSelected: (id) async {
            if (id == '__auto__') {
              await _player.setAudioTrack(AudioTrack.auto());
            } else if (id == '__off__') {
              await _player.setAudioTrack(AudioTrack.no());
            } else if (id == '__external__') {
              await _showExternalTrackDialog(subtitle: false);
            } else {
              final track = audios.where((item) => item.id == id).firstOrNull;
              if (track != null) await _player.setAudioTrack(track);
            }
          },
          itemBuilder: (context) => [
            const PopupMenuItem<String>(
              value: '__auto__',
              child: Text('Automático', style: TextStyle(color: Colors.white)),
            ),
            ...audios.map((track) => PopupMenuItem<String>(
                  value: track.id,
                  child: Text(_audioLabel(track), style: const TextStyle(color: Colors.white)),
                )),
            const PopupMenuItem<String>(
              value: '__off__',
              child: Text('Sem áudio', style: TextStyle(color: Colors.white)),
            ),
            const PopupMenuItem<String>(
              value: '__external__',
              child: Text('Adicionar áudio externo', style: TextStyle(color: Colors.white)),
            ),
          ],
          icon: const Icon(Icons.audiotrack_rounded, color: Colors.white),
        ),
        PopupMenuButton<String>(
          tooltip: 'Legendas',
          color: const Color(0xFF202020),
          onSelected: (id) async {
            if (id == '__off__') {
              await _player.setSubtitleTrack(SubtitleTrack.no());
            } else if (id == '__auto__') {
              await _player.setSubtitleTrack(SubtitleTrack.auto());
            } else if (id == '__external__') {
              await _showExternalTrackDialog(subtitle: true);
            } else {
              final track = subtitles.where((item) => item.id == id).firstOrNull;
              if (track != null) await _player.setSubtitleTrack(track);
            }
          },
          itemBuilder: (context) => [
            const PopupMenuItem<String>(
              value: '__auto__',
              child: Text('Automáticos', style: TextStyle(color: Colors.white)),
            ),
            const PopupMenuItem<String>(
              value: '__off__',
              child: Text('Desativar', style: TextStyle(color: Colors.white)),
            ),
            ...subtitles.map((track) => PopupMenuItem<String>(
                  value: track.id,
                  child: Text(_subtitleLabel(track), style: const TextStyle(color: Colors.white)),
                )),
            const PopupMenuItem<String>(
              value: '__external__',
              child: Text('Adicionar legenda externa', style: TextStyle(color: Colors.white)),
            ),
          ],
          icon: const Icon(Icons.subtitles_rounded, color: Colors.white),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_openError != null) {
      return _PlaybackError(message: _openError!, onRetry: _openSource);
    }

    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Video(
            controller: _videoController,
            controls: (state) => const SizedBox.shrink(),
            subtitleViewConfiguration: const SubtitleViewConfiguration(
              style: TextStyle(
                color: Colors.white,
                fontSize: 22,
                backgroundColor: Color(0xCC000000),
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
              padding: EdgeInsets.all(20),
            ),
          ),
          StreamBuilder<String>(
            stream: _player.stream.error,
            builder: (context, snapshot) {
              if (snapshot.data == null || snapshot.data!.isEmpty) {
                return const SizedBox.shrink();
              }
              return _PlaybackError(message: snapshot.data!, onRetry: _openSource);
            },
          ),
          StreamBuilder<bool>(
            stream: _player.stream.buffering,
            initialData: true,
            builder: (context, snapshot) {
              if (!(snapshot.data ?? false) && !_opening) {
                return const SizedBox.shrink();
              }
              return const Center(
                child: CircularProgressIndicator(color: Colors.white),
              );
            },
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  tooltip: 'Tela cheia',
                  onPressed: _openFullscreen,
                  icon: const Icon(Icons.fullscreen_rounded, color: Colors.white),
                ),
              ),
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 8,
            child: SafeArea(
              top: false,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.black.withValues(alpha: 0), Colors.black.withValues(alpha: .82)],
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.only(top: 16, bottom: 4),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StreamBuilder<Duration>(
                        stream: _player.stream.position,
                        initialData: Duration.zero,
                        builder: (context, positionSnapshot) {
                          final position = positionSnapshot.data ?? Duration.zero;
                          return StreamBuilder<Duration>(
                            stream: _player.stream.duration,
                            initialData: _player.state.duration,
                            builder: (context, durationSnapshot) {
                              final duration = durationSnapshot.data ?? Duration.zero;
                              final max = duration.inMilliseconds.toDouble().clamp(1, double.infinity).toDouble();
                              final value = position.inMilliseconds.toDouble().clamp(0, max).toDouble();
                              return Column(
                                children: [
                                  Slider(
                                    value: value,
                                    max: max,
                                    onChanged: duration == Duration.zero
                                        ? null
                                        : (next) => _player.seek(Duration(milliseconds: next.round())),
                                    activeColor: Colors.white,
                                    inactiveColor: Colors.white38,
                                  ),
                                  Row(
                                    children: [
                                      Text(
                                        '${_time(position)} / ${_time(duration)}',
                                        style: const TextStyle(color: Colors.white, fontSize: 11),
                                      ),
                                      const Spacer(),
                                      StreamBuilder<Tracks>(
                                        stream: _player.stream.tracks,
                                        initialData: _player.state.tracks,
                                        builder: (context, snapshot) => _trackControls(snapshot.data ?? _player.state.tracks),
                                      ),
                                      _qualityControls(),
                                      PopupMenuButton<double>(
                                        initialValue: _rate,
                                        tooltip: 'Velocidade',
                                        color: const Color(0xFF202020),
                                        onSelected: (rate) {
                                          setState(() => _rate = rate);
                                          _player.setRate(rate);
                                        },
                                        itemBuilder: (context) => <double>[0.5, 0.75, 1, 1.25, 1.5, 2]
                                            .map((rate) => PopupMenuItem<double>(
                                                  value: rate,
                                                  child: Text('${rate}x', style: const TextStyle(color: Colors.white)),
                                                ))
                                            .toList(),
                                        child: Padding(
                                          padding: const EdgeInsets.all(8),
                                          child: Text('${_rate}x', style: const TextStyle(color: Colors.white, fontSize: 12)),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              );
                            },
                          );
                        },
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            tooltip: 'Voltar 10 segundos',
                            color: Colors.white,
                            onPressed: () {
                              final target = math.max(
                                0,
                                _player.state.position.inMilliseconds - 10000,
                              );
                              _player.seek(Duration(milliseconds: target));
                            },
                            icon: const Icon(Icons.replay_10_rounded),
                          ),
                          StreamBuilder<bool>(
                            stream: _player.stream.playing,
                            initialData: _player.state.playing,
                            builder: (context, snapshot) => IconButton(
                              tooltip: (snapshot.data ?? false) ? 'Pausar' : 'Reproduzir',
                              iconSize: 42,
                              color: Colors.white,
                              onPressed: _player.playOrPause,
                              icon: Icon((snapshot.data ?? false)
                                  ? Icons.pause_circle_filled
                                  : Icons.play_circle_fill),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Avançar 10 segundos',
                            color: Colors.white,
                            onPressed: () {
                              final duration = _player.state.duration.inMilliseconds;
                              final target = math.min(
                                duration > 0 ? duration : 0x7fffffff,
                                _player.state.position.inMilliseconds + 10000,
                              );
                              _player.seek(Duration(milliseconds: target));
                            },
                            icon: const Icon(Icons.forward_10_rounded),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlaybackError extends StatelessWidget {
  const _PlaybackError({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: Colors.black,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline_rounded, color: Colors.white70, size: 34),
                const SizedBox(height: 12),
                const Text(
                  'Não foi possível reproduzir esta transmissão.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Tooltip(
                  message: message,
                  child: const Text(
                    'A fonte não conseguiu iniciar a reprodução. Selecione outra fonte ou tente novamente.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ),
                if (onRetry != null) ...[
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Tentar novamente'),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
}

class _TelaVivaFullscreen extends StatefulWidget {
  const _TelaVivaFullscreen({required this.controller, required this.player});

  final VideoController controller;
  final Player player;

  @override
  State<_TelaVivaFullscreen> createState() => _TelaVivaFullscreenState();
}

class _TelaVivaFullscreenState extends State<_TelaVivaFullscreen> {
  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Video(
              controller: widget.controller,
              controls: AdaptiveVideoControls,
              subtitleViewConfiguration: const SubtitleViewConfiguration(
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  backgroundColor: Color(0xCC000000),
                ),
                textAlign: TextAlign.center,
                padding: EdgeInsets.all(24),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: SafeArea(
                child: IconButton(
                  tooltip: 'Sair da tela cheia',
                  color: Colors.white,
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.fullscreen_exit_rounded, size: 30),
                ),
              ),
            ),
          ],
        ),
      );
}
,
      caseSensitive: false,
    ).hasMatch(cleanTitle);
    if (cleanTitle.isEmpty || genericTitle) {
      return languageName.isNotEmpty ? languageName : fallback;
    }
    final titleName = _friendlyLanguage(cleanTitle);
    if (titleName != cleanTitle) return titleName;
    if (languageName.isNotEmpty &&
        languageName.toLowerCase() != cleanTitle.toLowerCase()) {
      return '$languageName · $cleanTitle';
    }
    return cleanTitle;
  }

  String _audioLabel(AudioTrack track) => _trackLabel(
        title: track.title,
        language: track.language,
        fallback: track.codec ?? 'Áudio ${track.id}',
      );

  String _subtitleLabel(SubtitleTrack track) => _trackLabel(
        title: track.title,
        language: track.language,
        fallback: 'Legenda ${track.id}',
      );

  Future<void> _showExternalTrackDialog({required bool subtitle}) async {
    final field = TextEditingController();
    final uri = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF202020),
        title: Text(
          subtitle ? 'Adicionar legenda' : 'Adicionar áudio',
          style: const TextStyle(color: Colors.white),
        ),
        content: TextField(
          controller: field,
          keyboardType: TextInputType.url,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'https://...',
            hintStyle: TextStyle(color: Colors.white54),
            labelText: 'URL do arquivo',
            labelStyle: TextStyle(color: Colors.white70),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, field.text.trim()),
            child: const Text('Adicionar'),
          ),
        ],
      ),
    );
    field.dispose();
    if (uri == null || uri.isEmpty) return;
    final parsed = Uri.tryParse(uri);
    if (parsed == null ||
        (parsed.scheme != 'https' && parsed.scheme != 'http')) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Informe um endereço HTTP ou HTTPS válido.')),
        );
      }
      return;
    }
    if (subtitle) {
      await _player.setSubtitleTrack(
        SubtitleTrack.uri(uri, title: 'Legenda externa'),
      );
    } else {
      await _player.setAudioTrack(
        AudioTrack.uri(uri, title: 'Áudio externo'),
      );
    }
  }

  Future<void> _openFullscreen() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _TelaVivaFullscreen(
          controller: _videoController,
          player: _player,
        ),
      ),
    );
  }

  Widget _qualityControls() {
    final isHls = Uri.tryParse(widget.url)?.path.toLowerCase().endsWith('.m3u8') ?? false;
    if (kIsWeb || !isHls) {
      return const SizedBox.shrink();
    }
    return PopupMenuButton<String>(
      tooltip: 'Qualidade da transmissão HLS',
      color: const Color(0xFF202020),
      onSelected: (value) async {
        await platformControls.setHlsBitrate(_player, value);
      },
      itemBuilder: (context) => const [
        PopupMenuItem<String>(
          value: 'max',
          child: Text('Automático / melhor disponível', style: TextStyle(color: Colors.white)),
        ),
        PopupMenuItem<String>(
          value: 'min',
          child: Text('Economia de dados', style: TextStyle(color: Colors.white)),
        ),
        PopupMenuItem<String>(
          value: '1500000',
          child: Text('Até 1,5 Mbps', style: TextStyle(color: Colors.white)),
        ),
        PopupMenuItem<String>(
          value: '3000000',
          child: Text('Até 3 Mbps', style: TextStyle(color: Colors.white)),
        ),
        PopupMenuItem<String>(
          value: '5000000',
          child: Text('Até 5 Mbps', style: TextStyle(color: Colors.white)),
        ),
      ],
      icon: const Icon(Icons.hd_rounded, color: Colors.white),
    );
  }

  Widget _trackControls(Tracks tracks) {
    final videos = tracks.video.where((track) => track.id != 'auto' && track.id != 'no').toList();
    final audios = tracks.audio.where((track) => track.id != 'auto' && track.id != 'no').toList();
    final subtitles = tracks.subtitle.where((track) => track.id != 'auto' && track.id != 'no').toList();

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (videos.length > 1)
          PopupMenuButton<VideoTrack>(
            tooltip: 'Qualidade / faixa de vídeo',
            color: const Color(0xFF202020),
            onSelected: _player.setVideoTrack,
            itemBuilder: (context) => videos
                .map((track) => PopupMenuItem<VideoTrack>(
                      value: track,
                      child: Text(_videoLabel(track), style: const TextStyle(color: Colors.white)),
                    ))
                .toList(),
            icon: const Icon(Icons.high_quality_outlined, color: Colors.white),
          ),
        PopupMenuButton<String>(
          tooltip: 'Idioma do áudio',
          color: const Color(0xFF202020),
          onSelected: (id) async {
            if (id == '__auto__') {
              await _player.setAudioTrack(AudioTrack.auto());
            } else if (id == '__off__') {
              await _player.setAudioTrack(AudioTrack.no());
            } else if (id == '__external__') {
              await _showExternalTrackDialog(subtitle: false);
            } else {
              final track = audios.where((item) => item.id == id).firstOrNull;
              if (track != null) await _player.setAudioTrack(track);
            }
          },
          itemBuilder: (context) => [
            const PopupMenuItem<String>(
              value: '__auto__',
              child: Text('Automático', style: TextStyle(color: Colors.white)),
            ),
            ...audios.map((track) => PopupMenuItem<String>(
                  value: track.id,
                  child: Text(_audioLabel(track), style: const TextStyle(color: Colors.white)),
                )),
            const PopupMenuItem<String>(
              value: '__off__',
              child: Text('Sem áudio', style: TextStyle(color: Colors.white)),
            ),
            const PopupMenuItem<String>(
              value: '__external__',
              child: Text('Adicionar áudio externo', style: TextStyle(color: Colors.white)),
            ),
          ],
          icon: const Icon(Icons.audiotrack_rounded, color: Colors.white),
        ),
        PopupMenuButton<String>(
          tooltip: 'Legendas',
          color: const Color(0xFF202020),
          onSelected: (id) async {
            if (id == '__off__') {
              await _player.setSubtitleTrack(SubtitleTrack.no());
            } else if (id == '__auto__') {
              await _player.setSubtitleTrack(SubtitleTrack.auto());
            } else if (id == '__external__') {
              await _showExternalTrackDialog(subtitle: true);
            } else {
              final track = subtitles.where((item) => item.id == id).firstOrNull;
              if (track != null) await _player.setSubtitleTrack(track);
            }
          },
          itemBuilder: (context) => [
            const PopupMenuItem<String>(
              value: '__auto__',
              child: Text('Automáticos', style: TextStyle(color: Colors.white)),
            ),
            const PopupMenuItem<String>(
              value: '__off__',
              child: Text('Desativar', style: TextStyle(color: Colors.white)),
            ),
            ...subtitles.map((track) => PopupMenuItem<String>(
                  value: track.id,
                  child: Text(_subtitleLabel(track), style: const TextStyle(color: Colors.white)),
                )),
            const PopupMenuItem<String>(
              value: '__external__',
              child: Text('Adicionar legenda externa', style: TextStyle(color: Colors.white)),
            ),
          ],
          icon: const Icon(Icons.subtitles_rounded, color: Colors.white),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_openError != null) {
      return _PlaybackError(message: _openError!, onRetry: _openSource);
    }

    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Video(
            controller: _videoController,
            controls: (state) => const SizedBox.shrink(),
            subtitleViewConfiguration: const SubtitleViewConfiguration(
              style: TextStyle(
                color: Colors.white,
                fontSize: 22,
                backgroundColor: Color(0xCC000000),
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
              padding: EdgeInsets.all(20),
            ),
          ),
          StreamBuilder<String>(
            stream: _player.stream.error,
            builder: (context, snapshot) {
              if (snapshot.data == null || snapshot.data!.isEmpty) {
                return const SizedBox.shrink();
              }
              return _PlaybackError(message: snapshot.data!, onRetry: _openSource);
            },
          ),
          StreamBuilder<bool>(
            stream: _player.stream.buffering,
            initialData: true,
            builder: (context, snapshot) {
              if (!(snapshot.data ?? false) && !_opening) {
                return const SizedBox.shrink();
              }
              return const Center(
                child: CircularProgressIndicator(color: Colors.white),
              );
            },
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  tooltip: 'Tela cheia',
                  onPressed: _openFullscreen,
                  icon: const Icon(Icons.fullscreen_rounded, color: Colors.white),
                ),
              ),
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 8,
            child: SafeArea(
              top: false,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.black.withValues(alpha: 0), Colors.black.withValues(alpha: .82)],
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.only(top: 16, bottom: 4),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StreamBuilder<Duration>(
                        stream: _player.stream.position,
                        initialData: Duration.zero,
                        builder: (context, positionSnapshot) {
                          final position = positionSnapshot.data ?? Duration.zero;
                          return StreamBuilder<Duration>(
                            stream: _player.stream.duration,
                            initialData: _player.state.duration,
                            builder: (context, durationSnapshot) {
                              final duration = durationSnapshot.data ?? Duration.zero;
                              final max = duration.inMilliseconds.toDouble().clamp(1, double.infinity).toDouble();
                              final value = position.inMilliseconds.toDouble().clamp(0, max).toDouble();
                              return Column(
                                children: [
                                  Slider(
                                    value: value,
                                    max: max,
                                    onChanged: duration == Duration.zero
                                        ? null
                                        : (next) => _player.seek(Duration(milliseconds: next.round())),
                                    activeColor: Colors.white,
                                    inactiveColor: Colors.white38,
                                  ),
                                  Row(
                                    children: [
                                      Text(
                                        '${_time(position)} / ${_time(duration)}',
                                        style: const TextStyle(color: Colors.white, fontSize: 11),
                                      ),
                                      const Spacer(),
                                      StreamBuilder<Tracks>(
                                        stream: _player.stream.tracks,
                                        initialData: _player.state.tracks,
                                        builder: (context, snapshot) => _trackControls(snapshot.data ?? _player.state.tracks),
                                      ),
                                      _qualityControls(),
                                      PopupMenuButton<double>(
                                        initialValue: _rate,
                                        tooltip: 'Velocidade',
                                        color: const Color(0xFF202020),
                                        onSelected: (rate) {
                                          setState(() => _rate = rate);
                                          _player.setRate(rate);
                                        },
                                        itemBuilder: (context) => <double>[0.5, 0.75, 1, 1.25, 1.5, 2]
                                            .map((rate) => PopupMenuItem<double>(
                                                  value: rate,
                                                  child: Text('${rate}x', style: const TextStyle(color: Colors.white)),
                                                ))
                                            .toList(),
                                        child: Padding(
                                          padding: const EdgeInsets.all(8),
                                          child: Text('${_rate}x', style: const TextStyle(color: Colors.white, fontSize: 12)),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              );
                            },
                          );
                        },
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            tooltip: 'Voltar 10 segundos',
                            color: Colors.white,
                            onPressed: () {
                              final target = math.max(
                                0,
                                _player.state.position.inMilliseconds - 10000,
                              );
                              _player.seek(Duration(milliseconds: target));
                            },
                            icon: const Icon(Icons.replay_10_rounded),
                          ),
                          StreamBuilder<bool>(
                            stream: _player.stream.playing,
                            initialData: _player.state.playing,
                            builder: (context, snapshot) => IconButton(
                              tooltip: (snapshot.data ?? false) ? 'Pausar' : 'Reproduzir',
                              iconSize: 42,
                              color: Colors.white,
                              onPressed: _player.playOrPause,
                              icon: Icon((snapshot.data ?? false)
                                  ? Icons.pause_circle_filled
                                  : Icons.play_circle_fill),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Avançar 10 segundos',
                            color: Colors.white,
                            onPressed: () {
                              final duration = _player.state.duration.inMilliseconds;
                              final target = math.min(
                                duration > 0 ? duration : 0x7fffffff,
                                _player.state.position.inMilliseconds + 10000,
                              );
                              _player.seek(Duration(milliseconds: target));
                            },
                            icon: const Icon(Icons.forward_10_rounded),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlaybackError extends StatelessWidget {
  const _PlaybackError({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: Colors.black,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline_rounded, color: Colors.white70, size: 34),
                const SizedBox(height: 12),
                const Text(
                  'Não foi possível reproduzir esta transmissão.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Tooltip(
                  message: message,
                  child: const Text(
                    'A fonte não conseguiu iniciar a reprodução. Selecione outra fonte ou tente novamente.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ),
                if (onRetry != null) ...[
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Tentar novamente'),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
}

class _TelaVivaFullscreen extends StatefulWidget {
  const _TelaVivaFullscreen({required this.controller, required this.player});

  final VideoController controller;
  final Player player;

  @override
  State<_TelaVivaFullscreen> createState() => _TelaVivaFullscreenState();
}

class _TelaVivaFullscreenState extends State<_TelaVivaFullscreen> {
  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Video(
              controller: widget.controller,
              controls: AdaptiveVideoControls,
              subtitleViewConfiguration: const SubtitleViewConfiguration(
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  backgroundColor: Color(0xCC000000),
                ),
                textAlign: TextAlign.center,
                padding: EdgeInsets.all(24),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: SafeArea(
                child: IconButton(
                  tooltip: 'Sair da tela cheia',
                  color: Colors.white,
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.fullscreen_exit_rounded, size: 30),
                ),
              ),
            ),
          ],
        ),
      );
}
