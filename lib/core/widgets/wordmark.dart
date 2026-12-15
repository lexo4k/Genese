import 'package:flutter/material.dart';
import 'package:telaviva/core/theme/app_colors.dart';
import 'package:telaviva/core/theme/app_typography.dart';

/// TelaViva's own screen-and-play signature, shared by web and native apps.
class Wordmark extends StatelessWidget {
  const Wordmark({this.size = 22, super.key});

  final double size;

  @override
  Widget build(BuildContext context) {
    final base = AppTypography.displayStyle(
      size: size,
      letterSpacing: -0.55,
    );

    return Semantics(
      label: 'TelaViva, início',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: size * 1.48,
              height: size * 1.48,
              decoration: BoxDecoration(
                color: AppColors.soot,
                borderRadius: BorderRadius.circular(size * 0.34),
                border: Border.all(
                  color: AppColors.silver.withValues(alpha: 0.88),
                  width: 1.35,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.lampGlow(0.13),
                    blurRadius: size * 0.65,
                    spreadRadius: -size * 0.25,
                  ),
                ],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(
                    Icons.tv_rounded,
                    size: size * 1.12,
                    color: AppColors.silver,
                  ),
                  Icon(
                    Icons.play_arrow_rounded,
                    size: size * 0.62,
                    color: AppColors.lamp,
                  ),
                  Positioned(
                    right: size * 0.13,
                    top: size * 0.13,
                    child: Container(
                      width: size * 0.19,
                      height: size * 0.19,
                      decoration: const BoxDecoration(
                        color: AppColors.lamp,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: size * 0.38),
            RichText(
              text: TextSpan(
                style: base,
                children: [
                  const TextSpan(text: 'TELA'),
                  TextSpan(
                    text: 'VIVA',
                    style: base.copyWith(color: AppColors.lamp),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
