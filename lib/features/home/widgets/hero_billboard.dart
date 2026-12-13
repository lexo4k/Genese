import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:telaviva/core/theme/app_colors.dart';
import 'package:telaviva/core/theme/app_spacing.dart';
import 'package:telaviva/core/theme/app_typography.dart';
import 'package:telaviva/core/widgets/meta_bar.dart';
import 'package:telaviva/core/widgets/net_image.dart';
import 'package:telaviva/core/widgets/selectable_copy.dart';
import 'package:telaviva/data/models/media_item.dart';
import 'package:telaviva/shell/view/app_shell.dart';

/// TelaViva's editorial spotlight: featured artwork, concise metadata, and direct actions.
class HeroBillboard extends HookWidget {
  const HeroBillboard({
    required this.item,
    required this.spotlightCount,
    required this.onWatch,
    required this.onTrailer,
    required this.onDetails,
    required this.onAdvance,
    required this.isSaved,
    required this.onToggleSave,
    super.key,
  });

  final MediaItem item;
  final int spotlightCount;
  final VoidCallback onWatch;
  final VoidCallback onTrailer;
  final VoidCallback onDetails;
  final VoidCallback onAdvance;
  final bool isSaved;
  final VoidCallback onToggleSave;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isCompact = width < Breakpoints.compact;
    final reduced = MediaQuery.disableAnimationsOf(context);

    // The spotlight advances on its own, slowly, unless the reader has asked
    // the system to stop moving things.
    useEffect(() {
      if (reduced || spotlightCount < 2) return null;
      final timer = Stream<void>.periodic(
        const Duration(seconds: 9),
      ).listen((_) => onAdvance());
      return timer.cancel;
    }, [reduced, spotlightCount, onAdvance]);

    // On a phone the copy runs to a three-line title, a synopsis and four
    // buttons that wrap to two rows. Pinning that inside a fixed height
    // overflowed, so the artwork takes a band and the copy sets the height.
    if (isCompact) {
      return Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 430,
            child: Stack(
              fit: StackFit.expand,
              children: [
                AnimatedSwitcher(
                  duration: Motion.slow,
                  layoutBuilder: (currentChild, previousChildren) => Stack(
                    fit: StackFit.expand,
                    children: [...previousChildren, ?currentChild],
                  ),
                  child: NetImage(
                    key: ValueKey(item.id),
                    url: item.backdrop(),
                  ),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(gradient: AppColors.backdropFade),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(height: ShellChrome.of(context) + 210),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Insets.lg,
                  0,
                  Insets.lg,
                  Insets.lg,
                ),
                child: _Copy(
                  item: item,
                  isCompact: true,
                  onWatch: onWatch,
                  onTrailer: onTrailer,
                  onDetails: onDetails,
                  isSaved: isSaved,
                  onToggleSave: onToggleSave,
                ),
              ),
            ],
          ),
        ],
      );
    }

    // Match the details view banner exactly (a fixed 520), so the first row
    // sits at the same place and the fold behaves the same on both screens,
    // instead of a viewport fraction that can grow tall enough to swallow it.
    const height = 520.0;

    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedSwitcher(
            duration: Motion.slow,
            // Expand the crossfade's children, or the image falls back to its
            // intrinsic width under loose constraints and floats in the middle
            // with black gutters on a wide window instead of filling the frame.
            layoutBuilder: (currentChild, previousChildren) => Stack(
              fit: StackFit.expand,
              children: [...previousChildren, ?currentChild],
            ),
            child: NetImage(
              key: ValueKey(item.id),
              url: item.backdrop(),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(gradient: AppColors.backdropScrim),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(gradient: AppColors.backdropFade),
          ),
          Align(
            alignment: Alignment.bottomLeft,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                isCompact ? Insets.lg : Insets.xxl,
                0,
                Insets.lg,
                isCompact ? Insets.xl : Insets.xxl,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: _Copy(
                  item: item,
                  isCompact: isCompact,
                  onWatch: onWatch,
                  onTrailer: onTrailer,
                  onDetails: onDetails,
                  isSaved: isSaved,
                  onToggleSave: onToggleSave,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Copy extends StatelessWidget {
  const _Copy({
    required this.item,
    required this.isCompact,
    required this.onWatch,
    required this.onTrailer,
    required this.onDetails,
    required this.isSaved,
    required this.onToggleSave,
  });

  final MediaItem item;
  final bool isCompact;
  final VoidCallback onWatch;
  final VoidCallback onTrailer;
  final VoidCallback onDetails;
  final bool isSaved;
  final VoidCallback onToggleSave;

  @override
  Widget build(BuildContext context) {
    return SelectableCopy(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Eyebrow('DESTAQUE', color: AppColors.lamp),
              const SizedBox(width: Insets.sm),
              Eyebrow(item.type.label),
            ],
          ),
          const SizedBox(height: Insets.sm),
          Text(
            item.title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.displayStyle(
              size: isCompact ? 40 : 64,
              letterSpacing: isCompact ? -1.2 : -2.2,
            ),
          ),
          const SizedBox(height: Insets.sm),
          Row(
            children: [
              RatingPip(rating: item.rating, size: 12),
              if (item.rating != '—') const SizedBox(width: Insets.sm),
              MetaBar(entries: [item.year], size: 12),
            ],
          ),
          const SizedBox(height: Insets.md),
          Text(
            item.overview,
            maxLines: isCompact ? 3 : 4,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.bodyStyle(size: isCompact ? 14 : 16),
          ),
          const SizedBox(height: Insets.lg),
          SelectionContainer.disabled(
            child: Wrap(
              spacing: Insets.sm,
              runSpacing: Insets.sm,
              children: [
                FilledButton.icon(
                  onPressed: onWatch,
                  icon: const Icon(Icons.play_arrow_rounded, size: 22),
                  label: const Text('Assistir'),
                ),
                _QuietAction(
                  icon: isSaved ? Icons.check_rounded : Icons.add_rounded,
                  label: isSaved ? 'Na minha lista' : 'Minha lista',
                  onPressed: onToggleSave,
                ),
                _QuietAction(
                  icon: Icons.play_circle_outline_rounded,
                  label: 'Trailer',
                  onPressed: onTrailer,
                ),
                _QuietAction(
                  icon: Icons.info_outline_rounded,
                  label: 'Detalhes',
                  onPressed: onDetails,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}


class _QuietAction extends StatelessWidget {
  const _QuietAction({required this.icon, required this.label, required this.onPressed});
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      foregroundColor: AppColors.screen,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      textStyle: AppTypography.bodyStyle(size: 13, weight: 500),
    ),
    icon: Icon(icon, size: 18),
    label: Text(label),
  );
}
