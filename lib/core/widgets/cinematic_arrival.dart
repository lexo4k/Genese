import 'dart:math' as math;

import 'package:flutter/material.dart';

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

    return AnimatedBuilder(
      animation: animation,
      child: widget.child,
      builder: (context, child) {
        final progress = animation.value;
        return Opacity(
          opacity: progress.clamp(0.0, 1.0).toDouble(),
          child: Transform.translate(
            offset: Offset(direction * 44 * (1 - progress), 34 * (1 - progress)),
            child: Transform.rotate(
              angle: direction * 0.075 * (1 - progress),
              child: Transform.scale(
                scale: 0.84 + progress * 0.16,
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}
