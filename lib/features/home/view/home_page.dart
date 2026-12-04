import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:telaviva/core/theme/app_spacing.dart';
import 'package:telaviva/core/widgets/media_row.dart';
import 'package:telaviva/core/widgets/state_views.dart';
import 'package:telaviva/data/models/media_item.dart';
import 'package:telaviva/data/repositories/tmdb_repository.dart';
import 'package:telaviva/features/home/bloc/home_bloc.dart';
import 'package:telaviva/features/home/widgets/hero_billboard.dart';
import 'package:telaviva/features/home/widgets/recommended_row.dart';
import 'package:telaviva/features/home/widgets/top_ten_row.dart';
import 'package:telaviva/features/home/widgets/upcoming_row.dart';
import 'package:telaviva/features/watchlist/bloc/watchlist_cubit.dart';
import 'package:telaviva/features/watchlist/widgets/continue_watching_row.dart';
import 'package:telaviva/shell/view/app_footer.dart';
import 'package:telaviva/shell/view/page_padding.dart';
import 'package:go_router/go_router.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) =>
          HomeBloc(repository: context.read<TmdbRepository>())
            ..add(const HomeRequested()),
      child: const HomeView(),
    );
  }
}

class HomeView extends StatelessWidget {
  const HomeView({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<HomeBloc, HomeState>(
      builder: (context, state) {
        if (state.status == HomeStatus.failure) {
          return ErrorView(
            message: state.error ?? 'O TelaViva não conseguiu acessar o catálogo.',
            onRetry: () => context.read<HomeBloc>().add(const HomeRequested()),
          );
        }

        final featured = state.featured;
        final isLoading =
            state.status == HomeStatus.loading ||
            state.status == HomeStatus.initial;

        return CustomScrollView(
          slivers: [
            if (featured != null)
              SliverToBoxAdapter(
                child: _Spotlight(item: featured, state: state),
              )
            else
              const SliverToBoxAdapter(child: SizedBox(height: Insets.xl)),
            // ContinueWatchingRow pads itself when it has entries and shrinks
            // to nothing when it doesn't, so it needs no wrapper here — a
            // wrapper would leave an empty band that pushes the first row down.
            const SliverToBoxAdapter(child: ContinueWatchingRow()),
            SliverToBoxAdapter(
              child: PagePadding(
                child: Padding(
                  padding: const EdgeInsets.only(top: Insets.md),
                  child: Wrap(
                    spacing: Insets.sm,
                    runSpacing: Insets.sm,
                    children: [
                      FilledButton.icon(
                        onPressed: () => context.push('/free'),
                        icon: const Icon(Icons.play_circle_outline_rounded),
                        label: const Text('Assistir grátis'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => context.push('/live'),
                        icon: const Icon(Icons.sports_soccer_rounded),
                        label: const Text('Esporte ao vivo'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SliverToBoxAdapter(child: TopTenRow()),
            const SliverToBoxAdapter(child: UpcomingRow()),
            const SliverToBoxAdapter(child: RecommendedRow()),
            const SliverToBoxAdapter(child: TopTenRow.netflix()),
            const SliverToBoxAdapter(child: TopTenRow.primeVideo()),
            SliverPadding(
              padding: const EdgeInsets.only(top: Insets.xl),
              sliver: SliverList.separated(
                itemCount: isLoading ? 3 : state.rails.length,
                separatorBuilder: (_, _) => const SizedBox(height: Insets.xxl),
                itemBuilder: (context, index) {
                  final rail = isLoading ? null : state.rails[index];
                  return PagePadding(
                    child: MediaRow(
                      title: rail?.title ?? 'Carregando',
                      items: rail?.items ?? const [],
                      isLoading: isLoading,
                      onSeeAll: rail?.seeAll == null
                          ? null
                          : () => context.push(rail!.seeAll!),
                      onSelect: (item) => _openTitle(context, item),
                    ),
                  );
                },
              ),
            ),
            const SliverAppFooter(),
          ],
        );
      },
    );
  }
}

class _Spotlight extends StatelessWidget {
  const _Spotlight({required this.item, required this.state});

  final MediaItem item;
  final HomeState state;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<WatchlistCubit, WatchlistState>(
      builder: (context, watchlist) => HeroBillboard(
        item: item,
        reelNumber: (state.spotlightIndex % state.spotlight.length) + 1,
        reelCount: state.spotlight.length,
        isSaved: watchlist.contains(item),
        onToggleSave: () => context.read<WatchlistCubit>().toggle(item),
        onAdvance: () =>
            context.read<HomeBloc>().add(const HomeSpotlightAdvanced()),
        onWatch: () => context.push('/watch/${item.type.wire}/${item.id}'),
        onTrailer: () =>
            context.push('/watch/${item.type.wire}/${item.id}?trailer=1'),
        onDetails: () => _openTitle(context, item),
      ),
    );
  }
}

void _openTitle(BuildContext context, MediaItem item) {
  unawaited(context.push('/title/${item.type.wire}/${item.id}'));
}
