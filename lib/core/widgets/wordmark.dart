import 'package:flutter/material.dart';
import 'package:telaviva/core/theme/app_colors.dart';
import 'package:telaviva/core/theme/app_typography.dart';

/// TELAVIVA, with the lamp burning through the middle of the word.
class Wordmark extends StatelessWidget {
  const Wordmark({this.size = 22, super.key});

  final double size;

  @override
  Widget build(BuildContext context) {
    final base = AppTypography.displayStyle(
      size: size,
      letterSpacing: -0.4,
    );

    return Semantics(
      label: 'TelaViva, home',
      child: ExcludeSemantics(
        child: RichText(
          text: TextSpan(
            style: base,
            children: [
              const TextSpan(text: 'TELA'),
              TextSpan(
                text: 'V',
                style: base.copyWith(color: AppColors.lamp),
              ),
              const TextSpan(text: 'IVA'),
            ],
          ),
        ),
      ),
    );
  }
}
