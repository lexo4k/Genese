import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Persistent black-hole scene and animated foreground lens. Scroll gestures
/// feed the gravity field so the catalogue visibly reacts to movement.
final ValueNotifier<double> catalogGravityMotion = ValueNotifier<double>(0);

class CinematicBackdrop extends StatefulWidget {
  const CinematicBackdrop({super.key});

  @override
  State<CinematicBackdrop> createState() => _CinematicBackdropState();
}

class _CinematicBackdropState extends State<CinematicBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion;

  @override
  void initState() {
    super.initState();
    _motion = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 28),
    )..repeat();
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: AnimatedBuilder(
          animation: Listenable.merge([_motion, catalogGravityMotion]),
          builder: (context, _) => CustomPaint(
            painter: _CinematicBackdropPainter(
              _motion.value,
              catalogGravityMotion.value,
            ),
            child: const SizedBox.expand(),
          ),
        ),
      );
}

class _CinematicBackdropPainter extends CustomPainter {
  const _CinematicBackdropPainter(this.progress, this.gravityMotion);

  final double progress;
  final double gravityMotion;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0D0E13), Color(0xFF080809), Color(0xFF090A0E)],
        ).createShader(bounds),
    );

    final drift = math.sin(progress * math.pi * 2);
    final redCenter = Offset(
      size.width * (0.12 + progress * 0.24),
      size.height * (0.22 + drift * 0.035),
    );
    canvas.drawCircle(
      redCenter,
      size.width * 0.58,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFE50920).withValues(alpha: 0.055),
            const Color(0xFFE50920).withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(
          center: redCenter,
          radius: size.width * 0.58,
        )),
    );

    // Persistent black-hole focal point, kept subtle beneath catalog artwork.
    final holeCenter = Offset(size.width * 0.5, size.height * 0.50);
    final holeRadius = math.min(size.width, size.height) * 0.285;
    canvas.drawCircle(
      holeCenter,
      holeRadius * 1.65,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF55BFFF).withValues(alpha: 0.17),
            const Color(0xFFE50920).withValues(alpha: 0.105),
            const Color(0xFFE50920).withValues(alpha: 0.045),
            Colors.transparent,
          ],
          stops: const [0, 0.45, 1],
        ).createShader(Rect.fromCircle(
          center: holeCenter,
          radius: holeRadius * 1.65,
        )),
    );
    canvas.drawCircle(
      holeCenter,
      holeRadius * 0.56,
      Paint()
        ..color = const Color(0xFF010102)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
    );
    canvas.drawCircle(
      holeCenter,
      holeRadius * 0.44,
      Paint()..color = const Color(0xFF000000),
    );
    // Multi-layer accretion disk: hot inner ring, cool outer lens and
    // moving particles make the event horizon read as a physical black hole.
    final diskRect = Rect.fromCenter(
      center: holeCenter,
      width: holeRadius * (3.55 + gravityMotion.abs() * 0.30),
      height: holeRadius * 1.02,
    );
    canvas.drawOval(
      diskRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 13
        ..shader = SweepGradient(
          transform: GradientRotation(-progress * math.pi * 2),
          colors: [
            const Color(0xFF247DFF).withValues(alpha: 0.04),
            const Color(0xFFB9E9FF).withValues(alpha: 0.58),
            const Color(0xFFFF344F).withValues(alpha: 0.72),
            const Color(0xFFFFB36B).withValues(alpha: 0.42),
            const Color(0xFF247DFF).withValues(alpha: 0.04),
          ],
        ).createShader(diskRect)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: holeCenter,
        width: holeRadius * 2.48,
        height: holeRadius * 0.62,
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = const Color(0xFFFFE3C2).withValues(alpha: 0.38)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5),
    );
    // Polar jets stream above and below the accretion disk.
    final jetAlpha = 0.10 + gravityMotion.abs() * 0.13;
    final jetPaint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.2
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFF65C8FF).withValues(alpha: 0),
          const Color(0xFFB9E9FF).withValues(alpha: jetAlpha),
          const Color(0xFFE50920).withValues(alpha: jetAlpha * 0.7),
          const Color(0xFF65C8FF).withValues(alpha: 0),
        ],
      ).createShader(Rect.fromCenter(
        center: holeCenter,
        width: holeRadius * 0.72,
        height: holeRadius * 5.2,
      ))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    canvas.drawLine(
      Offset(holeCenter.dx, holeCenter.dy - holeRadius * 0.62),
      Offset(holeCenter.dx, holeCenter.dy - holeRadius * 2.55),
      jetPaint,
    );
    canvas.drawLine(
      Offset(holeCenter.dx, holeCenter.dy + holeRadius * 0.62),
      Offset(holeCenter.dx, holeCenter.dy + holeRadius * 2.55),
      jetPaint,
    );
    // Small hot fragments orbit and spiral toward the event horizon.
    for (var i = 0; i < 34; i++) {
      final angle = i * (math.pi * 2 / 34) + progress * math.pi * 2.2;
      final orbitScale = 1.02 + (i % 5) * 0.105;
      final particle = Offset(
        holeCenter.dx + math.cos(angle) * holeRadius * 1.58 * orbitScale,
        holeCenter.dy + math.sin(angle) * holeRadius * 0.43 * orbitScale,
      );
      final particleColor = i.isEven
          ? const Color(0xFFFFA56C)
          : const Color(0xFF8EDBFF);
      canvas.drawCircle(
        particle,
        1.0 + (i % 3) * 0.45,
        Paint()
          ..color = particleColor.withValues(alpha: 0.25 + gravityMotion.abs() * 0.18)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
      );
    }

    final orbit = Rect.fromCenter(
      center: holeCenter,
      width: holeRadius * (3.25 + gravityMotion.abs() * 0.22),
      height: holeRadius * 0.92,
    );
    canvas.save();
    canvas.translate(holeCenter.dx, holeCenter.dy);
    canvas.rotate(-0.22 + drift * 0.035);
    canvas.translate(-holeCenter.dx, -holeCenter.dy);
    canvas.drawOval(
      orbit,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7.0
        ..shader = SweepGradient(
          transform: GradientRotation(progress * math.pi * 2 + gravityMotion * 0.8),
          colors: [
            const Color(0xFF3CAEFF).withValues(alpha: 0.34),
            const Color(0xFFEAF8FF).withValues(alpha: 0.52),
            const Color(0xFFE50920).withValues(alpha: 0.38),
            const Color(0xFF3CAEFF).withValues(alpha: 0.34),
          ],
        ).createShader(orbit)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    // Luminous streams bend inward and disappear at the event horizon.
    final streamPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.35
      ..color = const Color(0xFFB9E9FF).withValues(alpha: 0.16 + gravityMotion.abs() * 0.12)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4);
    for (var i = 0; i < 16; i++) {
      final angle = i * math.pi / 8 + progress * math.pi * 0.7 + gravityMotion * 0.42;
      final start = Offset(
        holeCenter.dx + math.cos(angle) * holeRadius * 2.0,
        holeCenter.dy + math.sin(angle) * holeRadius * 1.35,
      );
      final control = Offset(
        holeCenter.dx + math.cos(angle + 0.24) * holeRadius * 0.95,
        holeCenter.dy + math.sin(angle + 0.24) * holeRadius * 0.72,
      );
      final end = Offset(
        holeCenter.dx + math.cos(angle + 0.10) * holeRadius * 0.53,
        holeCenter.dy + math.sin(angle + 0.10) * holeRadius * 0.43,
      );
      final stream = Path()..moveTo(start.dx, start.dy)..quadraticBezierTo(control.dx, control.dy, end.dx, end.dy);
      canvas.drawPath(stream, streamPaint);
    }
    canvas.restore();

    final gridPaint = Paint()
      ..color = const Color(0xFFB8C2D8).withValues(alpha: 0.018)
      ..strokeWidth = 1;
    const spacing = 56.0;
    for (var x = 0.0; x < size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }

    // Thin red/blue energy beams move behind the catalogue, never over content.
    final beamPhase = progress * math.pi * 2;
    final beamPaint = Paint()
      ..strokeWidth = 1.1
      ..style = PaintingStyle.stroke;
    final blueBeamX = size.width * (0.12 + ((progress * 1.35) % 1.0) * 0.76);
    final redBeamX = size.width * (0.88 - ((progress * 1.1) % 1.0) * 0.72);
    beamPaint.color = const Color(0xFF55BFFF).withValues(alpha: 0.10);
    canvas.drawLine(
      Offset(blueBeamX - size.width * 0.18, 0),
      Offset(blueBeamX + size.width * 0.12, size.height),
      beamPaint,
    );
    beamPaint.color = const Color(0xFFE50920).withValues(alpha: 0.085);
    canvas.drawLine(
      Offset(redBeamX + size.width * 0.16, 0),
      Offset(redBeamX - size.width * 0.14, size.height),
      beamPaint,
    );

    // Brief, restrained lightning filaments pulse at the edges of the scene.
    final flash = math.pow(
      math.max(0.0, math.sin(beamPhase * 2.0 + 0.8)),
      12,
    ).toDouble();
    if (flash > 0.025) {
      final boltPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF9EDBFF).withValues(alpha: flash * 0.48)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2);
      final bolt = Path()
        ..moveTo(size.width * 0.08, size.height * 0.12)
        ..lineTo(size.width * 0.13, size.height * 0.22)
        ..lineTo(size.width * 0.095, size.height * 0.29)
        ..lineTo(size.width * 0.17, size.height * 0.40)
        ..lineTo(size.width * 0.14, size.height * 0.49);
      canvas.drawPath(bolt, boltPaint);
      final redBoltPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFFF5266).withValues(alpha: flash * 0.32)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
      final redBolt = Path()
        ..moveTo(size.width * 0.91, size.height * 0.54)
        ..lineTo(size.width * 0.86, size.height * 0.64)
        ..lineTo(size.width * 0.90, size.height * 0.72)
        ..lineTo(size.width * 0.82, size.height * 0.84);
      canvas.drawPath(redBolt, redBoltPaint);
    }

    final sweepY = size.height * (0.18 + progress * 0.64);
    final sweepPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          Colors.transparent,
          const Color(0xFFE50920).withValues(alpha: 0.035),
          Colors.transparent,
        ],
      ).createShader(Rect.fromLTWH(0, sweepY, size.width, 2));
    canvas.drawRect(Rect.fromLTWH(0, sweepY, size.width, 1.2), sweepPaint);

    final vignette = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.transparent,
          const Color(0xFF030304).withValues(alpha: 0.34),
        ],
        stops: const [0.48, 1],
      ).createShader(bounds);
    canvas.drawRect(bounds, vignette);
  }

  @override
  bool shouldRepaint(_CinematicBackdropPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.gravityMotion != gravityMotion;
}

