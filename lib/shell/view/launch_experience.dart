import 'package:flutter/material.dart';
import 'package:telaviva/core/theme/app_colors.dart';
import 'package:telaviva/core/theme/app_typography.dart';
import 'package:telaviva/core/widgets/wordmark.dart';

/// A restrained, cinematic brand reveal over the app that is already opening.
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
      duration: const Duration(milliseconds: 1450),
    );
    _screenFade = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.0, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 18,
      ),
      TweenSequenceItem(tween: ConstantTween<double>(1.0), weight: 58),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 0.0)
            .chain(CurveTween(curve: Curves.easeInOutCubic)),
        weight: 24,
      ),
    ]).animate(_controller);
    _logoFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.10, 0.48, curve: Curves.easeOut),
    );
    _logoScale = Tween<double>(begin: 0.94, end: 1).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.08, 0.62, curve: Curves.easeOutCubic),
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
                        Color(0xFF151313),
                        Color(0xFF090909),
                        Color(0xFF050505),
                      ],
                      stops: [0, 0.52, 1],
                    ),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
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
                                AppColors.lamp.withValues(alpha: 0.19),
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
                                AppColors.silver.withValues(alpha: 0.09),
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
                                const Wordmark(size: 37),
                                const SizedBox(height: 22),
                                Text(
                                  'SEU UNIVERSO DE ENTRETENIMENTO',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.monoStyle(
                                    size: 9,
                                    letterSpacing: 1.65,
                                    color: AppColors.screenDim,
                                  ),
                                ),
                                const SizedBox(height: 17),
                                Container(
                                  width: 30,
                                  height: 2,
                                  decoration: BoxDecoration(
                                    color: AppColors.lamp,
                                    borderRadius: BorderRadius.circular(8),
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppColors.lamp.withValues(alpha: 0.42),
                                        blurRadius: 12,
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
