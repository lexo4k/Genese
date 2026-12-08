import 'package:flutter/material.dart';
import 'package:telaviva/core/config/app_config.dart';
import 'package:telaviva/core/theme/app_colors.dart';
import 'package:telaviva/core/theme/app_spacing.dart';
import 'package:telaviva/core/theme/app_typography.dart';
import 'package:telaviva/core/widgets/wordmark.dart';
import 'package:telaviva/shell/view/page_padding.dart';

/// Rodapé institucional do TelaViva, sem créditos pessoais ou links externos.
class SliverAppFooter extends StatelessWidget {
  const SliverAppFooter({super.key});

  @override
  Widget build(BuildContext context) =>
      const SliverToBoxAdapter(child: AppFooter());
}

class AppFooter extends StatelessWidget {
  const AppFooter({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: Insets.xxxl),
      child: Container(
        width: double.infinity,
        color: AppColors.soot.withValues(alpha: 0.4),
        padding: const EdgeInsets.symmetric(
          horizontal: Insets.lg,
          vertical: Insets.xl,
        ),
        child: PagePadding(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Wordmark(size: 20),
              const SizedBox(height: Insets.xs),
              Text(
                'Filmes e séries em um só lugar.',
                style: AppTypography.bodyStyle(
                  size: 13,
                  color: AppColors.screenDim,
                ),
              ),
              const SizedBox(height: Insets.md),
              const Divider(),
              const SizedBox(height: Insets.sm),
              Text(
                AppConfig.tmdbAttribution,
                style: AppTypography.monoStyle(
                  size: 10,
                  letterSpacing: 0.35,
                  color: AppColors.screenDim,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
