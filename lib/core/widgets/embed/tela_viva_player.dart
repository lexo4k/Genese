import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

/// TelaViva playback surface for direct files and streaming manifests.
/// The platform engine handles decoding, buffering and adaptive HLS/DASH
/// playback where the operating system/browser supports the stream.
class TelaVivaPlayer extends StatefulWidget {
  const TelaVivaPlayer({required this.url, super.key});

  final String url;

  @override
  State<TelaVivaPlayer> createState() => _TelaVivaPlayerState();
}

class _TelaVivaPlayerState extends State<TelaVivaPlayer> {
  late VideoPlayerController _controller;
  bool _ready = false;
  bool _failed = false;
  bool _showControls = true;
  double _speed = 1;

  VideoFormat? get _formatHint {
    final path = Uri.tryParse(widget.url)?.path.toLowerCase() ?? '';
    if (path.endsWith('.m3u8')) return VideoFormat.hls;
    if (path.endsWith('.mpd')) return VideoFormat.dash;
    return null;
  }

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    _controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.url),
      formatHint: _formatHint,
    );
    try {
      await _controller.initialize();
      await _controller.setLooping(false);
      if (!mounted) return;
      setState(() => _ready = true);
      await _controller.play();
    } on Exception {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void didUpdateWidget(covariant TelaVivaPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      unawaited(_controller.dispose());
      _ready = false;
      _failed = false;
      _speed = 1;
      _initialize();
    }
  }

  @override
  void dispose() {
    unawaited(_controller.dispose());
    super.dispose();
  }

  String _time(Duration value) {
    final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    final hours = value.inHours;
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }

  Future<void> _openFullscreen() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _TelaVivaFullscreen(controller: _controller),
      ),
    );
    if (mounted) setState(() => _showControls = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return const ColoredBox(
        color: Colors.black,
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline_rounded,
                    color: Colors.white70, size: 34),
                SizedBox(height: 12),
                Text(
                  'O mecanismo de reprodução não conseguiu abrir esta fonte.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w600),
                ),
                SizedBox(height: 8),
                Text(
                  'A causa pode ser endereço expirado, acesso bloqueado, '
                  'codec não suportado ou proteção DRM. Isso não significa '
                  'necessariamente que o formato do vídeo seja incompatível.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (!_ready) {
      return const ColoredBox(
        color: Colors.black,
        child: Center(child: CircularProgressIndicator(color: Colors.white)),
      );
    }

    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: AspectRatio(
          aspectRatio: _controller.value.aspectRatio > 0
              ? _controller.value.aspectRatio
              : 16 / 9,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _showControls = !_showControls),
            child: Stack(
              alignment: Alignment.center,
              children: [
                VideoPlayer(_controller),
                if (_showControls) ...[
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0x66000000),
                          Colors.transparent,
                          Color(0x99000000),
                        ],
                        stops: [0, .48, 1],
                      ),
                    ),
                    child: SizedBox.expand(),
                  ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: IconButton(
                      tooltip: 'Tela cheia',
                      color: Colors.white,
                      onPressed: _openFullscreen,
                      icon: const Icon(Icons.fullscreen_rounded),
                    ),
                  ),
                  IconButton(
                    tooltip:
                        _controller.value.isPlaying ? 'Pausar' : 'Reproduzir',
                    iconSize: 58,
                    color: Colors.white,
                    onPressed: () => setState(() {
                      _controller.value.isPlaying
                          ? _controller.pause()
                          : _controller.play();
                    }),
                    icon: Icon(
                      _controller.value.isPlaying
                          ? Icons.pause_circle_filled
                          : Icons.play_circle_fill,
                    ),
                  ),
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 8,
                    child: ValueListenableBuilder<VideoPlayerValue>(
                      valueListenable: _controller,
                      builder: (context, value, _) {
                        final duration = value.duration;
                        final position = value.position;
                        final max = duration.inMilliseconds
                            .toDouble()
                            .clamp(1, double.infinity)
                            .toDouble();
                        final current = position.inMilliseconds
                            .toDouble()
                            .clamp(0, max)
                            .toDouble();
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Slider(
                              value: current,
                              max: max,
                              onChanged: (next) => _controller.seekTo(
                                Duration(milliseconds: next.round()),
                              ),
                              activeColor: Colors.white,
                              inactiveColor: Colors.white38,
                            ),
                            Row(
                              children: [
                                Text(
                                  '${_time(position)} / ${_time(duration)}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                  ),
                                ),
                                const Spacer(),
                                PopupMenuButton<double>(
                                  initialValue: _speed,
                                  tooltip: 'Velocidade',
                                  color: const Color(0xFF202020),
                                  onSelected: (speed) {
                                    setState(() => _speed = speed);
                                    _controller.setPlaybackSpeed(speed);
                                  },
                                  itemBuilder: (_) => <double>[
                                    0.5, 0.75, 1.0, 1.25, 1.5, 2.0,
                                  ]
                                      .map((speed) => PopupMenuItem<double>(
                                            value: speed,
                                            child: Text(
                                              '${speed}x',
                                              style: const TextStyle(
                                                color: Colors.white,
                                              ),
                                            ),
                                          ))
                                      .toList(),
                                  child: Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: Text(
                                      '${_speed}x',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Fullscreen surface shares the active controller, so playback is not restarted.
class _TelaVivaFullscreen extends StatefulWidget {
  const _TelaVivaFullscreen({required this.controller});

  final VideoPlayerController controller;

  @override
  State<_TelaVivaFullscreen> createState() => _TelaVivaFullscreenState();
}

class _TelaVivaFullscreenState extends State<_TelaVivaFullscreen> {
  bool _controlsVisible = true;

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

  String _time(Duration value) {
    final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    return value.inHours > 0
        ? '${value.inHours}:$minutes:$seconds'
        : '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _controlsVisible = !_controlsVisible),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Center(
                child: AspectRatio(
                  aspectRatio: widget.controller.value.aspectRatio > 0
                      ? widget.controller.value.aspectRatio
                      : 16 / 9,
                  child: VideoPlayer(widget.controller),
                ),
              ),
              if (_controlsVisible) ...[
                IconButton(
                  iconSize: 64,
                  color: Colors.white,
                  onPressed: () => setState(() {
                    widget.controller.value.isPlaying
                        ? widget.controller.pause()
                        : widget.controller.play();
                  }),
                  icon: Icon(
                    widget.controller.value.isPlaying
                        ? Icons.pause_circle_filled
                        : Icons.play_circle_fill,
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 12,
                  child: IconButton(
                    tooltip: 'Sair da tela cheia',
                    color: Colors.white,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.fullscreen_exit_rounded, size: 30),
                  ),
                ),
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: 12,
                  child: ValueListenableBuilder<VideoPlayerValue>(
                    valueListenable: widget.controller,
                    builder: (context, value, _) {
                      final max = value.duration.inMilliseconds
                          .toDouble()
                          .clamp(1, double.infinity)
                          .toDouble();
                      final current = value.position.inMilliseconds
                          .toDouble()
                          .clamp(0, max)
                          .toDouble();
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Slider(
                            value: current,
                            max: max,
                            onChanged: value.duration == Duration.zero
                                ? null
                                : (next) => widget.controller.seekTo(
                                      Duration(milliseconds: next.round()),
                                    ),
                            activeColor: Colors.white,
                            inactiveColor: Colors.white38,
                          ),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '${_time(value.position)} / ${_time(value.duration)}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      );
}
