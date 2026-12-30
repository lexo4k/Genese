import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:telaviva/data/models/media_type.dart';
import 'package:telaviva/data/repositories/tmdb_repository.dart';
import 'package:telaviva/core/network/tmdb_client.dart';
import 'package:telaviva/core/config/stream_source.dart';

class _MockTmdbClient extends Mock implements TmdbClient {}

void main() {
  late _MockTmdbClient client;
  late TmdbRepository repository;

  setUpAll(() {
    registerFallbackValue(<String, dynamic>{});
  });

  setUp(() {
    client = _MockTmdbClient();
    repository = TmdbRepository(client: client);
  });

  test('restores the three available provider embeds and excludes retired MyEmbed', () {
    final ids = StreamSources.all.map((source) => source.id).toSet();
    expect(ids, containsAll(['bingeapi', 'streambetter', 'vidrift', 'telaviva-origin']));
    expect(ids, isNot(contains('myembed')));
    final streamBetter = StreamSources.all.firstWhere((source) => source.id == 'streambetter');
    expect(streamBetter.movieUrl(550), 'https://streambetter.homes/filme/550?fonte=dublado');
  });

  test('partner playback URLs preserve the provider media format', () {
    expect(partnerPlaybackMasterFilename('mp4'), 'master.mp4');
    expect(partnerPlaybackMasterFilename('dash'), 'master.mpd');
    expect(partnerPlaybackMasterFilename('webm'), 'master.webm');
    expect(partnerPlaybackMasterFilename('hls'), 'master.m3u8');
    expect(partnerPlaybackMasterFilename(null), 'master.m3u8');
  });

  test('public-domain items are playable only when explicitly cleared', () {
    expect(
      isPubliclyPlayableCatalogEntry({
        'businessModel': 'PUBLIC_DOMAIN',
        'playableInPublicPlayer': true,
      }),
      isTrue,
    );
    expect(
      isPubliclyPlayableCatalogEntry({
        'businessModel': 'PUBLIC_DOMAIN',
        'playableInPublicPlayer': false,
      }),
      isFalse,
    );
  });

  test('partner assets use partner playback rather than the local HLS origin', () {
    expect(isFirstPartyMediaCatalogEntry({'tmdbId': 961}), isTrue);
    expect(isFirstPartyMediaCatalogEntry({
      'tmdbId': 961,
      'provider': 'public_domain_archive',
      'businessModel': 'PUBLIC_DOMAIN',
      'playableInPublicPlayer': true,
    }), isFalse);
  });

  test('first-party assets without a business model remain playable', () {
    expect(isPubliclyPlayableCatalogEntry({'tmdbId': 961}), isTrue);
  });

  test('trending feed excludes people and keeps movies and series', () async {
    when(() => client.get(
      '/trending/all/week',
      query: any(named: 'query'),
    )).thenAnswer((_) async => {
      'page': 1,
      'total_pages': 1,
      'total_results': 3,
      'results': [
        {'id': 1, 'media_type': 'movie', 'title': 'Film'},
        {'id': 2, 'media_type': 'tv', 'name': 'Series'},
        {'id': 3, 'media_type': 'person', 'name': 'Actor'},
      ],
    });

    final result = await repository.trending();

    expect(result.items.map((item) => item.id), [1, 2]);
    expect(result.items.map((item) => item.type), [
      MediaType.movie,
      MediaType.tv,
    ]);
    expect(result.totalResults, 3);
  });
}
