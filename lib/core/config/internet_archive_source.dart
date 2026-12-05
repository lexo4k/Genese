import 'package:dio/dio.dart';
import 'package:telaviva/core/config/stream_source.dart';
import 'package:telaviva/core/config/open_rights_license_policy.dart';
import 'package:telaviva/data/models/media_type.dart';

/// Discovers exact-title Internet Archive video items whose published
/// metadata declares the canonical CC0 1.0 license URL. This includes individual TV
/// episodes; an episode is never reused as an entire series. Rights metadata
/// is uploader supplied and remains subject to item-level review.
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
    final all = await findAll(title: title, type: type);
    return all.firstOrNull;
  }

  /// Returns up to five independently playable matches. HTML embed pages are
  /// deliberately not returned as media sources: the native player needs a
  /// real media file URL, not an archive web page.
  static Future<List<StreamSource>> findAll({
    required String title,
    required MediaType type,
    int limit = 5,
  }) async {
    if (title.trim().isEmpty || limit < 1) return const [];

    final safeTitle = _escape(title);
    final sources = <StreamSource>[];
    final seen = <String>{};

    final wanted = _normalize(title);
    // Archive metadata is inconsistent, so try an exact phrase and then
    // an all-words fallback. Every result is still title- and rights-checked.
    final words = wanted.split(' ').where((word) => word.length > 1).toList();
    final queries = <String>[
      'mediatype:movies AND title:"$safeTitle" AND '
          '(licenseurl:*publicdomain* OR licenseurl:*zero*)',
      if (words.length > 1)
        'mediatype:movies AND ' +
            words.map((word) => 'title:$word').join(' AND ') +
            ' AND (licenseurl:*publicdomain* OR licenseurl:*zero*)',
    ];

    for (final query in queries) {
      if (sources.length >= limit) break;
      try {
        final response = await _dio.get<Map<String, dynamic>>(
          '/advancedsearch.php',
          queryParameters: {
            'q': query,
            'fl[]': ['identifier', 'title', 'licenseurl'],
            'rows': 100,
            'sort[]': 'downloads desc',
            'page': 1,
            'output': 'json',
          },
        );
        final responseData = response.data?['response'];
        final docs = responseData is Map ? responseData['docs'] : null;
        if (docs is! List) continue;

        for (final raw in docs.whereType<Map<String, dynamic>>()) {
          if (sources.length >= limit) break;
          final identifier = raw['identifier'] as String? ?? '';
          final candidateTitle = raw['title'] as String? ?? '';
          final license = raw['licenseurl'];
          final permitted =
              OpenRightsLicensePolicy.isPublicDomainOrCc0(license);
          if (identifier.isEmpty ||
              !_matchesTitle(candidateTitle, wanted) ||
              isPromotionalAsset(candidateTitle) ||
              !permitted ||
              !seen.add(identifier)) {
            continue;
          }

          // Resolve a real media file, never an HTML item/embed page.
          final playableUrl = await _directVideoUrl(identifier);
          if (playableUrl == null) continue;

          sources.add(StreamSource(
            id: 'internet-archive-$identifier',
            name: 'Internet Archive · ' +
                (candidateTitle.isEmpty ? identifier : candidateTitle),
            movieTemplate: type == MediaType.movie ? playableUrl : '',
            tvTemplate: type == MediaType.tv ? playableUrl : '',
          ));
        }
      } on DioException {
        // Try the next query if this request is rate-limited or unavailable.
        continue;
      } on FormatException {
        continue;
      }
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
        final isVideoFile = const [
          '.mp4', '.m4v', '.webm', '.ogv', '.mov', '.mkv', '.avi', '.mpeg', '.mpg',
        ].any(name.endsWith);
        return isVideoFile &&
            !isPromotionalAsset(name) &&
            !isPromotionalAsset(format) &&
            !name.contains('thumb') &&
            !format.contains('thumbnail');
      }).toList();

      if (candidates.isEmpty) return null;
      // Prefer formats with broad browser support before considering size.
      // On Android, MediaKit can still decode the other formats when needed.
      int preference(Map<String, dynamic> file) {
        final name = file['name']?.toString().toLowerCase() ?? '';
        if (name.endsWith('.mp4') || name.endsWith('.m4v')) return 0;
        if (name.endsWith('.webm')) return 1;
        if (name.endsWith('.mov') || name.endsWith('.ogv')) return 2;
        return 3;
      }

      candidates.sort((a, b) {
        final byFormat = preference(a).compareTo(preference(b));
        if (byFormat != 0) return byFormat;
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

  /// Reject promotional material so the feature film or full episode
  /// remains the only kind of asset offered by this adapter.
  static bool isPromotionalAsset(String value) => RegExp(
        r'(?:^|[\\s._-])(trailer|teaser|promo|promotional|featurette|behind[ _-]?the[ _-]?scenes|interview|clip|preview|sample|excerpt)(?:$|[\\s._-])',
        caseSensitive: false,
      ).hasMatch(value);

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
