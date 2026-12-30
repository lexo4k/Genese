import 'dart:async';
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
    on<HomeSupplementaryCatalogsLoaded>(_onSupplementaryCatalogsLoaded);
    on<HomeSecondaryRailsLoaded>(_onSecondaryRailsLoaded);
  }

  final TmdbRepository _repository;
  int _requestGeneration = 0;

  Future<void> _onRequested(
    HomeRequested event,
    Emitter<HomeState> emit,
  ) async {
    final requestGeneration = ++_requestGeneration;
    emit(state.copyWith(status: HomeStatus.loading));

    final now = DateTime.now();
    final latestBrazilian = MediaFilter(
      country: 'BR',
      yearFrom: now.month <= 3 ? now.year - 1 : now.year,
      yearTo: now.year,
    );

    try {
      // The trending feed is the first meaningful screen. Do not wait for
      // seven secondary TMDB rails or the optional media-origin catalogs.
      final trending = (await _repository.trending(page: 1)).items;
      if (emit.isDone) return;

      emit(
        state.copyWith(
          status: HomeStatus.ready,
          spotlight: trending
              .where((e) => e.backdropPath != null && e.overview.isNotEmpty)
              .take(6)
              .toList(),
          rails: [
            HomeRail(title: 'Em alta nesta semana', items: trending),
          ],
        ),
      );

      // Enrich the home screen in parallel after the first feed is visible.
      unawaited(_loadSecondaryRails(
        requestGeneration,
        now,
        latestBrazilian,
      ));
      unawaited(_loadSupplementaryCatalogs(requestGeneration));
    } on Object catch (error) {
      if (emit.isDone) return;
      emit(state.copyWith(
        status: HomeStatus.failure,
        error: ApiException.from(error).message,
      ));
    }
  }

  Future<void> _loadSecondaryRails(
    int requestGeneration,
    DateTime now,
    MediaFilter latestBrazilian,
  ) async {
    final results = await Future.wait<MediaPage>([
      _safePage(_repository.releasedMovies(page: 1)),
      _safePage(_repository.series(SeriesFeed.popular, page: 1)),
      _safePage(_repository.movies(MovieFeed.topRated, page: 1)),
      _safePage(_repository.series(SeriesFeed.onTheAir, page: 1)),
      _safePage(_repository.upcomingMovies(page: 1)),
      _safePage(_repository.discover(
        MediaType.movie,
        page: 1,
        filter: latestBrazilian,
      )),
      _safePage(_repository.discover(
        MediaType.tv,
        page: 1,
        filter: latestBrazilian,
      )),
    ]);

    if (isClosed || requestGeneration != _requestGeneration) return;

    final today = DateTime(now.year, now.month, now.day);
    final releasedMovies = results[0].items.where((item) {
      final date = item.releaseDate;
      return date != null && !date.isAfter(today);
    }).toList();
    final futureMovies = results[4].items.where((item) {
      final date = item.releaseDate;
      return date != null && date.isAfter(today);
    }).toList();

    final rails = <HomeRail>[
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
    ];
    add(HomeSecondaryRailsLoaded(
      requestGeneration: requestGeneration,
      rails: rails,
    ));
  }

  void _onSecondaryRailsLoaded(
    HomeSecondaryRailsLoaded event,
    Emitter<HomeState> emit,
  ) {
    if (event.requestGeneration != _requestGeneration ||
        state.status != HomeStatus.ready) {
      return;
    }
    emit(state.copyWith(rails: [...state.rails, ...event.rails]));
  }

  Future<void> _loadSupplementaryCatalogs(int requestGeneration) async {
    final catalogs = await Future.wait<List<MediaItem>>([
      _safeItems(
        () => _repository.publicDomainClassics(),
        const Duration(seconds: 9),
      ),
      _safeItems(
        () => _repository.partnerCatalog(),
        const Duration(seconds: 8),
      ),
    ]);
    if (isClosed ||
        requestGeneration != _requestGeneration ||
        (catalogs[0].isEmpty && catalogs[1].isEmpty)) {
      return;
    }
    add(HomeSupplementaryCatalogsLoaded(
      requestGeneration: requestGeneration,
      publicDomainItems: catalogs[0],
      partnerItems: catalogs[1],
    ));
  }

  void _onSupplementaryCatalogsLoaded(
    HomeSupplementaryCatalogsLoaded event,
    Emitter<HomeState> emit,
  ) {
    if (event.requestGeneration != _requestGeneration ||
        state.status != HomeStatus.ready) {
      return;
    }
    final rails = List<HomeRail>.of(state.rails);
    if (event.partnerItems.isNotEmpty) {
      rails.insert(
        0,
        HomeRail(
          title: 'Filmes para assistir · TelaViva',
          items: event.partnerItems,
        ),
      );
    }
    if (event.publicDomainItems.isNotEmpty) {
      rails.insert(
        event.partnerItems.isNotEmpty ? 1 : 0,
        HomeRail(
          title: 'Clássicos de domínio público',
          items: event.publicDomainItems,
        ),
      );
    }
    emit(state.copyWith(rails: rails));
  }

  static Future<List<MediaItem>> _safeItems(
    Future<List<MediaItem>> Function() request,
    Duration timeout,
  ) async {
    try {
      return await request().timeout(timeout);
    } on Object {
      return const [];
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
