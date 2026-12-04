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

    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/advancedsearch.php',
        queryParameters: {
          // Internet Archive stores many episodic works as movie records.
          // Search both title and description so an episode can be found when
          // the item title is the series name and the episode title is in its
          // description.
          'q': 'mediatype:movies AND (title:"$safeTitle" OR '
              'description:"$safeTitle") AND '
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
        final titleMatches = _matchesTitle(candidateTitle, wanted) ||
            description.contains(wanted);
        final normalizedCandidate = _normalize(candidateTitle);
        final seriesMatches = wantedSeries == null ||
            description.contains(wantedSeries) ||
            normalizedCandidate.contains(wantedSeries);

        if (identifier.isEmpty ||
            !titleMatches ||
            !permitted ||
            !seriesMatches) {
          continue;
        }

        // Prefer a directly playable MP4 so the TelaViva player controls the
        // video instead of nesting the Archive website's entire player UI.
        // Fall back to the official Archive embed when no compatible file is
        // available for this item.
        final playableUrl = await _directVideoUrl(identifier) ??
            'https://archive.org/embed/$identifier';
        return StreamSource(
          id: 'internet-archive-$identifier',
          name: 'Internet Archive · domínio público',
          movieTemplate: type == MediaType.movie ? playableUrl : '',
          tvTemplate: type == MediaType.tv ? playableUrl : '',
        );
      }
    } on DioException {
      // An unavailable archive must not prevent the catalogue opening.
    } on FormatException {
      // Ignore malformed responses and retain the normal player state.
    }
    return null;
  }

  /// Resolves a browser-playable MP4 from the item's public metadata.
  /// The Archive embed remains the fallback for other supported formats.
  static Future<String?> _directVideoUrl(String identifier) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/metadata/$identifier',
      );
      final files = response.data?['files'];
      if (files is! List) return null;

      final candidates = files
          .whereType<Map<String, dynamic>>()
          .where((file) {
            final name = file['name']?.toString().toLowerCase() ?? '';
            final format = file['format']?.toString().toLowerCase() ?? '';
            return name.endsWith('.mp4') &&
                !name.contains('sample') &&
                !name.contains('preview') &&
                !name.contains('thumb') &&
                (format.contains('mpeg4') ||
                    format.contains('mpeg-4') ||
                    format.contains('h.264') ||
                    format.contains('h264') ||
                    format.contains('mp4'));
          })
          .toList();
      if (candidates.isEmpty) return null;

      // Prefer the largest non-preview MP4; this usually represents the
      // complete feature rather than a low-resolution sample rendition.
      candidates.sort((a, b) {
        final aSize = int.tryParse(a['size']?.toString() ?? '') ?? 0;
        final bSize = int.tryParse(b['size']?.toString() ?? '') ?? 0;
        return bSize.compareTo(aSize);
      });
      final filename = candidates.first['name']?.toString();
      if (filename == null || filename.isEmpty) return null;
      return Uri.https('archive.org', '/download/$identifier/$filename')
          .toString();
    } on DioException {
      return null;
    } on FormatException {
      return null;
    }
  }

  static String _escape(String value) =>
      value.trim().replaceAll(r'\\', ' ').replaceAll('"', r'\"');

  static bool _matchesTitle(String candidate, String wanted) {
    final normalized = _normalize(candidate);
    if (normalized == wanted) return true;
    // Archive uploaders often append the original release year to the title.
    return normalized.replaceFirst(RegExp(r'\s+\d{4}$'), '') == wanted;
  }

  static String _normalize(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
}