/// Foreground lens layer: keeps the black hole visible over large hero artwork
/// while remaining non-interactive. The catalogue remains fully usable.
class CinematicForeground extends StatefulWidget {
  const CinematicForeground({super.key});

  @override
  State<CinematicForeground> createState() => _CinematicForegroundState();
}

class _CinematicForegroundState extends State<CinematicForeground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: Listenable.merge([_controller, catalogGravityMotion]),
            builder: (context, _) => CustomPaint(
              painter: _CinematicForegroundPainter(
                _controller.value,
                catalogGravityMotion.value,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
}

class _CinematicForegroundPainter extends CustomPainter {
  const _CinematicForegroundPainter(this.progress, this.gravity);

  final double progress;
  final double gravity;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final center = Offset(size.width * 0.5, size.height * 0.51);
    final radius = math.min(size.width, size.height) * 0.17;
    final pulse = 1 + math.sin(progress * math.pi * 2) * 0.025;
    final outer = Rect.fromCenter(
      center: center,
      width: radius * 4.1 * pulse,
      height: radius * 1.28,
    );

    // Luminous gravitational lens, intentionally visible over the hero image.
    canvas.drawOval(
      outer,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 18
        ..shader = SweepGradient(
          transform: GradientRotation(progress * math.pi * 2 + gravity * 0.65),
          colors: const [
            Color(0x003A9FFF),
            Color(0xCC8ADFFF),
            Color(0xD9FFFFFF),
            Color(0xE8F04459),
            Color(0x99FFB36B),
            Color(0x003A9FFF),
          ],
        ).createShader(outer)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 13),
    );
    final inner = Rect.fromCenter(
      center: center,
      width: radius * 2.65,
      height: radius * 0.76,
    );
    canvas.drawOval(
      inner,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = const Color(0xFFFFE4C8).withValues(alpha: 0.78)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );

    // Event horizon remains a true black void with a narrow glowing rim.
    canvas.drawCircle(
      center,
      radius * 0.60,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF000000),
            const Color(0xFF000000),
            const Color(0xFF05070B).withValues(alpha: 0.88),
            Colors.transparent,
          ],
          stops: const [0, 0.72, 0.88, 1],
        ).createShader(Rect.fromCircle(center: center, radius: radius * 0.78)),
    );

    // Polar jets and bent light streaks intensify with a swipe.
    final energy = 0.32 + gravity.abs() * 0.42;
    final jet = Paint()
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF8EDBFF).withValues(alpha: energy)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    canvas.drawLine(
      Offset(center.dx, center.dy - radius * 0.55),
      Offset(center.dx, center.dy - radius * 2.2),
      jet,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy + radius * 0.55),
      Offset(center.dx, center.dy + radius * 2.2),
      jet,
    );
    final stream = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFB8E8FF).withValues(alpha: energy * 0.8)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.8);
    for (var i = 0; i < 24; i++) {
      final angle = i * math.pi / 12 + progress * math.pi * 1.4 + gravity * 0.5;
      final start = Offset(
        center.dx + math.cos(angle) * radius * 2.05,
        center.dy + math.sin(angle) * radius * 1.42,
      );
      final control = Offset(
        center.dx + math.cos(angle + 0.3) * radius * 1.08,
        center.dy + math.sin(angle + 0.3) * radius * 0.78,
      );
      final end = Offset(
        center.dx + math.cos(angle + 0.12) * radius * 0.62,
        center.dy + math.sin(angle + 0.12) * radius * 0.48,
      );
      canvas.drawPath(
        Path()..moveTo(start.dx, start.dy)..quadraticBezierTo(control.dx, control.dy, end.dx, end.dy),
        stream,
      );
    }
  }

  @override
  bool shouldRepaint(_CinematicForegroundPainter old) =>
      old.progress != progress || old.gravity != gravity;
}
