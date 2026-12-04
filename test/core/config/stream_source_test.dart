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
        'tv': 'file:///private/video.mp4',
      });
      expect(parsed.movieTemplate, isEmpty);
      expect(parsed.tvTemplate, isEmpty);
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
          'X-Injected': 'bad\\r\\nInjected: yes',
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
    test('a build with no TELAVIVA_SOURCES define ships no sources', () {
      // The default build must never carry a playback source it was not
      // explicitly given.
      expect(StreamSources.all, isEmpty);
      expect(StreamSources.isEmpty, isTrue);
    });
  });
}
