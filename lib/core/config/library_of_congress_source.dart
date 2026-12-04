import 'package:dio/dio.dart';
import 'package:telaviva/core/config/stream_source.dart';
import 'package:telaviva/data/models/media_type.dart';

/// Discovers National Screening Room films only when the Library of Congress
/// item record explicitly states that no known restrictions apply. The LOC
/// warns that rights must be assessed per item, so uncertain records are
/// deliberately rejected.
class LibraryOfCongressSource {
  LibraryOfCongressSource._();

  static final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 12),
      headers: const {'accept': 'application/json'},
    ),
  );

  static Future<StreamSource?> find({
    required String title,
    required MediaType type,
  }) async {
    if (title.trim().isEmpty || type != MediaType.movie) return null;

    try {
      final search = await _dio.get<Map<String, dynamic>>(
        'https://www.loc.gov/collections/national-screening-room/',
        queryParameters: {
          'fo': 'json',
          'q': title.trim(),
          'c': 8,
        },
      );
      final rawResults = search.data?['results'];
      if (rawResults is! List) return null;

      final wanted = _normalize(title);
      for (final raw in rawResults.whereType<Map<String, dynamic>>()) {
        final rawItemUrl = raw['id']?.toString() ?? raw['url']?.toString();
        if (rawItemUrl == null) continue;
        final parsedItemUrl = Uri.tryParse(rawItemUrl);
        if (parsedItemUrl == null || parsedItemUrl.host != 'www.loc.gov') {
          continue;
        }
        final itemUrl = Uri.https('www.loc.gov', parsedItemUrl.path).toString();

        final itemResponse = await _dio.get<Map<String, dynamic>>(
          itemUrl,
          queryParameters: const {'fo': 'json'},
        );
        final data = itemResponse.data;
        if (data == null) continue;

        final item = data['item'];
        if (item is! Map<String, dynamic>) continue;
        final itemTitle = item['title']?.toString() ?? '';
        if (_normalize(itemTitle) != wanted) continue;
        if (item['access_restricted'] == true) continue;

        final rights = _asText(item['rights_advisory']).toLowerCase();
        final rightsAreClear = rights.contains('no known restrictions') ||
            rights.contains('public domain') ||
            rights.contains('free to use and reuse');
        if (!rightsAreClear) continue;

        final mediaUrl = _findVideoUrl(data['resources']);
        if (mediaUrl == null) continue;

        final id = item['id']?.toString() ?? itemUrl;
        final stableId = Uri.encodeComponent(id.split('/').where((s) => s.isNotEmpty).last);
        return StreamSource(
          id: 'loc-national-screening-room-$stableId',
          name: 'Biblioteca do Congresso · Divisão de Cinema e Som · sem restrições conhecidas',
          movieTemplate: mediaUrl,
          tvTemplate: '',
        );
      }
    } on DioException {
      // A temporary LOC outage must not block the rest of the catalogue.
    } on FormatException {
      // Ignore malformed records.
    }
    return null;
  }

  static String? _findVideoUrl(Object? resources) {
    if (resources is! List) return null;
    for (final resource in resources.whereType<Map<String, dynamic>>()) {
      final files = resource['files'];
      if (files is List) {
        for (final entry in files) {
          final candidates = entry is List ? entry : [entry];
          for (final candidate in candidates) {
            if (candidate is! Map<String, dynamic>) continue;
            final mime = (candidate['mimetype'] ?? candidate['mimeType'])
                ?.toString()
                .toLowerCase() ?? '';
            final url = (candidate['url'] ?? candidate['download'])
                ?.toString();
            if (mime.startsWith('video/') &&
                url != null &&
                url.startsWith('https://')) {
              return url;
            }
          }
        }
      }
      for (final key in ['video_stream', 'video']) {
        final url = resource[key]?.toString();
        if (url != null && url.startsWith('https://')) return url;
      }
    }
    return null;
  }

  static String _asText(Object? value) {
    if (value is List) return value.join(' ');
    return value?.toString() ?? '';
  }

  static String _normalize(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
}
