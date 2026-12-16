import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:telaviva/core/theme/app_colors.dart';
import 'package:telaviva/core/theme/app_typography.dart';
import 'package:telaviva/core/widgets/wordmark.dart';

/// Cinematic brand reveal over the app that is already opening.
/// The dark treatment avoids a white flash and keeps the motion restrained.
class LaunchExperience extends StatefulWidget {
  const LaunchExperience({required this.child, super.key});

  final Widget child;

  @override
  State<LaunchExperience> createState() => _LaunchExperienceState();
}

class _LaunchExperienceState extends State<LaunchExperience>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _screenFade;
  late final Animation<double> _logoFade;
  late final Animation<double> _logoScale;
  bool _visible = true;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2050),
    );
    _screenFade = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.0, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 14,
      ),
      TweenSequenceItem(tween: ConstantTween<double>(1.0), weight: 62),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 0.0)
            .chain(CurveTween(curve: Curves.easeInOutCubic)),
        weight: 24,
      ),
    ]).animate(_controller);
    _logoFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.12, 0.52, curve: Curves.easeOutCubic),
    );
    _logoScale = Tween<double>(begin: 0.91, end: 1).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.08, 0.66, curve: Curves.easeOutBack),
      ),
    );
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _visible = false);
      }
    });
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (_visible)
          IgnorePointer(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) => Opacity(
                opacity: _screenFade.value,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFF111117),
                        Color(0xFF09090D),
                        Color(0xFF050506),
                      ],
                      stops: [0, 0.54, 1],
                    ),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CustomPaint(
                        painter: _LaunchAtmospherePainter(_controller.value),
                      ),
                      Positioned(
                        top: -190,
                        left: -150,
                        child: Container(
                          width: 420,
                          height: 420,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [
                                AppColors.lamp.withValues(alpha: 0.20),
                                AppColors.lamp.withValues(alpha: 0),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: -230,
                        right: -170,
                        child: Container(
                          width: 460,
                          height: 460,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [
                                AppColors.silver.withValues(alpha: 0.10),
                                AppColors.silver.withValues(alpha: 0),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Center(
                        child: FadeTransition(
                          opacity: _logoFade,
                          child: ScaleTransition(
                            scale: _logoScale,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                    vertical: 16,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(22),
                                    color: const Color(0xFF111116)
                                        .withValues(alpha: 0.42),
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.07),
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppColors.lamp
                                            .withValues(alpha: 0.12),
                                        blurRadius: 42,
                                        spreadRadius: 2,
                                      ),
                                    ],
                                  ),
                                  child: const Wordmark(size: 39),
                                ),
                                const SizedBox(height: 25),
                                Text(
                                  'SEU UNIVERSO DE ENTRETENIMENTO',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.monoStyle(
                                    size: 9,
                                    letterSpacing: 1.8,
                                    color: AppColors.screenDim,
                                  ),
                                ),
                                const SizedBox(height: 20),
                                Container(
                                  width: 42,
                                  height: 2,
                                  decoration: BoxDecoration(
                                    color: AppColors.lamp,
                                    borderRadius: BorderRadius.circular(8),
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppColors.lamp
                                            .withValues(alpha: 0.55),
                                        blurRadius: 16,
                                        spreadRadius: 1,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _LaunchAtmospherePainter extends CustomPainter {
  const _LaunchAtmospherePainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final grid = Paint()
      ..color = Colors.white.withValues(alpha: 0.018)
      ..strokeWidth = 0.7;
    const spacing = 58.0;
    for (var x = 0.0; x <= size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (var y = 0.0; y <= size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final sweepX = size.width * (-0.18 + progress * 1.36);
    final sweep = Paint()
      ..shader = LinearGradient(
        colors: [
          Colors.transparent,
          AppColors.lamp.withValues(alpha: 0.16),
          Colors.white.withValues(alpha: 0.035),
          Colors.transparent,
        ],
        stops: const [0, 0.42, 0.54, 1],
      ).createShader(Rect.fromLTWH(sweepX - 110, 0, 220, size.height));
    canvas.drawRect(bounds, sweep);

    final pulse = 0.5 + 0.5 * math.sin(progress * math.pi * 2);
    final center = Offset(size.width * 0.5, size.height * 0.48);
    final radius = math.min(size.width, size.height) * 0.23;
    final halo = Paint()
      ..shader = RadialGradient(
        colors: [
          AppColors.lamp.withValues(alpha: 0.12 + pulse * 0.05),
          AppColors.lamp.withValues(alpha: 0.035),
          Colors.transparent,
        ],
        stops: const [0, 0.42, 1],
      ).createShader(Rect.fromCircle(
        center: center,
        radius: math.max(size.width, size.height) * 0.62,
      ));
    canvas.drawRect(bounds, halo);

    // Deep central void and a thin, animated red accretion ring.
    canvas.drawCircle(
      center,
      radius * 0.58,
      Paint()
        ..color = const Color(0xFF010102)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
    canvas.drawCircle(
      center,
      radius * 0.47,
      Paint()..color = const Color(0xFF000000),
    );
    final ringRect = Rect.fromCenter(
      center: center,
      width: radius * 2.55,
      height: radius * 0.76,
    );
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-0.18 + progress * math.pi * 0.12);
    canvas.translate(-center.dx, -center.dy);
    canvas.drawOval(
      ringRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..shader = SweepGradient(
          colors: [
            Colors.transparent,
            AppColors.lamp.withValues(alpha: 0.12),
            AppColors.lamp.withValues(alpha: 0.95),
            const Color(0xFFFF6A54).withValues(alpha: 0.72),
            Colors.transparent,
          ],
          stops: const [0, 0.24, 0.48, 0.72, 1],
          transform: GradientRotation(progress * math.pi * 2),
        ).createShader(ringRect)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    canvas.restore();

    final vignette = Paint()
      ..shader = const RadialGradient(
        colors: [Colors.transparent, Color(0x99000000)],
        stops: [0.42, 1],
      ).createShader(bounds);
    canvas.drawRect(bounds, vignette);
  }

  @override
  bool shouldRepaint(_LaunchAtmospherePainter oldDelegate) =>
      oldDelegate.progress != progress;
}
