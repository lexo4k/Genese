import 'package:flutter_test/flutter_test.dart';
import 'package:telaviva/core/config/stream_source.dart';

void main() {
  group('StreamSource', () {
    const source = StreamSource(
      id: 'library',
      name: 'Library',
      movieTemplate: 'https://example.com/movie/{tmdbId}',
      tvTemplate: 'https://example.com/tv/{tmdbId}/{season}/{episode}',
    );

    test('rejects known promotional source names and URLs', () {
      for (final source in [
        const StreamSource(
          id: 'trailer-feed',
          name: 'Movie provider',
          movieTemplate: 'https://cdn.example/full-movie.m3u8',
          tvTemplate: '',
        ),
        const StreamSource(
          id: 'provider',
          name: 'Trailer provider',
          movieTemplate: 'https://cdn.example/full-movie.m3u8',
          tvTemplate: '',
        ),
        const StreamSource(
          id: 'provider',
          name: 'Movie provider',
          movieTemplate: 'https://cdn.example/trailer.m3u8',
          tvTemplate: '',
        ),
        const StreamSource(
          id: 'provider',
          name: 'Movie provider',
          movieTemplate: 'https://cdn.example/movie-preview.mp4',
          tvTemplate: '',
        ),
      ]) {
        expect(source.isPromotional, isTrue);
      }
      expect(source.isPromotional, isFalse);
    });

    test('fills the movie template', () {
      expect(source.movieUrl(603), 'https://example.com/movie/603');
    });

    test('fills every episode placeholder', () {
      expect(
        source.episodeUrl(1396, 2, 7),
        'https://example.com/tv/1396/2/7',
      );
    });

    test('returns null when a template is not configured', () {
      const partial = StreamSource(
        id: 'x',
        name: 'X',
        movieTemplate: '',
        tvTemplate: '',
      );
      expect(partial.movieUrl(1), isNull);
      expect(partial.episodeUrl(1, 1, 1), isNull);
    });

    test('parses from JSON', () {
      final parsed = StreamSource.fromJson(const {
        'id': 'library',
        'name': 'Library',
        'movie': 'https://example.com/movie/{tmdbId}',
        'tv': 'https://example.com/tv/{tmdbId}/{season}/{episode}',
      });
      expect(parsed, source);
    });


    test('invalid URL schemes are rejected', () {
      final parsed = StreamSource.fromJson(const {
        'id': 'invalid',
        'name': 'Invalid',
        'movie': 'javascript:alert(1)',
        'tv': 'magnet://cdn.example/video',
      });
      expect(parsed.movieTemplate, isEmpty);
      expect(parsed.tvTemplate, isEmpty);
    });

    test('accepts configured native streaming protocols', () {
      final parsed = StreamSource.fromJson(const {
        'id': 'native',
        'name': 'Native stream',
        'movie': 'rtsp://media.example/live/{tmdbId}',
        'tv': 'srt://media.example:9000/{tmdbId}/{season}/{episode}',
      });
      expect(parsed.movieUrl(42), 'rtsp://media.example/live/42');
      expect(parsed.episodeUrl(42, 2, 7), 'srt://media.example:9000/42/2/7');
    });
    test('malformed identifiers do not throw', () {
      final parsed = StreamSource.fromJson(const {
        'id': 123,
        'name': false,
        'movie': 'https://example.com/movie.m3u8',
      });
      expect(parsed.id, isEmpty);
      expect(parsed.name, isEmpty);
    });

    test('unsafe header values are discarded', () {
      final parsed = StreamSource.fromJson(const {
        'id': 'library',
        'name': 'Library',
        'movie': 'https://example.com/movie.m3u8',
        'headers': {
          'Authorization': 'Bearer safe-token',
          'X-Injected': 'bad\r\nInjected: yes',
        },
      });
      expect(parsed.headers, {'Authorization': 'Bearer safe-token'});
    });

    test('parses optional authorized HTTP headers', () {
      final parsed = StreamSource.fromJson(const {
        'id': 'library',
        'name': 'Library',
        'movie': 'https://example.com/movie/{tmdbId}',
        'headers': {
          'Authorization': 'Bearer temporary-token',
          'Referer': 'https://example.com/',
        },
      });
      expect(parsed.headers, {
        'Authorization': 'Bearer temporary-token',
        'Referer': 'https://example.com/',
      });
    });
  });

  group('StreamSources', () {

    test('includes VidRift as an optional movie and episode provider', () {
      final sources = StreamSources.all;
      final myEmbed = sources.firstWhere((item) => item.id == 'myembed');
      final vidRift = sources.firstWhere((item) => item.id == 'vidrift');

      expect(sources.indexOf(vidRift), greaterThan(sources.indexOf(myEmbed)));
      expect(
        vidRift.movieUrl(27205),
        'https://embed.vidrift.net/embed/movie/27205?brandColor=e50914&exit=1',
      );
      expect(
        vidRift.episodeUrl(1396, 2, 7),
        'https://embed.vidrift.net/embed/tv/1396/2/7?brandColor=e50914&exit=1',
      );
    });

    test('includes MyEmbed, BingeAPI, and StreamBetter movie and episode routes', () {
      final sources = StreamSources.all;
      final bingeApi = sources.firstWhere((item) => item.id == 'bingeapi');
      final myEmbed = sources.firstWhere((item) => item.id == 'myembed');
      expect(sources.indexOf(myEmbed), lessThan(sources.indexOf(bingeApi)));
      final streamBetter =
          sources.firstWhere((item) => item.id == 'streambetter');

      expect(myEmbed.movieUrl(27205), 'https://myembed.biz/filme/27205');
      expect(
        myEmbed.episodeUrl(1396, 1, 1),
        'https://myembed.biz/serie/1396/1/1',
      );
      expect(
        bingeApi.movieUrl(27205),
        'https://bingeapi.st/embed/movie/27205?color=e50914&bg=0b0b0b&sub_lang=pob&sub_os=1&right_click=0',
      );
      expect(
        bingeApi.episodeUrl(1396, 2, 7),
        'https://bingeapi.st/embed/tv/1396/2/7?color=e50914&bg=0b0b0b&sub_lang=pob&sub_os=1&right_click=0',
      );
      expect(
        streamBetter.movieUrl(350),
        'https://streambetter.me/filme/350?fonte=dublado',
      );
      expect(
        streamBetter.episodeUrl(1416, 15, 4),
        'https://streambetter.me/serie/1416/15/4?fonte=dublado',
      );
      expect(
        streamBetter.channelUrl('ESPN Brasil'),
        'https://streambetter.me/canal/espn-brasil',
      );
      expect(
        streamBetter.gameUrl('Corinthians x Internacional'),
        'https://streambetter.me/jogo/corinthians-x-internacional',
      );
      expect(
        streamBetter.eventUrl('UFC JonJones vs Poatan'),
        'https://streambetter.me/evento/ufc-jonjones-vs-poatan',
      );
    });

    test('includes the configured first-party media origin by default', () {
      expect(StreamSources.all.any((item) => item.id == 'myembed'), isTrue);
      expect(StreamSources.all.any((item) => item.id == 'bingeapi'), isTrue);
      expect(
        StreamSources.all.any((item) => item.id == 'streambetter'),
        isTrue,
      );
      expect(
        StreamSources.all.any((item) => item.id == 'telaviva-origin'),
        isTrue,
      );
    });
  });
}
