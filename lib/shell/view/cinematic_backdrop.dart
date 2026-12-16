import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Catalog scroll impulses repaint the gravitational field without a ticker.
final ValueNotifier<double> catalogGravityMotion = ValueNotifier<double>(0);

class CinematicBackdrop extends StatelessWidget {
  const CinematicBackdrop({super.key});

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          painter: _CinematicBackdropPainter(),
          child: const SizedBox.expand(),
        ),
      );
}

/// Lightweight black-hole scene: dark event horizon, bent light and a layered
/// accretion flow. It is painted behind catalog content and only repaints on
/// catalog movement; no continuously running animation is used.
class _CinematicBackdropPainter extends CustomPainter {
  _CinematicBackdropPainter() : super(repaint: catalogGravityMotion);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final motion = catalogGravityMotion.value.clamp(-1.0, 1.0).toDouble();
    final scale = math.min(size.width, size.height);
    final center = Offset(size.width * 0.50, size.height * 0.40);
    final r = scale * 0.145;
    final oval = Rect.fromCenter(
      center: center,
      width: r * (4.25 + motion.abs() * 0.08),
      height: r * 1.08,
    );

    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0, -0.15),
          radius: 1.15,
          colors: [Color(0xFF101522), Color(0xFF07090F), Color(0xFF030405)],
          stops: [0, 0.58, 1],
        ).createShader(bounds),
    );

    // Sparse stars, fixed in place to keep scrolling inexpensive.
    for (var i = 0; i < 42; i++) {
      final x = ((i * 83 + 31) % 997) / 997 * size.width;
      final y = ((i * 149 + 17) % 991) / 991 * size.height;
      canvas.drawCircle(
        Offset(x, y),
        i % 9 == 0 ? 1.15 : 0.55,
        Paint()..color = const Color(0xFFB9D4F2).withValues(alpha: 0.08 + (i % 4) * 0.025),
      );
    }

    // Distant, faint matter streaks curve toward the gravitational centre.
    final streamPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF8AB9E8).withValues(alpha: 0.045 + motion.abs() * 0.025);
    for (var i = 0; i < 10; i++) {
      final a = i * math.pi / 5;
      final start = Offset(center.dx + math.cos(a) * size.width * 0.62,
          center.dy + math.sin(a) * size.height * 0.56);
      final control = Offset(center.dx + math.cos(a + 0.55) * r * 2.5,
          center.dy + math.sin(a + 0.55) * r * 1.45);
      final end = Offset(center.dx + math.cos(a + 0.12) * r * 1.05,
          center.dy + math.sin(a + 0.12) * r * 0.60);
      canvas.drawPath(Path()..moveTo(start.dx, start.dy)..quadraticBezierTo(
        control.dx, control.dy, end.dx, end.dy), streamPaint);
    }

    // Rear half of the accretion disc.
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, 0, size.width, center.dy));
    _drawAccretion(canvas, oval, r, motion, rear: true);
    canvas.restore();

    // Gravitationally lensed photon ring: thin, bright, asymmetric arc.
    final lens = Rect.fromCenter(center: center.translate(0, -r * 0.015),
        width: r * 2.18, height: r * 2.18);
    canvas.drawOval(lens, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.4, r * 0.035)
      ..shader = SweepGradient(colors: const [
        Color(0x00FFFFFF), Color(0x99A9D8FF), Color(0xFFE9F4FF),
        Color(0x88F4A86D), Color(0x00FFFFFF),
      ], stops: const [0, 0.22, 0.42, 0.68, 1]).createShader(lens));

    // Event horizon and its deep shadow.
    canvas.drawCircle(center, r * 0.88, Paint()
      ..shader = RadialGradient(colors: const [
        Color(0xFF000000), Color(0xFF000000), Color(0xFF010207),
      ], stops: const [0, 0.88, 1]).createShader(
        Rect.fromCircle(center: center, radius: r * 0.88)));
    canvas.drawCircle(center, r * 0.91, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.10
      ..color = const Color(0xFF020308).withValues(alpha: 0.95));

    // Front half of the disc overlaps the shadow, creating the familiar
    // lensed "ring above and below" appearance without hiding catalogue tiles.
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, center.dy, size.width, size.height));
    _drawAccretion(canvas, oval, r, motion, rear: false);
    canvas.restore();

    // Soft edge vignette keeps poster text legible.
    canvas.drawRect(bounds, Paint()
      ..shader = const RadialGradient(
        colors: [Colors.transparent, Color(0x66000000)],
        stops: [0.42, 1],
      ).createShader(bounds));
  }

  void _drawAccretion(Canvas canvas, Rect oval, double r, double motion,
      {required bool rear}) {
    final shift = motion * r * 0.025;
    final rect = oval.shift(Offset(shift, 0));
    final broad = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * (rear ? 0.28 : 0.34)
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFE36C48).withValues(alpha: rear ? 0.13 : 0.19);
    canvas.drawOval(rect, broad);
    final hot = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.075
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(colors: const [
        Color(0x002B72B7), Color(0xAA5CA9E8), Color(0xFFF5D6A2),
        Color(0xFFE96B43), Color(0xAA8BBCEB), Color(0x002B72B7),
      ], transform: GradientRotation(motion * 0.12)).createShader(rect);
    canvas.drawOval(rect, hot);
    final inner = rect.deflate(r * 0.105);
    canvas.drawOval(inner, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.018
      ..color = const Color(0xFFFFD8B1).withValues(alpha: rear ? 0.30 : 0.48));
  }

  @override
  bool shouldRepaint(_CinematicBackdropPainter oldDelegate) => false;
}
