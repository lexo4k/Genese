import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Catalog scroll impulses repaint the gravitational field.
final ValueNotifier<double> catalogGravityMotion = ValueNotifier<double>(0);

class CinematicBackdrop extends StatefulWidget {
  const CinematicBackdrop({this.animate = true, super.key});

  final bool animate;

  @override
  State<CinematicBackdrop> createState() => _CinematicBackdropState();
}

class _CinematicBackdropState extends State<CinematicBackdrop>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  late final ValueNotifier<double> _flow;
  Duration _lastPaint = Duration.zero;

  @override
  void initState() {
    super.initState();
    _flow = ValueNotifier<double>(0);
    _ticker = createTicker((elapsed) {
      // The backdrop is decorative. Cap it at ~30 fps so lower-powered
      // phones and TV sticks have more frame budget for scrolling and video.
      if (elapsed - _lastPaint < const Duration(milliseconds: 33)) return;
      _lastPaint = elapsed;
      const cycle = Duration(seconds: 20);
      _flow.value =
          (elapsed.inMicroseconds % cycle.inMicroseconds) /
          cycle.inMicroseconds;
    });
    _syncTicker();
  }

  void _syncTicker() {
    if (widget.animate && !_ticker.isActive) {
      unawaited(_ticker.start().orCancel.catchError((Object _) {}));
    } else if (!widget.animate && _ticker.isActive) {
      _ticker.stop();
      _flow.value = 0;
    }
  }

  @override
  void didUpdateWidget(covariant CinematicBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animate != widget.animate) _syncTicker();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _flow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 700 ||
        defaultTargetPlatform == TargetPlatform.android;
    return RepaintBoundary(
      child: CustomPaint(
        painter: _CinematicBackdropPainter(_flow, compact: compact),
        child: const SizedBox.expand(),
      ),
    );
  }
}

/// A large event horizon with continuously falling light and matter.
/// The animation is isolated in this repaint boundary so catalog widgets
/// remain independent and interactive.
class _CinematicBackdropPainter extends CustomPainter {
  _CinematicBackdropPainter(
    ValueListenable<double> flow, {
    required this.compact,
  }) : _flow = flow,
       super(repaint: flow);

