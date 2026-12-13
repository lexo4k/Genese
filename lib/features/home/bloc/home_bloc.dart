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
      // Keep the primary feed authoritative, but isolate every secondary
      // rail. A single failed "upcoming" or regional request must not blank
      // the entire home screen.
      final trendingFuture = _repository.trending(page: 1);
      final secondaryFuture = Future.wait([
        _safePage(_repository.releasedMovies(page: 1)), 
        _safePage(_repository.series(SeriesFeed.popular, page: 1)), 
        _safePage(_repository.movies(MovieFeed.topRated, page: 1)), 
        _safePage(_repository.series(SeriesFeed.onTheAir, page: 1)), 
        _safePage(_repository.upcomingMovies(page: 1)), 
        _safePage(_repository.discover(MediaType.movie, page: 1, filter: latestBrazilian)), 
        _safePage(_repository.discover(MediaType.tv, page: 1, filter: latestBrazilian)), 
      ]);
      final trending = (await trendingFuture).items;
      final results = await secondaryFuture;
      final today = DateTime(now.year, now.month, now.day);
      final releasedMovies = results[0].items.where((item) {
        final date = item.releaseDate;
        return date != null && !date.isAfter(today);
      }).toList();
      final futureMovies = results[4].items.where((item) {
        final date = item.releaseDate;
        return date != null && date.isAfter(today);
      }).toList();

      MediaItem? spiderManItem;
      try {
        // Metadata-only editorial listing. No playback source or distribution
        // rights are implied by the TMDB catalogue entry.
        spiderManItem = (await _repository.detail(MediaType.movie, 969681))
            .asItem;
      } on Object {
        // Keep the home feed available if this single metadata request fails.
      }

      var partnerItems = <MediaItem>[];
      try {
        // Partner entries are shown only when the backend actually returns
        // them. A market listing or TMDB metadata is not proof of playback.
        partnerItems = await _repository
            .partnerCatalog()
            .timeout(const Duration(seconds: 8));
      } on Object {
        // Missing, slow or offline partner catalog must not break the home page.
      }
      if (emit.isDone) return;

      emit(
        state.copyWith(
          status: HomeStatus.ready,
          spotlight: trending
              .where((e) => e.backdropPath != null && e.overview.isNotEmpty)
              .take(6)
              .toList(),
          rails: [
            if (spiderManItem != null)
              HomeRail(
                title: 'Em destaque · Homem-Aranha: Um Novo Dia',
                items: [spiderManItem],
              ),
            if (partnerItems.isNotEmpty)
              HomeRail(title: 'Filmes para assistir · TelaViva', items: partnerItems),
            HomeRail(title: 'Em alta nesta semana', items: trending),
            ..._railIfAny(
              'Cinema brasileiro recente',
              results[5].items,
              seeAll: latestBrazilian.browseLocation(MediaType.movie),
            ),
            ..._railIfAny(
              'Séries brasileiras recentes',
              results[6].items,
              seeAll: latestBrazilian.browseLocation(MediaType.tv),
            ),
            HomeRail(
              title: 'Filmes já lançados',
              items: releasedMovies,
              seeAll: '/movies',
            ),
            HomeRail(
              title: 'Séries populares',
              items: results[1].items,
              seeAll: '/series',
            ),
            HomeRail(
              title: 'Filmes mais bem avaliados',
              items: results[2].items,
              seeAll: const MediaFilter(
                sort: SortOption.rated,
              ).browseLocation(MediaType.movie),
            ),
            HomeRail(title: 'No ar', items: results[3].items),
            HomeRail(
              title: 'Próximas estreias',
              items: futureMovies,
              seeAll: '/movies',
            ),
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

  static Future<MediaPage> _safePage(Future<MediaPage> request) async {
    try {
      return await request.timeout(const Duration(seconds: 12));
    } on Object {
      return const MediaPage.empty();
    }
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
