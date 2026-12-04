import 'package:dio/dio.dart';
import 'package:telaviva/data/models/media_type.dart';
import 'package:telaviva/core/config/stream_source.dart';

/// Finds a title-matched Internet Archive copy whose indexed license is
/// explicitly Public Domain Mark or CC0. This is intentionally conservative:
/// no fuzzy title matching and no unlicensed streaming aggregators.
class InternetArchiveSource {
  InternetArchiveSource._();

  static final Dio _dio = Dio(
    BaseOptions(
      baseUrl: 'https://archive.org',
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 12),
      headers: const {'accept': 'application/json'},
    ),
  );

  static Future<StreamSource?> find({
    required String title,
    required MediaType type,
  }) async {
    // Archive.org's public movie collection is not a reliable episode index.
    if (type != MediaType.movie || title.trim().isEmpty) return null;

    final safeTitle = title.trim().replaceAll(r'\\', ' ').replaceAll('"', r'\"');
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/advancedsearch.php',
        queryParameters: {
          'q': 'mediatype:movies AND title:"$safeTitle" AND '
              '(licenseurl:*publicdomain* OR licenseurl:*zero*)',
          'fl[]': ['identifier', 'title', 'licenseurl'],
          'rows': 12,
          'page': 1,
          'output': 'json',
        },
      );
      final docs = response.data?['response'] is Map
          ? (response.data!['response'] as Map)['docs']
          : null;
      if (docs is! List) return null;

      final wanted = _normalize(title);
      for (final raw in docs.whereType<Map<String, dynamic>>()) {
        final identifier = raw['identifier'] as String? ?? '';
        final candidateTitle = raw['title'] as String? ?? '';
        final license = raw['licenseurl'];
        final licenses = license is List
            ? license.join(' ').toLowerCase()
            : (license?.toString().toLowerCase() ?? '');
        final normalizedLicense = licenses;
        final permitted = normalizedLicense.contains('publicdomain') ||
            normalizedLicense.contains('/zero/');
        if (identifier.isEmpty ||
            _normalize(candidateTitle) != wanted ||
            !permitted) {
          continue;
        }

        return StreamSource(
          id: 'internet-archive-$identifier',
          name: 'Internet Archive · domínio público',
          movieTemplate: 'https://archive.org/embed/$identifier',
          tvTemplate: '',
        );
      }
    } on DioException {
      // An unavailable public archive must not prevent the catalogue opening.
    } on FormatException {
      // Ignore malformed search responses and retain the normal player state.
    }
    return null;
  }

  static String _normalize(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
}
