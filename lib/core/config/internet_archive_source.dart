import 'package:dio/dio.dart';
import 'package:telaviva/core/config/stream_source.dart';
import 'package:telaviva/data/models/media_type.dart';

/// Finds exact-title Internet Archive items with Public Domain Mark or CC0
/// metadata. Rights metadata is uploader supplied and must still be checked.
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
    String? seriesTitle,
  }) async {
    if (title.trim().isEmpty || type == MediaType.person) return null;

    final safeTitle = _escape(title);
    final safeSeries = seriesTitle == null ? null : _escape(seriesTitle);
    final seriesConstraint = type == MediaType.tv && safeSeries != null
        ? ' AND description:"$safeSeries"'
        : '';

    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/advancedsearch.php',
        queryParameters: {
          'q': 'mediatype:movies AND title:"$safeTitle"$seriesConstraint AND '
              '(licenseurl:*publicdomain* OR licenseurl:*zero*)',
          'fl[]': ['identifier', 'title', 'description', 'licenseurl'],
          'rows': 100,
          'sort[]': 'downloads desc',
          'page': 1,
          'output': 'json',
        },
      );
      final responseData = response.data?['response'];
      final docs = responseData is Map ? responseData['docs'] : null;
      if (docs is! List) return null;

      final wanted = _normalize(title);
      final wantedSeries = seriesTitle == null ? null : _normalize(seriesTitle);
      for (final raw in docs.whereType<Map<String, dynamic>>()) {
        final identifier = raw['identifier'] as String? ?? '';
        final candidateTitle = raw['title'] as String? ?? '';
        final description = _normalize(raw['description']?.toString() ?? '');
        final license = raw['licenseurl'];
        final licenses = license is List
            ? license.join(' ').toLowerCase()
            : (license?.toString().toLowerCase() ?? '');
        final permitted = licenses.contains('publicdomain') ||
            licenses.contains('/zero/');
        final seriesMatches = wantedSeries == null ||
            description.contains(wantedSeries);

        if (identifier.isEmpty ||
            !_matchesTitle(candidateTitle, wanted) ||
            !permitted ||
            !seriesMatches) {
          continue;
        }

        final embedUrl = 'https://archive.org/embed/$identifier';
        return StreamSource(
          id: 'internet-archive-$identifier',
          name: 'Internet Archive · domínio público',
          movieTemplate: type == MediaType.movie ? embedUrl : '',
          tvTemplate: type == MediaType.tv ? embedUrl : '',
        );
      }
    } on DioException {
      // An unavailable archive must not prevent the catalogue opening.
    } on FormatException {
      // Ignore malformed responses and retain the normal player state.
    }
    return null;
  }

  static String _escape(String value) =>
      value.trim().replaceAll(r'\\', ' ').replaceAll('"', r'\"');

  static bool _matchesTitle(String candidate, String wanted) {
    final normalized = _normalize(candidate);
    if (normalized == wanted) return true;
    // Archive uploaders often append the original release year to the title.
    return normalized.replaceFirst(RegExp(r'\s+\d{4}, '') == wanted;
  }

  static String _normalize(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
}
), '') == wanted;
  }

  static String _normalize(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
}
