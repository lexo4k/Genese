import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:telaviva/core/network/api_exception.dart';
import 'package:telaviva/data/models/media_filter.dart';
import 'package:telaviva/data/models/media_item.dart';
import 'package:telaviva/data/models/media_type.dart';
import 'package:telaviva/data/repositories/tmdb_repository.dart';

part 'home_event.dart';
part 'home_state.dart';

class HomeBloc extends Bloc<HomeEvent, HomeState> {
  HomeBloc({required this._repository}) : super(const HomeState()) {
    on<HomeRequested>(_onRequested);
    on<HomeSpotlightAdvanced>(_onSpotlightAdvanced);
  }

  final TmdbRepository _repository;

  Future<void> _onRequested(
    HomeRequested event,
    Emitter<HomeState> emit,
  ) async {
    emit(state.copyWith(status: HomeStatus.loading));

    // Recent Brazilian films and series, in every language. The remaining
    // discovery rails keep the global catalogue available.
    final now = DateTime.now();
    final latestBrazilian = MediaFilter(
      country: 'BR',
      // Early in the year the current year alone is too thin to fill a row.
      yearFrom: now.month <= 3 ? now.year - 1 : now.year,
      yearTo: now.year,
    );

    try {
      // One round trip per rail, all in flight together.
      final results = await Future.wait([
        _repository.trending(),
        _repository.movies(MovieFeed.nowPlaying),
        _repository.series(SeriesFeed.popular),
        _repository.movies(MovieFeed.topRated),
        _repository.series(SeriesFeed.onTheAir),
        _repository.movies(MovieFeed.upcoming),
        _repository.discover(MediaType.movie, filter: latestBrazilian),
        _repository.discover(MediaType.tv, filter: latestBrazilian),
      ]);

      var partnerItems = <MediaItem>[];
      try {
        // Partner entries are shown only when the backend actually returns
        // them. A market listing or TMDB metadata is not proof of playback.
        partnerItems = await _repository.partnerCatalog();
      } on Object {
        // Missing or offline partner catalog must not break the home page.
      }
      if (emit.isDone) return;
      final trending = results[0].items;

      emit(
        state.copyWith(
          status: HomeStatus.ready,
          spotlight: trending
              .where((e) => e.backdropPath != null && e.overview.isNotEmpty)
              .take(6)
              .toList(),
          rails: [
            if (partnerItems.isNotEmpty)
              HomeRail(title: 'Filmes para assistir · TelaViva', items: partnerItems),
            HomeRail(title: 'Em alta nesta semana', items: trending),
            ..._railIfAny(
              'Cinema brasileiro recente',
              results[6].items,
              seeAll: latestBrazilian.browseLocation(MediaType.movie),
            ),
            ..._railIfAny(
              'Séries brasileiras recentes',
              results[7].items,
              seeAll: latestBrazilian.browseLocation(MediaType.tv),
            ),
            HomeRail(
              title: 'Em cartaz nos cinemas',
              items: results[1].items,
              seeAll: '/movies',
            ),
            HomeRail(
              title: 'Séries populares',
              items: results[2].items,
              seeAll: '/series',
            ),
            HomeRail(
              title: 'Filmes mais bem avaliados',
              items: results[3].items,
              seeAll: const MediaFilter(
                sort: SortOption.rated,
              ).browseLocation(MediaType.movie),
            ),
            HomeRail(title: 'No ar', items: results[4].items),
            HomeRail(title: 'Em breve', items: results[5].items),
          ],
        ),
      );
    } on Object catch (error) {
      if (emit.isDone) return;
      emit(state.copyWith(status: HomeStatus.failure, error: ApiException.from(error).message));
    }
  }

  void _onSpotlightAdvanced(
    HomeSpotlightAdvanced event,
    Emitter<HomeState> emit,
  ) {
    if (state.spotlight.isEmpty) return;
    emit(state.copyWith(spotlightIndex: state.spotlightIndex + 1));
  }

  // Fresh regional releases often have no artwork yet; a row of blank cards
  // reads as broken.
  static List<HomeRail> _railIfAny(
    String title,
    List<MediaItem> items, {
    String? seeAll,
  }) {
    final withPosters = items.where((e) => e.posterPath != null).toList();
    return withPosters.isEmpty
        ? const []
        : [HomeRail(title: title, items: withPosters, seeAll: seeAll)];
  }
}
