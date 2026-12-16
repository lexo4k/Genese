import 'dart:async';

import 'package:flutter/material.dart';
import 'package:telaviva/core/theme/app_colors.dart';
import 'package:telaviva/core/theme/app_spacing.dart';
import 'package:telaviva/core/theme/app_typography.dart';
import 'package:telaviva/core/widgets/wordmark.dart';

/// A short, branded launch moment shown above the already-loading app.
class LaunchExperience extends StatefulWidget {
  const LaunchExperience({required this.child, super.key});

  final Widget child;

  @override
  State<LaunchExperience> createState() => _LaunchExperienceState();
}

class _LaunchExperienceState extends State<LaunchExperience>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;
  late final Animation<double> _fade;
  Timer? _dismissTimer;
  bool _visible = true;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();
    _scale = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutBack,
    );
    _fade = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    );
    _dismissTimer = Timer(const Duration(milliseconds: 1850), () {
      if (mounted) setState(() => _visible = false);
    });
  }

  @override
  void dispose() {
    _dismissTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        IgnorePointer(
          ignoring: !_visible,
          child: AnimatedOpacity(
            opacity: _visible ? 1 : 0,
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeInOut,
            child: ColoredBox(
              color: AppColors.ink,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Positioned(
                    width: 360,
                    height: 360,
                    top: -160,
                    left: -130,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            AppColors.lamp.withValues(alpha: 0.24),
                            AppColors.lamp.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    width: 320,
                    height: 320,
                    bottom: -160,
                    right: -110,
                    child: DecoratedBox(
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
                      opacity: _fade,
                      child: ScaleTransition(
                        scale: _scale,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Wordmark(size: 34),
                            const SizedBox(height: Insets.lg),
                            Text(
                              'SEU PRÓXIMO PLAY COMEÇA AQUI',
                              textAlign: TextAlign.center,
                              style: AppTypography.monoStyle(
                                size: 10,
                                letterSpacing: 2.1,
                                color: AppColors.screenDim,
                              ),
                            ),
                            const SizedBox(height: Insets.xl),
                            SizedBox(
                              width: 116,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(20),
                                child: const LinearProgressIndicator(
                                  minHeight: 2,
                                  backgroundColor: AppColors.ash,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    AppColors.lamp,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 28,
                    child: Text(
                      'TELAVIVA PLAY',
                      textAlign: TextAlign.center,
                      style: AppTypography.monoStyle(
                        size: 9,
                        letterSpacing: 2.8,
                        color: AppColors.screenDim.withValues(alpha: 0.62),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
