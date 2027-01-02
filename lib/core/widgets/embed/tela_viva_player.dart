import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:collection/collection.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// TelaViva's advanced playback engine.
///
/// Native platforms use libmpv/FFmpeg through MediaKit. Browser playback uses
/// the browser media stack and remains subject to browser codec/protocol limits.
class TelaVivaPlayer extends StatefulWidget {
  const TelaVivaPlayer({
    required this.url,
    this.headers = const {},
    this.onPlaybackError,
    this.onPlaybackEvent,
    this.fillScreen = false,
    super.key,
  });

  final String url;
  final Map<String, String> headers;
  final ValueChanged<String>? onPlaybackError;
  final void Function(String eventType, String sessionId, Duration position, Duration duration)? onPlaybackEvent;
  final bool fillScreen;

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
  StreamSubscription<bool>? _playingSubscription;
  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<bool>? _completedSubscription;
  late final String _analyticsSessionId;
  int _lastAnalyticsPosition = -30;
  bool _analyticsStarted = false;
  bool _analyticsCompleted = false;
  bool _hasRequestedSource = false;
  bool _hasStartedPlayback = false;
  int _openGeneration = 0;
  bool _controlsVisible = true;
  bool _touchLocked = false;
  double? _dragStartX;
  Duration? _dragStartPosition;
  Duration _dragDelta = Duration.zero;
  Timer? _controlsTimer;
  Timer? _startupTimer;

  void _showControls() {
    if (!mounted || _touchLocked) return;
    setState(() => _controlsVisible = true);
    _controlsTimer?.cancel();
    _controlsTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && !_touchLocked && _player.state.playing) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _toggleControls() {
    if (_touchLocked) return;
    if (_controlsVisible) {
      _controlsTimer?.cancel();
      setState(() => _controlsVisible = false);
    } else {
      _showControls();
    }
  }

  void _seekBy(Duration delta) {
    final duration = _player.state.duration;
    final target = _player.state.position + delta;
    final clamped = target < Duration.zero
        ? Duration.zero
        : (duration > Duration.zero && target > duration ? duration : target);
    unawaited(_player.seek(clamped));
  }

  void _dragStart(DragStartDetails details) {
    if (_touchLocked) return;
    _dragStartX = details.globalPosition.dx;
    _dragStartPosition = _player.state.position;
    _dragDelta = Duration.zero;
  }

  void _dragUpdate(DragUpdateDetails details, double width) {
    if (_touchLocked || _dragStartX == null || width <= 0) return;
    final seconds = (details.delta.dx / width * 120).round();
    _dragDelta += Duration(seconds: seconds);
    if (mounted) setState(() {});
  }

  void _dragEnd(DragEndDetails details) {
    if (_touchLocked || _dragStartPosition == null) return;
    final duration = _player.state.duration;
    final target = _dragStartPosition! + _dragDelta;
    final clamped = target < Duration.zero
        ? Duration.zero
        : (duration > Duration.zero && target > duration ? duration : target);
    unawaited(_player.seek(clamped));
    _dragStartX = null;
    _dragStartPosition = null;
    _dragDelta = Duration.zero;
    _showControls();
  }

  @override
  void initState() {
    super.initState();
    _analyticsSessionId = _newAnalyticsSessionId();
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
    _playingSubscription = _player.stream.playing.listen((playing) {
      if (playing) {
        _hasStartedPlayback = true;
        _startupTimer?.cancel();
        _startupTimer = null;
        // Hide the overlay automatically once playback begins.
        _showControls();
      }
    });
    _errorSubscription = _player.stream.error.listen((error) {
      if (error.isEmpty || !mounted) return;

      // An error before the first frame means this source never started.
      // After playback begins, only fail over for errors while actually
      // playing; warnings emitted during an intentional pause are ignored.
      if (!_hasStartedPlayback || _player.state.playing) {
        _reportError(error);
      }
    });
    _openSource();
  }

