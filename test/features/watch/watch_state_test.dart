import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:telaviva/core/config/stream_source.dart';
import 'package:telaviva/data/models/media_detail.dart';
import 'package:telaviva/data/models/media_type.dart';
import 'package:telaviva/data/repositories/tmdb_repository.dart';
import 'package:telaviva/features/watch/bloc/watch_cubit.dart';

class _MockTmdbRepository extends Mock implements TmdbRepository {}

void main() {
  setUpAll(() {
    registerFallbackValue(MediaType.movie);
  });

  const library = StreamSource(
    id: 'library',
    name: 'Library',
    movieTemplate: 'https://example.com/movie/{tmdbId}',
    tvTemplate: 'https://example.com/tv/{tmdbId}/{season}/{episode}',
  );

  MediaDetail detail({
    MediaType type = MediaType.movie,
    bool withTrailer = true,
  }) => MediaDetail.fromJson({
    'id': 603,
    if (type == MediaType.movie) 'title': 'The Matrix' else 'name': 'Series',
    'videos': {
      'results': [
        if (withTrailer)
          {
            'key': 'xyz',
            'name': 'Trailer',
            'site': 'YouTube',
            'type': 'Trailer',
            'official': true,
          },
      ],
    },
  }, type: type);

  test('waits for a valid direct source and selects it when discovered', () async {
    final repository = _MockTmdbRepository();
    final discovery = Completer<List<StreamSource>>();
    when(() => repository.detail(MediaType.movie, 603))
        .thenAnswer((_) async => detail());
    when(() => repository.hasPlayableFirstPartyAsset(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => false);
    when(() => repository.partnerPlaybackSources(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => const []);
    when(() => repository.streamBetterAudioSources(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => const []);

    final cubit = WatchCubit(
      repository: repository,
      type: MediaType.movie,
      id: 603,
      sourceDiscovery: (_, __, ___) => discovery.future,
    );

    await cubit.load();
    expect(cubit.state.activeSource, isNull);

    discovery.complete(const [library]);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(cubit.state.sources.map((source) => source.id), contains('library'));
    expect(cubit.state.sources.map((source) => source.id), contains('myembed'));
    expect(cubit.state.sources.where((source) => source.id == 'myembed').single.movieTemplate,
        'https://myembed.biz/filme/{tmdbId}');
    expect(cubit.state.activeSource?.id, 'library');
    await cubit.close();
  });

  test('never activates a retired provider returned by dynamic discovery', () async {
    final repository = _MockTmdbRepository();
    const retired = StreamSource(
      id: 'myembed',
      name: 'Retired embed',
      movieTemplate: 'https://myembed.shop/filme/{tmdbId}',
      tvTemplate: '',
    );
    when(() => repository.detail(MediaType.movie, 603))
        .thenAnswer((_) async => detail());
    when(() => repository.hasPlayableFirstPartyAsset(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => false);
    when(() => repository.partnerPlaybackSources(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => const []);
    when(() => repository.streamBetterAudioSources(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => const []);

    final cubit = WatchCubit(
      repository: repository,
      type: MediaType.movie,
      id: 603,
      sourceDiscovery: (_, __, ___) async => const [retired, library],
    );

    await cubit.load();
    await Future<void>.delayed(const Duration(milliseconds: 20));

    // The retired .shop discovery result must not replace the permanent .biz fallback.
    final fallback = cubit.state.sources.where((source) => source.id == 'myembed').single;
    expect(fallback.movieTemplate, 'https://myembed.biz/filme/{tmdbId}');
    expect(cubit.state.activeSource?.id, 'library');
    await cubit.close();
  });

  test('does not replace a manually selected partner source while discovery is pending', () async {
    final repository = _MockTmdbRepository();
    final discovery = Completer<List<StreamSource>>();
    const partner = StreamSource(
      id: 'partner-authorized',
      name: 'Authorized partner',
      movieTemplate: 'https://media.example/movie/master.m3u8',
      tvTemplate: '',
    );
    when(() => repository.detail(MediaType.movie, 603))
        .thenAnswer((_) async => detail());
    when(() => repository.hasPlayableFirstPartyAsset(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => false);
    when(() => repository.partnerPlaybackSources(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => const [partner]);
    when(() => repository.streamBetterAudioSources(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => const []);

    final cubit = WatchCubit(
      repository: repository,
      type: MediaType.movie,
      id: 603,
      sourceDiscovery: (_, __, ___) => discovery.future,
    );

    await cubit.load();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(cubit.state.activeSource?.id, 'partner-authorized');

    cubit.selectSource(cubit.state.sources.indexWhere(
      (source) => source.id == 'partner-authorized',
    ));
    discovery.complete(const [library]);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(cubit.state.activeSource?.id, 'partner-authorized');
    await cubit.close();
  });

  test('does not replace a healthy partner source when late discovery returns another source', () async {
    final repository = _MockTmdbRepository();
    final discovery = Completer<List<StreamSource>>();
    const partner = StreamSource(
      id: 'partner-already-playing',
      name: 'Current partner',
      movieTemplate: 'https://media.example/current/master.m3u8',
      tvTemplate: '',
    );
    when(() => repository.detail(MediaType.movie, 603))
        .thenAnswer((_) async => detail());
    when(() => repository.hasPlayableFirstPartyAsset(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => false);
    when(() => repository.partnerPlaybackSources(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => const [partner]);
    when(() => repository.streamBetterAudioSources(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => const []);

    final cubit = WatchCubit(
      repository: repository,
      type: MediaType.movie,
      id: 603,
      sourceDiscovery: (_, __, ___) => discovery.future,
    );

    await cubit.load();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(cubit.state.activeSource?.id, 'partner-already-playing');

    discovery.complete(const [library]);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(cubit.state.activeSource?.id, 'partner-already-playing');
    expect(cubit.state.sources.map((source) => source.id), contains('library'));
    await cubit.close();
  });

  test('does not launch an unverified embed while first-party availability is pending', () async {
    final repository = _MockTmdbRepository();
    final originCheck = Completer<bool>();
    when(() => repository.detail(MediaType.movie, 603))
        .thenAnswer((_) async => detail());
    when(() => repository.hasPlayableFirstPartyAsset(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) => originCheck.future);
    when(() => repository.partnerPlaybackSources(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => const []);
    when(() => repository.streamBetterAudioSources(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => const []);

    final cubit = WatchCubit(
      repository: repository,
      type: MediaType.movie,
      id: 603,
      discoverExternalSources: false,
    );

    await cubit.load();

    expect(cubit.state.status, WatchStatus.ready);
    expect(cubit.state.activeSource, isNull);

    originCheck.complete(false);
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.activeSource, isNull);
    await cubit.close();
  });

  test('preserves a manually selected player when the TelaViva origin is inserted', () async {
    final repository = _MockTmdbRepository();
    final originCheck = Completer<bool>();
    when(() => repository.detail(MediaType.movie, 603))
        .thenAnswer((_) async => detail());
    when(() => repository.hasPlayableFirstPartyAsset(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) => originCheck.future);
    const partner = StreamSource(
      id: 'partner-authorized-asset',
      name: 'Licensed partner',
      movieTemplate: 'https://media.example/asset/master.m3u8',
      tvTemplate: '',
    );
    when(() => repository.partnerPlaybackSources(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => const [partner]);
    when(() => repository.streamBetterAudioSources(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => const []);

    final cubit = WatchCubit(
      repository: repository,
      type: MediaType.movie,
      id: 603,
      discoverExternalSources: false,
    );
    await cubit.load();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(cubit.state.activeSource?.id, 'partner-authorized-asset');

    cubit.selectSource(cubit.state.sources.indexWhere(
      (source) => source.id == 'partner-authorized-asset',
    ));
    expect(cubit.state.activeSource?.id, 'partner-authorized-asset');

    originCheck.complete(true);
    await Future<void>.delayed(Duration.zero);

    expect(cubit.state.sources.first.id, 'telaviva-origin');
    expect(cubit.state.activeSource?.id, 'partner-authorized-asset');
    await cubit.close();
  });

  test('keeps the selected authorized partner source when the verified origin arrives later', () async {
    final repository = _MockTmdbRepository();
    when(() => repository.detail(MediaType.movie, 603))
        .thenAnswer((_) async => detail());
    when(() => repository.hasPlayableFirstPartyAsset(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => true);
    const partner = StreamSource(
      id: 'partner-vip-play-asset-1',
      name: 'VIP Play',
      movieTemplate: 'https://media.example/sources/asset-1/master.m3u8',
      tvTemplate: '',
    );
    when(() => repository.partnerPlaybackSources(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => const [partner]);
    when(() => repository.streamBetterAudioSources(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => const []);

    final cubit = WatchCubit(
      repository: repository,
      type: MediaType.movie,
      id: 603,
      discoverExternalSources: false,
    );
    await cubit.load();
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(cubit.state.sources.map((source) => source.id),
        contains('partner-vip-play-asset-1'));
    expect(cubit.state.activeSource?.id, 'partner-vip-play-asset-1');
    expect(cubit.state.sources.first.id, 'telaviva-origin');
    await cubit.close();
  });

  test('keeps the verified first-party source available when partner discovery fails', () async {
    final repository = _MockTmdbRepository();
    when(() => repository.detail(MediaType.movie, 603))
        .thenAnswer((_) async => detail());
    when(() => repository.hasPlayableFirstPartyAsset(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => true);
    when(() => repository.partnerPlaybackSources(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenThrow(Exception('Partner feed unavailable'));
    when(() => repository.streamBetterAudioSources(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => const []);

    final cubit = WatchCubit(
      repository: repository,
      type: MediaType.movie,
      id: 603,
      discoverExternalSources: false,
    );

    await cubit.load();
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(cubit.state.activeSource?.id, 'telaviva-origin');
    expect(cubit.state.sources.first.id, 'telaviva-origin');
    await cubit.close();
  });

  test('selects an authorized partner source when no local asset exists', () async {
    final repository = _MockTmdbRepository();
    when(() => repository.detail(MediaType.movie, 603))
        .thenAnswer((_) async => detail());
    when(() => repository.hasPlayableFirstPartyAsset(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => false);
    const partner = StreamSource(
      id: 'partner-sofa-dgtl-asset-2',
      name: 'SOFA DGTL',
      movieTemplate: 'https://media.example/sources/asset-2/master.m3u8',
      tvTemplate: '',
    );
    when(() => repository.partnerPlaybackSources(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => const [partner]);
    when(() => repository.streamBetterAudioSources(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => const []);

    final cubit = WatchCubit(
      repository: repository,
      type: MediaType.movie,
      id: 603,
      discoverExternalSources: false,
    );
    await cubit.load();
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(cubit.state.activeSource?.id, 'partner-sofa-dgtl-asset-2');
    expect(cubit.state.sources.any((source) => source.id == 'telaviva-origin'), isFalse);
    await cubit.close();
  });

  test('prefers StreamBetter dubbed audio when a licensed PT-BR version exists', () async {
    final repository = _MockTmdbRepository();
    when(() => repository.detail(MediaType.movie, 603))
        .thenAnswer((_) async => detail());
    when(() => repository.hasPlayableFirstPartyAsset(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => false);
    when(() => repository.partnerPlaybackSources(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => const []);
    const dubbed = StreamSource(
      id: 'streambetter-audio-dublado',
      name: 'StreamBetter · Dublado',
      movieTemplate: 'https://cdn.example/temporary-dub.mp4?token=secret',
      tvTemplate: '',
    );
    when(() => repository.streamBetterAudioSources(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => const [dubbed]);

    final cubit = WatchCubit(
      repository: repository,
      type: MediaType.movie,
      id: 603,
      discoverExternalSources: false,
    );
    await cubit.load();
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(cubit.state.activeSource?.id, 'streambetter-audio-dublado');
    expect(cubit.state.playbackUrl, contains('temporary-dub.mp4'));
    await cubit.close();
  });

  test('selects the remembered TelaViva origin when its asset is verified', () async {
    final repository = _MockTmdbRepository();
    final originCheck = Completer<bool>();
    when(() => repository.detail(MediaType.movie, 603))
        .thenAnswer((_) async => detail());
    when(() => repository.hasPlayableFirstPartyAsset(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) => originCheck.future);
    when(() => repository.partnerPlaybackSources(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => const []);
    when(() => repository.streamBetterAudioSources(
          type: MediaType.movie,
          tmdbId: 603,
          season: null,
          episode: null,
        )).thenAnswer((_) async => const []);

    final cubit = WatchCubit(
      repository: repository,
      type: MediaType.movie,
      id: 603,
      preferredSourceId: 'telaviva-origin',
      discoverExternalSources: false,
    );

    await cubit.load();
    // No unverified third-party embed is launched while the origin is checked.
    expect(cubit.state.activeSource, isNull);

    originCheck.complete(true);
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.activeSource?.id, 'telaviva-origin');

    await cubit.close();
  });

  group('WatchState playback selection', () {
    test('plays the configured source when one is available', () {
      final state = WatchState(
        detail: detail(),
        sources: const [library],
      );

      expect(state.kind, PlaybackKind.source);
      expect(state.playbackUrl, 'https://example.com/movie/603');
    });

    test('marks playback exhausted after every source fails', () {
      final state = WatchState(
        detail: detail(),
        sources: const [library],
        sourcesExhausted: true,
      );

      expect(state.kind, PlaybackKind.nothing);
      expect(state.playbackUrl, isNull);
      expect(state.sourcesExhausted, isTrue);
    });

    test('asking to watch never silently substitutes the trailer', () {
      // The regression this guards: with no source configured, "Watch" used
      // to quietly play the trailer, which reads as the feature failing to
      // start rather than as a missing configuration.
      final state = WatchState(detail: detail(), sources: const []);

      expect(state.kind, PlaybackKind.nothing);
      expect(state.playbackUrl, isNull);
      expect(state.hasNoSourceConfigured, isTrue);
      expect(state.hasTrailer, isTrue);
    });

    test('asking for the trailer plays the trailer', () {
      final state = WatchState(
        detail: detail(),
        sources: const [library],
        requestedKind: PlaybackKind.trailer,
      );

      expect(state.kind, PlaybackKind.trailer);
      expect(state.playbackUrl, contains('/embed/xyz'));
    });

    test('the trailer stays reachable while a source is configured', () {
      final watching = WatchState(detail: detail(), sources: const [library]);
      expect(watching.kind, PlaybackKind.source);
      expect(watching.hasTrailer, isTrue);
    });

    test('reports nothing when a trailer is asked for and none exists', () {
      final state = WatchState(
        detail: detail(withTrailer: false),
        sources: const [],
        requestedKind: PlaybackKind.trailer,
      );

      expect(state.kind, PlaybackKind.nothing);
      expect(state.playbackUrl, isNull);
    });

    test('a series builds a season and episode URL', () {
      final state = WatchState(
        detail: detail(type: MediaType.tv),
        sources: const [library],
        season: 2,
        episode: 7,
      );

      expect(state.playbackUrl, 'https://example.com/tv/603/2/7');
      expect(state.episodeLabel, 'S02 · E07');
    });

    test('a series defaults to the first episode', () {
      final state = WatchState(
        detail: detail(type: MediaType.tv),
        sources: const [library],
      );

      expect(state.playbackUrl, 'https://example.com/tv/603/1/1');
    });
  });
}
