import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Scroll impulses repaint the scene only while the catalogue is moving.
final ValueNotifier<double> catalogGravityMotion = ValueNotifier<double>(0);

class CinematicBackdrop extends StatelessWidget {
  const CinematicBackdrop({super.key});

  @override
  Widget build(BuildContext context) => const RepaintBoundary(
        child: CustomPaint(
          painter: _CinematicBackdropPainter(),
          child: SizedBox.expand(),
        ),
      );
}

/// A restrained, static deep-space composition. It avoids per-frame blur,
/// particle animation and foreground overlays so catalogues remain responsive.
class _CinematicBackdropPainter extends CustomPainter {
  const _CinematicBackdropPainter() : super(repaint: catalogGravityMotion);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final motion = catalogGravityMotion.value.abs().clamp(0.0, 1.0).toDouble();

    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF090D18), Color(0xFF050609), Color(0xFF09080B)],
        ).createShader(bounds),
    );

    final center = Offset(size.width * 0.50, size.height * 0.43);
    final scale = math.min(size.width, size.height).toDouble();
    final radius = scale * 0.205;

    // Two broad, low-contrast nebula pools create depth without hiding artwork.
    for (final glow in [
      (Offset(size.width * 0.18, size.height * 0.22), scale * 0.52, const Color(0xFF183B68), 0.10),
      (Offset(size.width * 0.84, size.height * 0.68), scale * 0.48, const Color(0xFF651C2B), 0.075),
    ]) {
      canvas.drawCircle(
        glow.$1,
        glow.$2,
        Paint()
          ..shader = RadialGradient(
            colors: [glow.$3.withValues(alpha: glow.$4), Colors.transparent],
          ).createShader(Rect.fromCircle(center: glow.$1, radius: glow.$2)),
      );
    }

    // Sparse fixed stars: no animation, shadows or expensive blur filters.
    for (var i = 0; i < 34; i++) {
      final x = ((i * 73 + 19) % 997) / 997 * size.width;
      final y = ((i * 137 + 41) % 991) / 991 * size.height;
      final alpha = 0.10 + (i % 4) * 0.035;
      canvas.drawCircle(
        Offset(x, y),
        i % 7 == 0 ? 1.25 : 0.65,
        Paint()..color = const Color(0xFFB9D7F5).withValues(alpha: alpha),
      );
    }

    // Fine gravitational filaments, drawn beneath every catalogue tile.
    final ray = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF82BFEF).withValues(alpha: 0.035 + motion * 0.025);
    for (var i = 0; i < 8; i++) {
      final angle = i * math.pi / 4;
      final start = Offset(
        center.dx + math.cos(angle) * size.width * 0.72,
        center.dy + math.sin(angle) * size.height * 0.72,
      );
      final control = Offset(
        center.dx + math.cos(angle + 0.18) * radius * 2.25,
        center.dy + math.sin(angle + 0.18) * radius * 1.55,
      );
      final end = Offset(
        center.dx + math.cos(angle + 0.06) * radius * 0.95,
        center.dy + math.sin(angle + 0.06) * radius * 0.62,
      );
      canvas.drawPath(
        Path()..moveTo(start.dx, start.dy)..quadraticBezierTo(control.dx, control.dy, end.dx, end.dy),
        ray,
      );
    }

    // Black event horizon with a clean, cinematic accretion disc.
    final disk = Rect.fromCenter(
      center: center,
      width: radius * (3.65 + motion * 0.08),
      height: radius * 0.92,
    );
    canvas.drawOval(
      disk,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 15
        ..color = const Color(0xFFE35A4F).withValues(alpha: 0.13),
    );
    canvas.drawOval(
      disk,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.5
        ..shader = SweepGradient(
          colors: const [
            Color(0x003F8DCE),
            Color(0x886AB9F0),
            Color(0xD9F1B47B),
            Color(0xFFE54850),
            Color(0x994C8FC8),
            Color(0x003F8DCE),
          ],
        ).createShader(disk),
    );

    final innerDisk = Rect.fromCenter(
      center: center,
      width: radius * 2.55,
      height: radius * 0.53,
    );
    canvas.drawOval(
      innerDisk,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = const Color(0xFFFFD7B0).withValues(alpha: 0.36),
    );

    canvas.drawCircle(
      center,
      radius * 0.69,
      Paint()
        ..shader = RadialGradient(
          colors: const [Color(0xFF000000), Color(0xFF000000), Color(0xFF02040A)],
          stops: const [0, 0.82, 1],
        ).createShader(Rect.fromCircle(center: center, radius: radius * 0.69)),
    );

    // A subtle vignette keeps the poster artwork legible at the edges.
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const RadialGradient(
          colors: [Colors.transparent, Color(0x55000000)],
          stops: [0.48, 1],
        ).createShader(bounds),
    );
  }

  @override
  bool shouldRepaint(_CinematicBackdropPainter oldDelegate) => false;
}
