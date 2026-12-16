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
    return Center(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final phase = reduced ? 0.5 : _controller.value;
          final pulse = 0.5 + 0.5 * (1 - (phase * 2 - 1).abs());
          return SizedBox(
            width: 76,
            height: 76,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Transform.rotate(
                  angle: reduced ? 0 : phase * 2 * 3.141592653589793,
                  child: Container(
                    width: 70,
                    height: 70,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.lamp.withValues(alpha: 0.18 + pulse * 0.30),
                        width: 1.4,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.lamp.withValues(alpha: 0.08 + pulse * 0.12),
                          blurRadius: 24,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: AppColors.lamp,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
                ),
                Container(
                  width: 39,
                  height: 39,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF030304),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.lamp.withValues(alpha: 0.22 + pulse * 0.16),
                        blurRadius: 20,
                        spreadRadius: 3,
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 13,
                  height: 13,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFF000000),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
