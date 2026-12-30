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
    test('uses the first-party TelaViva media origin by default', () {
      final sources = StreamSources.all;
      final origin = sources.where((item) => item.id == 'telaviva-origin');

      expect(origin, hasLength(1));
      expect(origin.single.name, 'TelaViva · Catálogo próprio');
      expect(
        origin.single.movieUrl(550),
        'https://telaviva-media-source.onrender.com/v1/public/movie/550/master.m3u8',
      );
      expect(
        origin.single.episodeUrl(1396, 1, 1),
        'https://telaviva-media-source.onrender.com/v1/public/tv/1396/1/1/master.m3u8',
      );
    });

    test('restores MyEmbed first with the original movie and series routes', () {
      final sources = StreamSources.all;
      final myEmbed = sources.first;

      expect(myEmbed.id, 'myembed');
      expect(myEmbed.name, 'MyEmbed');
      expect(myEmbed.movieUrl(550), 'https://myembed.shop/filme/550');
      expect(myEmbed.episodeUrl(1396, 2, 7),
          'https://myembed.shop/serie/1396/2/7');
      expect(myEmbed.isProviderEmbed, isTrue);
      expect(sources.any((item) => item.id == 'telaviva-origin'), isTrue);
    });

    test('does not silently enable other third-party embeds', () {
      final ids = StreamSources.all.map((item) => item.id).toSet();

      expect(ids, contains('myembed'));
      expect(ids.intersection({'bingeapi', 'streambetter', 'vidrift'}), isEmpty);
    });
  });
}
