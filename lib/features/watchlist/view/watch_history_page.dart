import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:telaviva/core/theme/app_colors.dart';
import 'package:telaviva/core/theme/app_spacing.dart';
import 'package:telaviva/core/theme/app_typography.dart';
import 'package:telaviva/core/widgets/meta_bar.dart';
import 'package:telaviva/core/widgets/net_image.dart';
import 'package:telaviva/core/widgets/state_views.dart';
import 'package:telaviva/data/models/watch_progress.dart';
import 'package:telaviva/features/watchlist/bloc/continue_watching_cubit.dart';
import 'package:telaviva/shell/view/app_footer.dart';
import 'package:telaviva/shell/view/app_shell.dart';
import 'package:telaviva/shell/view/page_padding.dart';
import 'package:go_router/go_router.dart';

class WatchHistoryPage extends StatelessWidget {
  const WatchHistoryPage({super.key});


  Future<void> _confirmClear(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Limpar histórico?'),
        content: const Text('Os títulos recentes serão removidos deste dispositivo.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Limpar histórico'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await context.read<ContinueWatchingCubit>().clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.compact;

    return BlocBuilder<ContinueWatchingCubit, ContinueWatchingState>(
      builder: (context, state) {
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: PagePadding(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(height: ShellChrome.of(context) + Insets.lg),
                    const Eyebrow('Sua atividade'),
                    const SizedBox(height: Insets.xs),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Text(
                            'Histórico',
                            style: AppTypography.displayStyle(
                              size: compact ? 34 : 46,
                            ),
                          ),
                        ),
                        if (state.entries.isNotEmpty)
                          TextButton(
                            onPressed: () => _confirmClear(context),
                            child: const Text('Limpar histórico'),
                          ),
                      ],
                    ),
                    const SizedBox(height: Insets.xs),
                    Text(
                      'Até 20 títulos abertos recentemente neste dispositivo.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: Insets.xl),
                  ],
                ),
              ),
            ),
            if (state.entries.isEmpty)
              const SliverToBoxAdapter(
                child: EmptyView(
                  icon: Icons.history_rounded,
                  eyebrow: 'Seu histórico está vazio',
                  message: 'Quando você abrir um filme ou episódio, ele aparecerá aqui para continuar depois.',
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.symmetric(
                  horizontal: PagePadding.gutterFor(MediaQuery.sizeOf(context).width),
                ),
                sliver: SliverList.separated(
                  itemCount: state.entries.length,
                  separatorBuilder: (_, _) => const SizedBox(height: Insets.sm),
                  itemBuilder: (context, index) =>
                      _HistoryTile(entry: state.entries[index]),
                ),
              ),
            const SliverAppFooter(),
          ],
        );
      },
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.entry});

  final WatchProgress entry;

  @override
  Widget build(BuildContext context) {
    final label = entry.episodeLabel == null
        ? entry.type.label
        : '${entry.type.label} · ${entry.episodeLabel}';

    return Container(
      padding: const EdgeInsets.all(Insets.sm),
      decoration: BoxDecoration(
        color: AppColors.soot,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: AppColors.ash),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(Radii.sm),
            child: SizedBox(
              width: 132,
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: NetImage(
                  url: entry.asItem.backdrop() ?? entry.asItem.poster(),
                ),
              ),
            ),
          ),
          const SizedBox(width: Insets.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  entry.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyStyle(
                    size: 14,
                    weight: 600,
                    color: AppColors.emulsion,
                  ),
                ),
                const SizedBox(height: Insets.xs),
                MetaBar(
                  size: 10,
                  color: AppColors.screenDim,
                  entries: [label, _dateLabel(entry.openedAt)],
                ),
                const SizedBox(height: Insets.xs),
                Wrap(
                  spacing: Insets.xs,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: () => context.push(entry.watchRoute),
                      icon: const Icon(Icons.play_arrow_rounded, size: 17),
                      label: const Text('Retomar'),
                    ),
                    IconButton(
                      tooltip: 'Remover do histórico',
                      visualDensity: VisualDensity.compact,
                      onPressed: () =>
                          context.read<ContinueWatchingCubit>().remove(entry),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _dateLabel(DateTime date) {
    final local = date.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    return '$day/$month';
  }
}
