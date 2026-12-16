import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:telaviva/core/theme/app_colors.dart';
import 'package:telaviva/core/theme/app_spacing.dart';

/// Dark cinematic placeholder. A low red pulse replaces the flat grey block.
class Pulse extends HookWidget {
  const Pulse({
    required this.width,
    required this.height,
    this.radius = Radii.md,
    super.key,
  });

  final double width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final controller = useAnimationController(
      duration: const Duration(milliseconds: 1800),
    );

    useEffect(() {
      if (!reduced) unawaited(controller.repeat());
      return null;
    }, [reduced]);

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final phase = reduced ? 0.35 : controller.value;
        return Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                const Color(0xFF080809),
                Color.lerp(const Color(0xFF10090C), const Color(0xFF241015), phase)!,
                const Color(0xFF09090B),
              ],
            ),
            border: Border.all(
              color: AppColors.lamp.withValues(alpha: 0.10 + phase * 0.10),
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.lamp.withValues(alpha: 0.035 + phase * 0.045),
                blurRadius: 18,
                spreadRadius: 1,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: CustomPaint(
              painter: _PulseSweepPainter(reduced ? 0.5 : controller.value),
            ),
          ),
        );
      },
    );
  }
}

class _PulseSweepPainter extends CustomPainter {
  const _PulseSweepPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width * (progress * 1.5 - 0.25);
    final rect = Rect.fromLTWH(x - 34, 0, 68, size.height);
    final paint = Paint()
      ..shader = LinearGradient(
        colors: [
          Colors.transparent,
          AppColors.lamp.withValues(alpha: 0.10),
          Colors.transparent,
        ],
      ).createShader(rect);
    canvas.drawRect(rect, paint);
  }

  @override
  bool shouldRepaint(_PulseSweepPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Poster placeholders arrive from a shared dark focal point, like cards
/// being dealt onto the shelf. Motion is staggered and respects reduced motion.
class PosterRowSkeleton extends StatefulWidget {
  const PosterRowSkeleton({required this.cardWidth, super.key});

  final double cardWidth;

  @override
  State<PosterRowSkeleton> createState() => _PosterRowSkeletonState();
}

class _PosterRowSkeletonState extends State<PosterRowSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final width = widget.cardWidth;
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: Insets.xxs),
      itemCount: 8,
      separatorBuilder: (_, _) => const SizedBox(width: Insets.sm),
      itemBuilder: (context, index) {
        final start = index * 0.055;
        final end = math.min(1.0, start + 0.48);
        final animation = CurvedAnimation(
          parent: _controller,
          curve: Interval(start, end, curve: Curves.easeOutBack),
        );
        return AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final progress = reduced ? 1.0 : animation.value;
            final centerDistance = (index - 3.5).abs();
            return Transform.translate(
              offset: Offset(
                reduced ? 0 : (index < 4 ? 1 : -1) * centerDistance * 13 * (1 - progress),
                reduced ? 0 : 18 * (1 - progress),
              ),
              child: Transform.scale(
                scale: reduced ? 1 : 0.84 + progress * 0.16,
                child: Opacity(
                  opacity: reduced ? 1 : progress.clamp(0.0, 1.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Pulse(width: width, height: width * 1.5),
                      const SizedBox(height: Insets.xs),
                      Pulse(width: width * 0.75, height: 12, radius: Radii.sm),
                      const SizedBox(height: 6),
                      Pulse(width: width * 0.4, height: 9, radius: Radii.sm),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
