import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:telaviva/core/theme/app_colors.dart';
import 'package:telaviva/core/theme/app_spacing.dart';
import 'package:telaviva/core/theme/app_typography.dart';
import 'package:telaviva/core/widgets/meta_bar.dart';

/// Something broke. Say what, and give the reader the one move that helps.
class ErrorView extends StatelessWidget {
  const ErrorView({
    required this.message,
    this.onRetry,
    this.compact = false,
    super.key,
  });

  final String message;
  final VoidCallback? onRetry;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return _CenteredNotice(
      compact: compact,
      icon: Icons.wifi_tethering_off_rounded,
      iconColor: AppColors.filament,
      eyebrow: 'Conexão perdida',
      message: message,
      action: onRetry == null
          ? null
          : FilledButton(onPressed: onRetry, child: const Text('Tentar novamente')),
    );
  }
}

/// Nothing here yet. Point at the way out.
class EmptyView extends StatelessWidget {
  const EmptyView({
    required this.eyebrow,
    required this.message,
    this.icon = Icons.theaters_outlined,
    this.action,
    this.compact = false,
    super.key,
  });

  final String eyebrow;
  final String message;
  final IconData icon;
  final Widget? action;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return _CenteredNotice(
      compact: compact,
      icon: icon,
      iconColor: AppColors.screenDim,
      eyebrow: eyebrow,
      message: message,
      action: action,
    );
  }
}

class _CenteredNotice extends StatelessWidget {
  const _CenteredNotice({
    required this.icon,
    required this.iconColor,
    required this.eyebrow,
    required this.message,
    required this.compact,
    this.action,
  });

  final IconData icon;
  final Color iconColor;
  final String eyebrow;
  final String message;
  final bool compact;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(compact ? Insets.lg : Insets.xxl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: compact ? 28 : 36, color: iconColor),
              const SizedBox(height: Insets.md),
              Eyebrow(eyebrow),
              const SizedBox(height: Insets.xs),
              Text(
                message,
                textAlign: TextAlign.center,
                style: AppTypography.bodyStyle(size: 15),
              ),
              if (action != null) ...[
                const SizedBox(height: Insets.lg),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A black-hole style loading transition instead of a generic grey spinner.
class LoadingView extends StatefulWidget {
  const LoadingView({super.key});

  @override
  State<LoadingView> createState() => _LoadingViewState();
}

class _LoadingViewState extends State<LoadingView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return ColoredBox(
      color: AppColors.ink,
      child: Center(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final phase = reduced ? 0.5 : _controller.value;
          final pulse = 0.5 + 0.5 * math.sin(phase * math.pi * 2);
          return SizedBox(
            width: 184,
            height: 184,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CustomPaint(
                  size: const Size(184, 184),
                  painter: _BlackHoleLoaderPainter(phase, pulse),
                ),
                Container(
                  width: 74,
                  height: 74,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF010102),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFE50920).withValues(alpha: 0.24 + pulse * 0.12),
                        blurRadius: 34,
                        spreadRadius: 5,
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 35,
                  height: 35,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.black,
                  ),
                ),
              ],
            ),
          );
        },
      ),
      ),
    );
  }
}

class _BlackHoleLoaderPainter extends CustomPainter {
  const _BlackHoleLoaderPainter(this.progress, this.pulse);

  final double progress;
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final bounds = Offset.zero & size;
    final orbitRect = Rect.fromCenter(
      center: center,
      width: size.width * 0.91,
      height: size.height * 0.34,
    );

    canvas.drawCircle(
      center,
      size.width * 0.46,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFE50920).withValues(alpha: 0.12 + pulse * 0.06),
            const Color(0xFF168DFF).withValues(alpha: 0.055),
            Colors.transparent,
          ],
          stops: const [0, 0.55, 1],
        ).createShader(bounds),
    );

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(progress * math.pi * 2);
    canvas.translate(-center.dx, -center.dy);
    canvas.drawOval(
      orbitRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..shader = const SweepGradient(
          colors: [
            Color(0x00000000),
            Color(0xFF238FFF),
            Color(0xFFFFFFFF),
            Color(0xFFE50920),
            Color(0x00000000),
          ],
          stops: [0, 0.24, 0.44, 0.70, 1],
        ).createShader(orbitRect)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );

    final streakPaint = Paint()
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFD8F3FF).withValues(alpha: 0.22 + pulse * 0.16);
    for (var i = 0; i < 14; i++) {
      final angle = i * math.pi / 7;
      final outer = size.width * (0.40 + (i.isEven ? 0.055 : 0.015));
      final inner = size.width * 0.28;
      canvas.drawLine(
        Offset(center.dx + math.cos(angle) * outer, center.dy + math.sin(angle) * outer),
        Offset(center.dx + math.cos(angle) * inner, center.dy + math.sin(angle) * inner),
        streakPaint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BlackHoleLoaderPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.pulse != pulse;
}
