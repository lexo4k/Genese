import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:telaviva/core/theme/app_spacing.dart';
import 'package:telaviva/core/theme/app_typography.dart';
import 'package:telaviva/core/widgets/media_grid.dart';
import 'package:telaviva/core/widgets/meta_bar.dart';
import 'package:telaviva/core/widgets/state_views.dart';
import 'package:telaviva/features/watchlist/bloc/watchlist_cubit.dart';
import 'package:telaviva/shell/view/app_footer.dart';
import 'package:telaviva/shell/view/app_shell.dart';
import 'package:telaviva/shell/view/page_padding.dart';
import 'package:go_router/go_router.dart';

class WatchlistPage extends StatelessWidget {
  const WatchlistPage({super.key});

  @override
  Widget build(BuildContext context) {
    final isCompact = MediaQuery.sizeOf(context).width < Breakpoints.compact;

    return BlocBuilder<WatchlistCubit, WatchlistState>(
      builder: (context, state) {
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: PagePadding(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: ShellChrome.of(context) + Insets.lg,
                    ),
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
                            onPressed: () =>
                                context.read<WatchlistCubit>().clear(),
                            child: const Text('Limpar lista'),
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
            else
              SliverPadding(
                padding: EdgeInsets.symmetric(
                  horizontal: PagePadding.gutterFor(
                    MediaQuery.sizeOf(context).width,
                  ),
                ),
                sliver: MediaGridSliver(
                  items: state.items,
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
