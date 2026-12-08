import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:telaviva/core/theme/app_spacing.dart';
import 'package:telaviva/core/theme/app_typography.dart';
import 'package:telaviva/core/widgets/media_grid.dart';
import 'package:telaviva/core/widgets/meta_bar.dart';
import 'package:telaviva/core/widgets/state_views.dart';
import 'package:telaviva/data/models/media_type.dart';
import 'package:telaviva/features/watchlist/bloc/watchlist_cubit.dart';
import 'package:telaviva/shell/view/app_footer.dart';
import 'package:telaviva/shell/view/app_shell.dart';
import 'package:telaviva/shell/view/page_padding.dart';
import 'package:go_router/go_router.dart';

enum _ListFilter { all, movies, series }

class WatchlistPage extends StatefulWidget {
  const WatchlistPage({super.key});

  @override
  State<WatchlistPage> createState() => _WatchlistPageState();
}

class _WatchlistPageState extends State<WatchlistPage> {
  _ListFilter _filter = _ListFilter.all;


  Future<void> _confirmClear(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Limpar sua lista?'),
        content: const Text('Todos os filmes e séries salvos serão removidos deste dispositivo.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Limpar lista'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await context.read<WatchlistCubit>().clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCompact = MediaQuery.sizeOf(context).width < Breakpoints.compact;

    return BlocBuilder<WatchlistCubit, WatchlistState>(
      builder: (context, state) {
        final movies = state.items
            .where((item) => item.type == MediaType.movie)
            .toList(growable: false);
        final series = state.items
            .where((item) => item.type == MediaType.tv)
            .toList(growable: false);
        final visibleItems = switch (_filter) {
          _ListFilter.all => state.items,
          _ListFilter.movies => movies,
          _ListFilter.series => series,
        };

        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: PagePadding(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(height: ShellChrome.of(context) + Insets.lg),
                    const Eyebrow('Salvo neste dispositivo'),
                    const SizedBox(height: Insets.xs),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Text(
                            'Minha lista',
                            style: AppTypography.displayStyle(
                              size: isCompact ? 34 : 46,
                            ),
                          ),
                        ),
                        if (state.items.isNotEmpty)
                          TextButton(
                            onPressed: () => _confirmClear(context),
                            child: const Text('Limpar lista'),
                          ),
                      ],
                    ),
                    const SizedBox(height: Insets.xs),
                    Text(
                      '${state.items.length} títulos salvos',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: Insets.lg),
                    if (state.items.isNotEmpty)
                      Wrap(
                        spacing: Insets.sm,
                        runSpacing: Insets.sm,
                        children: [
                          _FilterChip(
                            label: 'Tudo',
                            count: state.items.length,
                            selected: _filter == _ListFilter.all,
                            onSelected: () => setState(() => _filter = _ListFilter.all),
                          ),
                          _FilterChip(
                            label: 'Filmes',
                            count: movies.length,
                            selected: _filter == _ListFilter.movies,
                            onSelected: () => setState(() => _filter = _ListFilter.movies),
                          ),
                          _FilterChip(
                            label: 'Séries',
                            count: series.length,
                            selected: _filter == _ListFilter.series,
                            onSelected: () => setState(() => _filter = _ListFilter.series),
                          ),
                        ],
                      ),
                    const SizedBox(height: Insets.xl),
                  ],
                ),
              ),
            ),
            if (state.items.isEmpty)
              SliverToBoxAdapter(
                child: EmptyView(
                  icon: Icons.bookmark_border_rounded,
                  eyebrow: 'Sua lista está vazia',
                  message:
                      'Salve um título em qualquer lugar do TelaViva e ele aparecerá '
                      'aqui. A lista fica salva neste navegador — sem conta, '
                      'sem servidor.',
                  action: FilledButton(
                    onPressed: () => context.go('/'),
                    child: const Text('Explorar títulos'),
                  ),
                ),
              )
            else if (visibleItems.isEmpty)
              SliverToBoxAdapter(
                child: EmptyView(
                  compact: true,
                  icon: _filter == _ListFilter.movies
                      ? Icons.movie_outlined
                      : Icons.tv_rounded,
                  eyebrow: _filter == _ListFilter.movies
                      ? 'Nenhum filme salvo'
                      : 'Nenhuma série salva',
                  message: 'Os títulos dessa categoria aparecerão aqui quando você os salvar.',
                  action: TextButton(
                    onPressed: () => setState(() => _filter = _ListFilter.all),
                    child: const Text('Ver todos os títulos'),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.symmetric(
                  horizontal: PagePadding.gutterFor(
                    MediaQuery.sizeOf(context).width,
                  ),
                ),
                sliver: MediaGridSliver(
                  items: visibleItems,
                  onSelect: (item) =>
                      context.push('/title/${item.type.wire}/${item.id}'),
                ),
              ),
            const SliverAppFooter(),
          ],
        );
      },
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text('$label  $count'),
      selected: selected,
      onSelected: (_) => onSelected(),
      showCheckmark: false,
      selectedColor: Theme.of(context).colorScheme.primaryContainer,
      side: BorderSide(
        color: selected
            ? Theme.of(context).colorScheme.primary
            : Theme.of(context).dividerColor,
      ),
    );
  }
}
