import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:telaviva/shell/view/cinematic_backdrop.dart';

/// Gives real catalogue posters a short, staggered "thrown into place" arrival.
class CinematicArrival extends StatefulWidget {
  const CinematicArrival({
    required this.index,
    required this.child,
    super.key,
  });

  final int index;
  final Widget child;

  @override
  State<CinematicArrival> createState() => _CinematicArrivalState();
}

class _CinematicArrivalState extends State<CinematicArrival>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1050),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;

    final begin = (widget.index * 0.045).clamp(0.0, 0.58).toDouble();
    final end = math.min(1.0, begin + 0.46).toDouble();
    final animation = CurvedAnimation(
      parent: _controller,
      curve: Interval(begin, end, curve: Curves.easeOutBack),
    );
    final direction = widget.index.isEven ? -1.0 : 1.0;

    return ValueListenableBuilder<double>(
      valueListenable: catalogGravityMotion,
      child: widget.child,
      builder: (context, impulse, child) => TweenAnimationBuilder<double>(
        tween: Tween<double>(end: impulse),
        duration: const Duration(milliseconds: 190),
        curve: Curves.easeOutCubic,
        builder: (context, gravity, _) => AnimatedBuilder(
          animation: animation,
          child: child,
          builder: (context, child) {
            final progress = animation.value;
            // Every poster receives a slightly different orbital vector.
            // A swipe pulls the shelf into a brief gravitational wave instead
            // of merely changing the background lighting.
            final phase = widget.index * 0.83;
            final orbitalDirection = math.sin(phase).sign;
            final pull = gravity.abs();
            final gravityOffset = Offset(
              -gravity * (7.0 + (widget.index % 4) * 2.0),
              -pull * (3.0 + math.cos(phase).abs() * 7.0),
            );
            return Opacity(
              opacity: progress.clamp(0.0, 1.0).toDouble(),
              child: Transform.translate(
                offset: Offset(
                  direction * 44 * (1 - progress) + gravityOffset.dx,
                  34 * (1 - progress) + gravityOffset.dy,
                ),
                child: Transform.rotate(
                  angle: direction * 0.075 * (1 - progress) +
                      orbitalDirection * gravity * 0.018,
                  child: Transform.scale(
                    scale: (0.84 + progress * 0.16) + pull * 0.018,
                    child: child,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
