import 'package:dio/dio.dart';
import 'package:telaviva/core/config/stream_source.dart';
import 'package:telaviva/data/models/media_type.dart';

/// Discovers multiple exact-title Internet Archive items whose published
/// metadata declares Public Domain Mark or CC0. Rights metadata is uploader
/// supplied; the app keeps the rights label visible for item-level review.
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
    final all = await findAll(
      title: title,
      type: type,
      seriesTitle: seriesTitle,
    );
    return all.firstOrNull;
  }

  /// Returns up to five independently playable matches instead of silently
  /// discarding every result after the first archive item.
  static Future<List<StreamSource>> findAll({
    required String title,
    required MediaType type,
    String? seriesTitle,
    int limit = 5,
  }) async {
    if (title.trim().isEmpty || type == MediaType.person) return const [];

    final safeTitle = _escape(title);
    final sources = <StreamSource>[];
    final seen = <String>{};

    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/advancedsearch.php',
        queryParameters: {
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
      if (docs is! List) return const [];

      final wanted = _normalize(title);
      final wantedSeries =
          seriesTitle == null ? null : _normalize(seriesTitle);

      for (final raw in docs.whereType<Map<String, dynamic>>()) {
        if (sources.length >= limit) break;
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
            !seriesMatches ||
            !seen.add(identifier)) {
          continue;
        }

        final playableUrl = await _directVideoUrl(identifier) ??
            'https://archive.org/embed/$identifier';
        sources.add(StreamSource(
          id: 'internet-archive-$identifier',
          name: 'Internet Archive · ${candidateTitle.isEmpty ? identifier : candidateTitle}',
          movieTemplate: type == MediaType.movie ? playableUrl : '',
          tvTemplate: type == MediaType.tv ? playableUrl : '',
        ));
      }
    } on DioException {
      // An unavailable archive must not prevent the catalogue opening.
    } on FormatException {
      // Ignore malformed responses and retain the normal player state.
    }
    return sources;
  }

  static Future<String?> _directVideoUrl(String identifier) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/metadata/$identifier',
      );
      final files = response.data?['files'];
      if (files is! List) return null;

      final candidates = files.whereType<Map<String, dynamic>>().where((file) {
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
      }).toList();

      if (candidates.isEmpty) return null;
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
    return normalized.replaceFirst(RegExp(r'\s+\d{4}$'), '') == wanted;
  }

  static String _normalize(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
}
