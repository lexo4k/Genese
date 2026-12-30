import 'dart:async';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:telaviva/core/network/api_exception.dart';
import 'package:telaviva/data/models/media_filter.dart';
import 'package:telaviva/data/models/media_item.dart';
import 'package:telaviva/data/models/media_type.dart';
import 'package:telaviva/data/repositories/tmdb_repository.dart';
import 'package:telaviva/features/home/bloc/home_bloc.dart';
import 'package:mocktail/mocktail.dart';

class _MockTmdbRepository extends Mock implements TmdbRepository {}

void main() {
  MediaItem item(
    int id, {
    String? backdrop,
    String overview = 'Synopsis.',
    DateTime? releaseDate,
  }) =>
      MediaItem(
        id: id,
        type: MediaType.movie,
        title: 'Title $id',
        backdropPath: backdrop,
        overview: overview,
        releaseDate: releaseDate,
      );

  late TmdbRepository repository;

  setUpAll(() {
    registerFallbackValue(MovieFeed.popular);
    registerFallbackValue(SeriesFeed.popular);
    registerFallbackValue(MediaType.movie);
    registerFallbackValue(const MediaFilter());
  });

  setUp(() {
    repository = _MockTmdbRepository();
  });

  void stubAll(List<MediaItem> trending) {
    when(
      () => repository.trending(page: any(named: 'page')),
    ).thenAnswer(
      (_) async => MediaPage(items: trending, page: 1, totalPages: 1),
    );
    when(
      () => repository.releasedMovies(page: any(named: 'page')),
    ).thenAnswer((_) async {
      return MediaPage(
        items: [
          item(10, releaseDate: DateTime.now().subtract(const Duration(days: 2))),
        ],
        page: 1,
        totalPages: 1,
      );
    });
    when(
      () => repository.upcomingMovies(page: any(named: 'page')),
    ).thenAnswer((_) async {
      return MediaPage(
        items: [
          item(11, releaseDate: DateTime.now().add(const Duration(days: 30))),
        ],
        page: 1,
        totalPages: 1,
      );
    });
    when(
      () => repository.series(any(), page: any(named: 'page')),
    ).thenAnswer(
      (_) async => MediaPage(items: [item(20)], page: 1, totalPages: 1),
    );
    when(
      () => repository.movies(any(), page: any(named: 'page')),
    ).thenAnswer(
      (_) async => const MediaPage.empty(),
    );
    when(
      () => repository.partnerCatalog(),
    ).thenAnswer((_) async => <MediaItem>[]);
    when(
      () => repository.discover(
        any(),
        page: any(named: 'page'),
        filter: any(named: 'filter'),
      ),
    ).thenAnswer(
      (_) async => const MediaPage(
        items: [
          MediaItem(
            id: 30,
            type: MediaType.movie,
            title: 'Brazilian title',
            posterPath: '/p.jpg',
          ),
        ],
        page: 1,
        totalPages: 1,
      ),
    );
  }

  group('HomeBloc', () {
    test('shows the main feed before optional catalogs finish', () async {
      stubAll([item(1, backdrop: '/a.jpg')]);
      final publicDomain = Completer<List<MediaItem>>();
      final partner = Completer<List<MediaItem>>();
      final released = Completer<MediaPage>();
      when(
        () => repository.releasedMovies(page: any(named: 'page')),
      ).thenAnswer((_) => released.future);
      when(() => repository.publicDomainClassics())
          .thenAnswer((_) => publicDomain.future);
      when(() => repository.partnerCatalog())
          .thenAnswer((_) => partner.future);

      final bloc = HomeBloc(repository: repository);
      final readyFuture = bloc.stream.firstWhere(
        (state) => state.status == HomeStatus.ready,
      );
      bloc.add(const HomeRequested());

      final ready = await readyFuture.timeout(const Duration(seconds: 1));
      expect(ready.rails, hasLength(1));
      expect(ready.rails.single.title, 'Em alta nesta semana');

      final secondaryFuture = bloc.stream.firstWhere(
        (state) => state.rails.length > 1,
      );
      final supplementsFuture = bloc.stream.firstWhere(
        (state) =>
            state.rails.any((rail) =>
                rail.title == 'Clássicos de domínio público') &&
            state.rails.any((rail) =>
                rail.title == 'Filmes para assistir · TelaViva'),
      );
      released.complete(MediaPage(
        items: [item(10, releaseDate: DateTime.now())],
        page: 1,
        totalPages: 1,
      ));
      publicDomain.complete([item(51)]);
      partner.complete([item(52)]);
      await secondaryFuture.timeout(const Duration(seconds: 1));
      final updated = await supplementsFuture.timeout(
        const Duration(seconds: 1),
      );

      expect(
        updated.rails.firstWhere(
          (rail) => rail.title == 'Clássicos de domínio público',
        ).items.single.id,
        51,
      );
      expect(
        updated.rails.firstWhere(
          (rail) => rail.title == 'Filmes para assistir · TelaViva',
        ).items.single.id,
        52,
      );
      await bloc.close();
    });

    blocTest<HomeBloc, HomeState>(
      'builds every rail and picks a spotlight',
      build: () {
        stubAll([item(1, backdrop: '/a.jpg'), item(2, backdrop: '/b.jpg')]);
        return HomeBloc(repository: repository);
      },
      act: (bloc) => bloc.add(const HomeRequested()),
      wait: const Duration(milliseconds: 50),
      verify: (bloc) {
        expect(bloc.state.status, HomeStatus.ready, reason: bloc.state.error);
        expect(bloc.state.rails, hasLength(8));
        final released = bloc.state.rails.firstWhere(
          (r) => r.title == 'Filmes já lançados',
        );
        expect(released.items.map((e) => e.id), [10]);
        final upcoming = bloc.state.rails.firstWhere(
          (r) => r.title == 'Próximas estreias',
        );
        expect(upcoming.items.map((e) => e.id), [11]);
        // "See all" preserves the Brazilian region filter from the rail.
        final brazilian = bloc.state.rails.firstWhere(
          (r) => r.title == 'Cinema brasileiro recente',
        );
        expect(brazilian.seeAll, startsWith('/movies?country=BR'));
        expect(bloc.state.spotlight, hasLength(2));
        expect(bloc.state.featured?.id, 1);
      },
    );

    blocTest<HomeBloc, HomeState>(
      'keeps titles without a backdrop or synopsis out of the spotlight',
      build: () {
        stubAll([
          item(1),
          item(2, backdrop: '/b.jpg', overview: ''),
          item(3, backdrop: '/c.jpg'),
        ]);
        return HomeBloc(repository: repository);
      },
      act: (bloc) => bloc.add(const HomeRequested()),
      verify: (bloc) {
        expect(bloc.state.spotlight.map((e) => e.id), [3]);
        // The rail still shows everything trending.
        expect(bloc.state.rails.first.items, hasLength(3));
      },
    );

    blocTest<HomeBloc, HomeState>(
      'the spotlight wraps back to the first reel',
      build: () {
        stubAll([item(1, backdrop: '/a.jpg'), item(2, backdrop: '/b.jpg')]);
        return HomeBloc(repository: repository);
      },
      act: (bloc) async {
        bloc.add(const HomeRequested());
        await Future<void>.delayed(Duration.zero);
        bloc
          ..add(const HomeSpotlightAdvanced())
          ..add(const HomeSpotlightAdvanced());
      },
      verify: (bloc) => expect(bloc.state.featured?.id, 1),
    );

    blocTest<HomeBloc, HomeState>(
      'reports a reachable message when TMDB refuses the key',
      build: () {
        when(() => repository.trending(page: any(named: 'page'))).thenThrow(
          const ApiException('TMDB rejected the API key.', isRetryable: false),
        );
        when(
          () => repository.movies(any(), page: any(named: 'page')),
        ).thenAnswer((_) async => const MediaPage.empty());
        when(
          () => repository.series(any(), page: any(named: 'page')),
        ).thenAnswer((_) async => const MediaPage.empty());
        return HomeBloc(repository: repository);
      },
      act: (bloc) => bloc.add(const HomeRequested()),
      verify: (bloc) {
        expect(bloc.state.status, HomeStatus.failure);
        expect(bloc.state.error, 'TMDB rejected the API key.');
      },
    );
  });
}