  final ValueListenable<double> _flow;
  final bool compact;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final motion = catalogGravityMotion.value.clamp(-1.0, 1.0);
    final scale = math.min(size.width, size.height);
    // Match the supplied composition: the dark core sits left of centre,
    // with a broad diagonal accretion disc spanning almost the full frame.
    final center = Offset(size.width * 0.405, size.height * 0.465);
    final r = scale * 0.125;
    final oval = Rect.fromCenter(
      center: center,
      width: size.width * 1.12,
      height: r * 3.05,
    );

    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0, -0.15),
          radius: 1.15,
          colors: [Color(0xFF17243A), Color(0xFF080B16), Color(0xFF010205)],
          stops: [0, 0.58, 1],
        ).createShader(bounds),
    );

    _drawNebulae(canvas, size, _flow.value, compact: compact);
    _drawMeteors(canvas, size, _flow.value, compact: compact);

    // Sparse fixed stars keep the scene inexpensive to render.
    for (var i = 0; i < (compact ? 48 : 92); i++) {
      final x = ((i * 83 + 31) % 997) / 997 * size.width;
      final y = ((i * 149 + 17) % 991) / 991 * size.height;
      canvas.drawCircle(
        Offset(x, y),
        i % 11 == 0 ? 1.45 : (i % 3 == 0 ? 0.85 : 0.55),
        Paint()
          ..color = const Color(0xFFD5E8FF).withValues(
            alpha: (0.10 + (i % 4) * 0.035) *
                (0.72 + 0.28 * math.sin(_flow.value * math.pi * 2 + i).abs()),
          ),
      );
    }

    _drawIncomingLight(canvas, size, center, r, _flow.value, compact: compact);

    // A narrow, bright relativistic beam crosses the disc on its polar axis.
    _drawRelativisticJets(canvas, size, center, r, _flow.value, compact: compact);

    // The accretion plane is visibly tilted, not a flat horizontal oval.
    // Rotate the entire plasma structure around the event horizon.
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..rotate(0.39)
      ..translate(-center.dx, -center.dy);
    _drawAccretion(canvas, oval, r, motion, _flow.value, rear: false, compact: compact);
    canvas.restore();

    // Gravitationally lensed photon ring.
    final lens = Rect.fromCenter(
      center: center.translate(0, -r * 0.015),
      width: r * 2.18,
      height: r * 2.18,
    );
    canvas
      ..drawOval(
        lens,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.4, r * 0.035)
          ..shader = SweepGradient(
            transform: GradientRotation(_flow.value * math.pi * 2),
            colors: const [
              Color(0x00FFFFFF),
              Color(0x99A9D8FF),
              Color(0xFFE9F4FF),
              Color(0x88F4A86D),
              Color(0x00FFFFFF),
            ],
            stops: const [0, 0.22, 0.42, 0.68, 1],
          ).createShader(lens),
      )

    // Event horizon: the incoming particles disappear beneath this shadow.
    // Keep this in the same cascade so the backdrop stays at its 30 fps cap.
    ..drawCircle(
        center,
        r * 0.88,
        Paint()
          ..shader = const RadialGradient(
            colors: [
              Color(0xFF000000),
              Color(0xFF000000),
              Color(0xFF010207),
            ],
            stops: [0, 0.88, 1],
          ).createShader(Rect.fromCircle(center: center, radius: r * 0.88)),
      )
      ..drawCircle(
        center,
        r * 0.91,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.10
          ..color = const Color(0xFF020308).withValues(alpha: 0.95),
      );

    _drawAccretionDebris(canvas, size, center, r, _flow.value, compact: compact);

    // Vignette protects poster and title legibility around screen edges.
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const RadialGradient(
          colors: [Colors.transparent, Color(0x66000000)],
          stops: [0.42, 1],
        ).createShader(bounds),
    );
  }

  void _drawNebulae(Canvas canvas, Size size, double time, {required bool compact}) {
    final clouds = <({double x, double y, double w, double h, double phase, Color color})>[
      (x: 0.12, y: 0.20, w: 0.76, h: 0.48, phase: 0.00, color: const Color(0xFF2879C8)),
      (x: 0.86, y: 0.28, w: 0.82, h: 0.52, phase: 0.31, color: const Color(0xFF9B45A9)),
      (x: 0.20, y: 0.78, w: 0.88, h: 0.46, phase: 0.58, color: const Color(0xFF168AA2)),
      (x: 0.82, y: 0.82, w: 0.72, h: 0.42, phase: 0.79, color: const Color(0xFFB36A36)),
      (x: 0.50, y: 0.08, w: 0.66, h: 0.32, phase: 0.47, color: const Color(0xFF405BC2)),
    ];
    for (final cloud in clouds.take(compact ? 3 : clouds.length)) {
      final phase = (time + cloud.phase) * math.pi * 2;
      final rect = Rect.fromCenter(
        center: Offset(
          (cloud.x + math.sin(phase) * 0.035) * size.width,
          (cloud.y + math.cos(phase * 0.73) * 0.025) * size.height,
        ),
        width: size.width * cloud.w,
        height: size.height * cloud.h,
      );
      canvas.drawOval(
        rect,
        Paint()
          ..shader = RadialGradient(
            colors: [
              cloud.color.withValues(alpha: 0.24),
              cloud.color.withValues(alpha: 0.12),
              cloud.color.withValues(alpha: 0.035),
              Colors.transparent,
            ],
            stops: const [0.0, 0.34, 0.70, 1.0],
          ).createShader(rect),
      );
    }
  }

  void _drawMeteors(Canvas canvas, Size size, double time, {required bool compact}) {
    for (var i = 0; i < (compact ? 2 : 5); i++) {
      final phase = (time * 1.7 + i * 0.213) % 1.0;
      final start = Offset(
        (0.08 + i * 0.197 + phase * 0.34) * size.width,
        ((i * 0.173 + phase * 0.30) % 0.78) * size.height,
      );
      final end = start + Offset(-size.width * 0.045, size.height * 0.025);
      final alpha = (math.sin(phase * math.pi) * 0.58).clamp(0.0, 0.58);
      if (alpha < 0.025) continue;
      canvas
        ..drawLine(
          start,
          end,
          Paint()
            ..strokeWidth = 1.15
            ..strokeCap = StrokeCap.round
            ..shader = LinearGradient(
              colors: [
                const Color(0x00D9EEFF),
                const Color(0xFFD9EEFF).withValues(alpha: alpha),
              ],
            ).createShader(Rect.fromPoints(start, end)),
        )
        ..drawCircle(
          start,
          1.25,
          Paint()..color = const Color(0xFFEAF6FF).withValues(alpha: alpha),
        );
    }
  }

  void _drawIncomingLight(
    Canvas canvas,
    Size size,
    Offset center,
    double radius,
    double time, {
    required bool compact,
  }) {
    // Streams originate from all four sides and corners, not one emitter.
    final sources = <Offset>[
      Offset(size.width * 0.04, size.height * 0.08),
      Offset(size.width * 0.28, 0),
      Offset(size.width * 0.72, 0),
      Offset(size.width * 0.96, size.height * 0.12),
      Offset(size.width, size.height * 0.36),
      Offset(size.width, size.height * 0.78),
      Offset(size.width * 0.78, size.height),
      Offset(size.width * 0.48, size.height),
      Offset(size.width * 0.16, size.height),
      Offset(0, size.height * 0.78),
      Offset(0, size.height * 0.42),
      Offset(size.width * 0.08, size.height * 0.58),
    ];

    for (var i = 0; i < (compact ? 7 : sources.length); i++) {
      final start = sources[i];
      final dx = start.dx - center.dx;
      final dy = start.dy - center.dy;
      final angle = math.atan2(dy, dx);
      final end = center +
          Offset(math.cos(angle) * radius * 0.94,
              math.sin(angle) * radius * 0.70);
      final midpoint = Offset.lerp(start, end, 0.52)!;
      final bend = Offset(-math.sin(angle), math.cos(angle)) *
          (radius * (i.isEven ? 0.72 : -0.72)) *
          (0.82 + 0.18 * math.sin(time * math.pi * 2 + i));
      final control = midpoint + bend;
      final path = Path()
        ..moveTo(start.dx, start.dy)
        ..quadraticBezierTo(
            control.dx, control.dy, end.dx, end.dy);

      // Faint continuous gravitational trails.
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = i % 3 == 0 ? 1.8 : 1.0
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFF91C9FF)
              .withValues(alpha: i % 3 == 0 ? 0.13 : 0.075),
      );

      // Two particles per stream, phase-shifted for a constant inward flow.
      for (var particle = 0; particle < (compact ? 2 : 3); particle++) {
        final progress =
            (time + i * 0.071 + particle / 3) % 1.0;
        final inverse = 1.0 - progress;
        final point = start * (inverse * inverse) +
            control * (2 * inverse * progress) +
            end * (progress * progress);
        final fadeIn = (progress / 0.10).clamp(0.0, 1.0);
        final fadeOut = ((1.0 - progress) / 0.16).clamp(0.0, 1.0);
        final alpha = fadeIn * fadeOut;
        if (alpha <= 0.01) continue;

        final particleRadius = (1.3 + (i % 3) * 0.55) *
            (0.75 + progress * 0.65);
        final haloRect = Rect.fromCircle(
          center: point,
          radius: particleRadius * 3.8,
        );
        canvas
          ..drawCircle(
            point,
            particleRadius * 3.8,
            Paint()
              ..shader = RadialGradient(
                colors: [
                  const Color(0xFFB9E3FF).withValues(alpha: 0.34 * alpha),
                  const Color(0xFF72B8FF).withValues(alpha: 0.08 * alpha),
                  Colors.transparent,
                ],
              ).createShader(haloRect),
          )
          ..drawCircle(
            point,
            particleRadius,
            Paint()
              ..color = (i % 4 == 0
                      ? const Color(0xFFFFD5A3)
                      : const Color(0xFFB9E3FF))
                  .withValues(alpha: 0.92 * alpha),
          );
      }
    }
  }


  void _drawRelativisticJets(
    Canvas canvas, Size size, Offset center, double radius, double time, {
    required bool compact,
  }) {
    // The reference image has a diagonal blue polar jet crossing the disc.
    const angle = 1.12;
    final axis = Offset(math.cos(angle), math.sin(angle));
    final pulse = 0.82 + 0.18 * math.sin(time * math.pi * 4);
    for (final sign in [-1.0, 1.0]) {
      final length = math.max(size.width, size.height) * 0.72;
      final start = center + axis * (radius * 0.72 * sign);
      final end = center + axis * (length * sign);
      final bend = Offset(-axis.dy, axis.dx) * (radius * 0.12 * sign);
      final control1 = Offset.lerp(start, end, 0.34)! + bend;
      final control2 = Offset.lerp(start, end, 0.72)! - bend * 0.55;
      final path = Path()
        ..moveTo(start.dx, start.dy)
        ..cubicTo(control1.dx, control1.dy, control2.dx, control2.dy, end.dx, end.dy);
      final rect = Rect.fromPoints(start, end).inflate(radius * 0.42);
      canvas
        ..drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = radius * 0.34 * pulse
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, compact ? 8 : 18)
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x001B5BFF),
                Color(0x553C83FF),
                Color(0xAA8DC8FF),
                Color(0x223D8EFF),
                Color(0x001B5BFF),
              ],
            ).createShader(rect),
        )
        ..drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = radius * 0.095 * pulse
            ..color = const Color(0xFF83BFFF).withValues(alpha: 0.48),
        )
        ..drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = radius * 0.025
            ..color = const Color(0xFFE0F1FF).withValues(alpha: 0.62),
        );
    }
  }

  void _drawAccretionDebris(
    Canvas canvas, Size size, Offset center, double radius, double time, {
    required bool compact,
  }) {
    // A stream of hot fragments and dust spirals inward from the outer disc.
    for (var i = 0; i < (compact ? 16 : 34); i++) {
      final phase = (time * 0.34 + i * 0.071) % 1.0;
      final side = i.isEven ? 1.0 : -1.0;
      final start = Offset(
        center.dx + size.width * (side * (0.20 + (i % 5) * 0.075)),
        center.dy + math.sin(i * 2.17 + time * 1.5) * radius * 1.5,
      );
      final progress = phase;
      final inward = Offset.lerp(start, center, 0.20 + progress * 0.72)!;
      final tangent = Offset(-inward.dy + center.dy, inward.dx - center.dx);
      final point = inward + tangent * (0.0008 * side * (1 + progress));
      final fade = (math.sin(progress * math.pi) * 0.85).clamp(0.0, 0.85);
      final fragmentRadius = (0.8 + (i % 4) * 0.65) * (1.0 + progress * 0.5);
      final color = i % 4 == 0
          ? const Color(0xFFFFE4B6)
          : (i % 3 == 0 ? const Color(0xFFFF9B54) : const Color(0xFFB9D9FF));
      canvas
        ..drawCircle(
          point,
          fragmentRadius * 2.8,
          Paint()
            ..color = color.withValues(alpha: fade * 0.20)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, compact ? 2 : 3),
        )
        ..drawCircle(
          point,
          fragmentRadius,
          Paint()..color = color.withValues(alpha: fade),
        );
    }
  }

  void _drawAccretion(
    Canvas canvas,
    Rect oval,
    double r,
    double motion,
    double time, {
    required bool rear,
    required bool compact,
  }) {
    final shift = motion * r * 0.025;
    final rect = oval.shift(Offset(shift, 0));
    final broad = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * (rear ? 0.48 : 0.54)
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFFFA45F)
          .withValues(alpha: rear ? 0.30 : 0.38)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, compact ? 5 : 9);
    canvas.drawOval(rect, broad);

    final hot = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.13
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        colors: const [
          Color(0x002B72B7),
          Color(0xAA5CA9E8),
          Color(0xFFF5D6A2),
          Color(0xFFE96B43),
          Color(0xAA8BBCEB),
          Color(0x002B72B7),
        ],
        transform: GradientRotation(time * math.pi * 2 + motion * 0.12),
      ).createShader(rect);
    canvas.drawOval(rect, hot);

    // Layered turbulent plasma bands create a thick, irregular luminous disc.
    for (var band = 0; band < (compact ? 4 : 7); band++) {
      final bandRect = rect.deflate(r * (0.018 + band * 0.027));
      final phase = time * math.pi * 2 * (band.isEven ? 1.0 : -0.72) + band * math.pi * 0.72;
      final bandPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = r * (0.026 - band * 0.002)
        ..shader = SweepGradient(
          transform: GradientRotation(phase),
          colors: const [Color(0x00A9D8FF), Color(0x887FC7FF), Color(0xDDF7E3C1), Color(0x99FF784D), Color(0x007FC7FF)],
          stops: const [0.0, 0.24, 0.43, 0.66, 1.0],
        ).createShader(bandRect);
      canvas.drawArc(bandRect, phase * 0.23 + band * 1.1, math.pi * (0.66 + band * 0.045), false, bandPaint);
    }

    // Thin, offset plasma filaments rotate at different rates to create
    // visible turbulent flow rather than a static glowing ring.
    for (var filament = 0; filament < (compact ? 6 : 11); filament++) {
      final inset = r * (0.10 + (filament % 4) * 0.055);
      final filamentRect = rect.deflate(inset);
      final phase = time * math.pi * 2 * (filament.isEven ? 1.0 : -0.63) + filament * 0.91;
      final start = phase + filament * 0.42;
      final sweep = math.pi * (0.16 + (filament % 5) * 0.055);
      final alpha = 0.18 + (filament % 3) * 0.09;
      canvas.drawArc(
        filamentRect,
        start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = r * (0.010 + (filament % 3) * 0.004)
          ..color = (filament % 3 == 0
                  ? const Color(0xFFFFE4C0)
                  : const Color(0xFF9BCFFF))
              .withValues(alpha: alpha),
      );
    }

    final inner = rect.deflate(r * 0.105);
    canvas.drawOval(
      inner,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.018
        ..color = const Color(0xFFFFD8B1)
            .withValues(alpha: rear ? 0.30 : 0.48),
    );
  }

  @override
  bool shouldRepaint(_CinematicBackdropPainter oldDelegate) => false;
}