  String _newAnalyticsSessionId() {
    final random = math.Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((value) => value.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  void _emitAnalytics(String eventType) {
    widget.onPlaybackEvent?.call(
      eventType,
      _analyticsSessionId,
      _player.state.position,
      _player.state.duration,
    );
  }

  Future<void> _openSource() async {
    final generation = ++_openGeneration;
    _startupTimer?.cancel();
    _startupTimer = null;
    _hasStartedPlayback = false;
    if (mounted) {
      setState(() {
        _opening = true;
        _openError = null;
      });
    }
    try {
      // Open the first source immediately. Stop only when replacing a source;
      // an unconditional stop on first tap adds avoidable startup latency.
      if (_hasRequestedSource) {
        await _player.stop();
        if (!mounted || generation != _openGeneration) return;
      }
      _hasRequestedSource = true;
      await _player
          .open(Media(widget.url, httpHeaders: widget.headers))
          .timeout(const Duration(seconds: 25));
      if (!mounted || generation != _openGeneration) return;
      // Audio-track discovery must never hold up video startup. Apply the
      // preferred Brazilian Portuguese track in the background if available.
      unawaited(_preferPortugueseAudio());
      if (!mounted || generation != _openGeneration) return;
      setState(() => _opening = false);
      // Some players are already in the playing state when open() resolves;
      // start the same auto-hide timer even if no new playing event is emitted.
      if (_player.state.playing) _showControls();
      // Some streams return from Player.open after loading metadata but never
      // emit a playing event. Detect that stalled startup so WatchCubit can
      // move to the next candidate instead of leaving a frozen black frame.
      _startupTimer = Timer(const Duration(seconds: 18), () {
        if (!mounted || generation != _openGeneration || _hasStartedPlayback) {
          return;
        }
        _reportError('A fonte não iniciou a reprodução após carregar.');
      });
    } on Object catch (error) {
      if (!mounted || generation != _openGeneration) return;
      _reportError(error.toString());
    }
  }

  /// Returns a positive score only for Portuguese audio tracks. Brazilian
  /// Portuguese is preferred over generic Portuguese and European Portuguese;
  /// explicit dub labels win over tracks marked as original/commentary.
  int _portugueseAudioPriority(AudioTrack track) {
    final language = (track.language ?? '')
        .toLowerCase()
        .replaceAll('_', '-')
        .trim();
    final title = (track.title ?? '').toLowerCase();
    final metadata = '$language $title';
    final isPortugal = language == 'pt-pt' ||
        title.contains('portugal') ||
        title.contains('european portuguese');
    final isPortuguese = !isPortugal &&
        (language == 'pt' ||
            language == 'por' ||
            language == 'pt-br' ||
            title.contains('português') ||
            title.contains('portugues') ||
            title.contains('portuguese') ||
            title.contains('brasil') ||
            title.contains('brazil'));
    if (!isPortuguese) return 0;

    final isBrazilian = language == 'pt-br' ||
        language == 'por-br' ||
        title.contains('brasil') ||
        title.contains('brazil') ||
        title.contains('brazilian');
    var score = isBrazilian ? 300 : 200;

    if (RegExp(r'\b(dub|dubbed|dublado|dublagem|dubbing)\b')
        .hasMatch(metadata)) {
      score += 50;
    }
    if (RegExp(r'\b(commentary|comentários|comentarios|audio description|audiodescrição|audiodescricao)\b')
        .hasMatch(metadata)) {
      score -= 150;
    }
    if (RegExp(r'\b(original|orig)\b').hasMatch(metadata)) {
      score -= 25;
    }
    return score;
  }

  /// Selects the best Portuguese dub exposed by the media itself. If no
  /// Portuguese audio exists, leaves the source's automatic/default track.
  Future<void> _preferPortugueseAudio() async {
    var tracks = _player.state.tracks.audio;
    if (!tracks.any((track) => _portugueseAudioPriority(track) > 0)) {
      try {
        final updated = await _player.stream.tracks
            .firstWhere((value) => value.audio
                .any((track) => _portugueseAudioPriority(track) > 0))
            .timeout(const Duration(seconds: 10));
        tracks = updated.audio;
      } on TimeoutException {
        return;
      } on Object {
        return;
      }
    }

    final preferred = tracks
        .where((track) => _portugueseAudioPriority(track) > 0)
        .sorted((a, b) => _portugueseAudioPriority(b)
            .compareTo(_portugueseAudioPriority(a)))
        .firstOrNull;
    if (preferred == null) return;
    try {
      await _player.setAudioTrack(preferred);
    } on Object {
      // A stream can disappear while its tracks are being enumerated.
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
    _controlsTimer?.cancel();
    _startupTimer?.cancel();
    unawaited(_errorSubscription?.cancel());
    unawaited(_playingSubscription?.cancel());
    unawaited(_positionSubscription?.cancel());
    unawaited(_completedSubscription?.cancel());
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
    final normalized = value
        .toLowerCase()
        .replaceAll('_', '-')
        .replaceAll(RegExp(r'[().,]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    const names = <String, String>{
      'pt': 'Português',
      'por': 'Português',
      'português': 'Português',
      'portugues': 'Português',
      'portuguese': 'Português',
      'pt-br': 'Português (Brasil)',
      'pt br': 'Português (Brasil)',
      'por-br': 'Português (Brasil)',
      'português brasil': 'Português (Brasil)',
      'portugues brasil': 'Português (Brasil)',
      'brazilian portuguese': 'Português (Brasil)',
      'pt-pt': 'Português (Portugal)',
      'pt pt': 'Português (Portugal)',
      'português portugal': 'Português (Portugal)',
      'portugues portugal': 'Português (Portugal)',
      'en': 'Inglês',
      'eng': 'Inglês',
      'english': 'Inglês',
      'en-us': 'Inglês (EUA)',
      'en us': 'Inglês (EUA)',
      'english us': 'Inglês (EUA)',
      'en-gb': 'Inglês (Reino Unido)',
      'en gb': 'Inglês (Reino Unido)',
      'english uk': 'Inglês (Reino Unido)',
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
    return names[normalized] ??
        names[normalized.split(RegExp(r'[- ]')).first] ??
        value;
  }

  String _trackLabel({
    required String? title,
    required String? language,
    required String fallback,
  }) {
    final cleanTitle = title?.trim() ?? '';
    final languageName = _friendlyLanguage(language);
    final genericTitle = RegExp(
      r'^(track|audio|subtitle|stream)[\s_-]*\d*$',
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

  // Quality selection is exposed through actual video tracks below.
  // The current HLS ingest emits one rendition, so do not show bitrate
  // choices that the manifest cannot honor.
  Widget _qualityControls() => const SizedBox.shrink();

  Widget _trackControls(Tracks tracks) {
    final videos = tracks.video.where((track) => track.id != 'auto' && track.id != 'no').toList();
    final audios = tracks.audio
        .where((track) => track.id != 'auto' && track.id != 'no')
        .toList()
      ..sort((a, b) => _audioLabel(a).compareTo(_audioLabel(b)));
    final subtitles = tracks.subtitle
        .where((track) => track.id != 'auto' && track.id != 'no')
        .toList()
      ..sort((a, b) => _subtitleLabel(a).compareTo(_subtitleLabel(b)));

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
            try {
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
            } on Object {
              if (!mounted) return;
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                const SnackBar(content: Text('Esta faixa de áudio não está disponível nesta transmissão.')),
              );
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
    // Keep native controls proportional to the device's available screen size.
    final shortestSide = MediaQuery.sizeOf(context).shortestSide;
    final compact = shortestSide < 600;
    final centerSize = compact ? 46.0 : shortestSide >= 900 ? 60.0 : 52.0;
    final centerIconSize = compact ? 29.0 : shortestSide >= 900 ? 38.0 : 33.0;
    final controlButtonSize = compact ? 32.0 : shortestSide >= 900 ? 38.0 : 34.0;
    if (_openError != null) {
      return _PlaybackError(message: _openError!, onRetry: _openSource);
    }

    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          LayoutBuilder(builder: (context, constraints) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggleControls,
            onHorizontalDragStart: _dragStart,
            onHorizontalDragUpdate: (details) => _dragUpdate(details, constraints.maxWidth),
            onHorizontalDragEnd: _dragEnd,
            child: Video(
            controller: _videoController,
            fit: widget.fillScreen ? BoxFit.cover : BoxFit.contain,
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
          ))),
          if (_controlsVisible && !_touchLocked)
            Center(
              child: StreamBuilder<bool>(
                stream: _player.stream.playing,
                initialData: _player.state.playing,
                builder: (context, snapshot) {
                  final isPlaying = snapshot.data ?? false;
                  return Material(
                    color: Colors.transparent,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _player.playOrPause,
                      child: Ink(
                        width: centerSize,
                        height: centerSize,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFFFF354B), Color(0xFFC80F27)],
                          ),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white.withValues(alpha: .82), width: 1.4),
                          boxShadow: const [
                            BoxShadow(color: Color(0x66E50920), blurRadius: 28, spreadRadius: 5),
                            BoxShadow(color: Colors.black54, blurRadius: 18, offset: Offset(0, 8)),
                          ],
                        ),
                        child: Icon(
                          isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: centerIconSize,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          if (_dragDelta != Duration.zero)
            Center(child: DecoratedBox(
              decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(12)),
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                child: Text('${_dragDelta.isNegative ? '' : '+'}${_dragDelta.inSeconds}s',
                  style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w600))),
            )),
          if (_touchLocked)
            Positioned(top: 12, right: 12, child: SafeArea(child: IconButton(
              tooltip: 'Desbloquear tela', onPressed: () { setState(() { _touchLocked = false; _controlsVisible = true; }); _showControls(); },
              icon: const Icon(Icons.lock_rounded, color: Colors.white),
            ))),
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
                child: CircularProgressIndicator(color: Color(0xFFE50920), strokeWidth: 2.6),
              );
            },
          ),
          if (_controlsVisible && !_touchLocked) Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  tooltip: 'Tela cheia',
                  onPressed: _openFullscreen,
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xDD17191D),
                    foregroundColor: Colors.white,
                    minimumSize: Size(controlButtonSize, controlButtonSize),
                    side: BorderSide(color: Colors.white.withValues(alpha: .36)),
                  ),
                  icon: const Icon(Icons.fullscreen_rounded, color: Colors.white, size: 20),
                ),
              ),
            ),
          ),
          if (_controlsVisible && !_touchLocked) Positioned(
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
                    colors: [Colors.black.withValues(alpha: .10), Colors.black.withValues(alpha: .94)],
                  ),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.white.withValues(alpha: .12)),
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 6 : 10,
                    vertical: compact ? 4 : 6,
                  ),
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
                                  SliderTheme(
                                    data: SliderTheme.of(context).copyWith(
                                      trackHeight: 2,
                                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                                      overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
                                    ),
                                    child: Slider(
                                    value: value,
                                    max: max,
                                    onChanged: duration == Duration.zero
                                        ? null
                                        : (next) => _player.seek(Duration(milliseconds: next.round())),
                                    activeColor: const Color(0xFFFF354B),
                                    inactiveColor: Colors.white38,
                                    thumbColor: const Color(0xFFFF354B),
                                  )),
                                  Row(
                                    children: [
                                      Text(
                                        '${_time(position)} / ${_time(duration)}',
                                        style: const TextStyle(color: Colors.white, fontSize: 9),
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
                            style: IconButton.styleFrom(backgroundColor: const Color(0xCC202329), minimumSize: Size(controlButtonSize, controlButtonSize), side: BorderSide(color: Colors.white.withValues(alpha: .26))),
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
                              iconSize: compact ? 25 : shortestSide >= 900 ? 30 : 27,
                              color: Colors.white,
                              style: IconButton.styleFrom(backgroundColor: const Color(0xFFE50920), foregroundColor: Colors.white, minimumSize: Size(controlButtonSize + 8, controlButtonSize), side: const BorderSide(color: Color(0xFFFF6474))),
                              onPressed: _player.playOrPause,
                              icon: Icon((snapshot.data ?? false)
                                  ? Icons.pause_circle_filled
                                  : Icons.play_circle_fill),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Bloquear toques',
                            color: Colors.white,
                            style: IconButton.styleFrom(backgroundColor: const Color(0xCC202329), minimumSize: Size(controlButtonSize, controlButtonSize), side: BorderSide(color: Colors.white.withValues(alpha: .26))),
                            onPressed: () { _controlsTimer?.cancel(); setState(() { _touchLocked = true; _controlsVisible = false; }); },
                            icon: const Icon(Icons.lock_outline_rounded, size: 19),
                          ),
                          IconButton(
                            tooltip: 'Avançar 10 segundos',
                            color: Colors.white,
                            style: IconButton.styleFrom(backgroundColor: const Color(0xCC202329), minimumSize: Size(controlButtonSize, controlButtonSize), side: BorderSide(color: Colors.white.withValues(alpha: .26))),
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
  bool _controlsVisible = false;
  Timer? _controlsTimer;

  void _showControls() {
    if (!mounted) return;
    setState(() => _controlsVisible = true);
    _controlsTimer?.cancel();
    _controlsTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && widget.player.state.playing) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _toggleControls() {
    if (_controlsVisible) {
      _controlsTimer?.cancel();
      setState(() => _controlsVisible = false);
    } else {
      _showControls();
    }
  }

  @override
  void initState() {
    super.initState();
    // Full-screen playback is a landscape experience. Hiding system chrome
    // avoids Android status/navigation overlays appearing over the video.
    unawaited(SystemChrome.setPreferredOrientations(
      const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight],
    ));
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky));
    // Start with a clean picture: playback controls appear only after a tap.
  }

  @override
  void dispose() {
    _controlsTimer?.cancel();
    // Return orientation and system bars to the app's normal responsive mode.
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    unawaited(SystemChrome.setPreferredOrientations(DeviceOrientation.values));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shortestSide = MediaQuery.sizeOf(context).shortestSide;
    final compact = shortestSide < 600;
    final centerSize = compact ? 46.0 : shortestSide >= 900 ? 60.0 : 52.0;
    return Scaffold(
        backgroundColor: Colors.black,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _toggleControls,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Video(
                controller: widget.controller,
                fit: BoxFit.contain,
                controls: (state) => const SizedBox.shrink(),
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
              if (_controlsVisible)
                Center(
                  child: StreamBuilder<bool>(
                    stream: widget.player.stream.playing,
                    initialData: widget.player.state.playing,
                    builder: (context, snapshot) {
                      final isPlaying = snapshot.data ?? false;
                      return Material(
                        color: Colors.transparent,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: widget.player.playOrPause,
                          child: Ink(
                            width: centerSize,
                            height: centerSize,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: .5),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: .3),
                              ),
                            ),
                            child: Icon(
                              isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: compact ? 29 : shortestSide >= 900 ? 38 : 33,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              if (_controlsVisible)
                Positioned(
                  top: 8,
                  right: 8,
                  child: SafeArea(
                    child: IconButton(
                      tooltip: 'Sair da tela cheia',
                      color: Colors.white,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.fullscreen_exit_rounded, size: compact ? 24 : 30),
                    ),
                  ),
                ),
              if (_controlsVisible)
                Positioned(
                  left: compact ? 8 : 20,
                  right: compact ? 8 : 20,
                  bottom: compact ? 8 : 18,
                  child: SafeArea(
                    top: false,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0),
                            Colors.black.withValues(alpha: .78),
                          ],
                        ),
                      ),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(compact ? 4 : 8, compact ? 4 : 8, compact ? 4 : 8, compact ? 2 : 6),
                        child: StreamBuilder<Duration>(
                          stream: widget.player.stream.position,
                          initialData: Duration.zero,
                          builder: (context, positionSnapshot) =>
                              StreamBuilder<Duration>(
                            stream: widget.player.stream.duration,
                            initialData: widget.player.state.duration,
                            builder: (context, durationSnapshot) {
                              final position =
                                  positionSnapshot.data ?? Duration.zero;
                              final duration =
                                  durationSnapshot.data ?? Duration.zero;
                              final max = duration.inMilliseconds
                                  .toDouble()
                                  .clamp(1, double.infinity)
                                  .toDouble();
                              final value = position.inMilliseconds
                                  .toDouble()
                                  .clamp(0, max)
                                  .toDouble();
                              String time(Duration d) {
                                final h = d.inHours;
                                final m = d.inMinutes
                                    .remainder(60)
                                    .toString()
                                    .padLeft(2, '0');
                                final s = d.inSeconds
                                    .remainder(60)
                                    .toString()
                                    .padLeft(2, '0');
                                return h > 0 ? '$h:$m:$s' : '$m:$s';
                              }
                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SliderTheme(
                                    data: SliderTheme.of(context).copyWith(
                                      trackHeight: 2,
                                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 4),
                                      overlayShape: const RoundSliderOverlayShape(overlayRadius: 8),
                                    ),
                                    child: Slider(
                                    value: value,
                                    max: max,
                                    onChanged: duration == Duration.zero
                                        ? null
                                        : (next) => widget.player.seek(
                                              Duration(
                                                milliseconds: next.round(),
                                              ),
                                            ),
                                    activeColor: Colors.white,
                                    inactiveColor: Colors.white38,
                                  )),
                                  Row(
                                    children: [
                                      Text(
                                        '${time(position)} / ${time(duration)}',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: compact ? 10 : 12,
                                        ),
                                      ),
                                      const Spacer(),
                                      IconButton(
                                        tooltip: 'Voltar 10 segundos',
                                        color: Colors.white,
                                        onPressed: () => widget.player.seek(
                                          position - const Duration(seconds: 10) <
                                                  Duration.zero
                                              ? Duration.zero
                                              : position -
                                                  const Duration(seconds: 10),
                                        ),
                                        icon: const Icon(
                                          Icons.replay_10_rounded,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Avançar 10 segundos',
                                        color: Colors.white,
                                        onPressed: () {
                                          final next = position +
                                              const Duration(seconds: 10);
                                          widget.player.seek(
                                            duration > Duration.zero &&
                                                    next > duration
                                                ? duration
                                                : next,
                                          );
                                        },
                                        icon: const Icon(
                                          Icons.forward_10_rounded,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
  }
}
