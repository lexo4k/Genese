import 'package:dio/dio.dart';
import 'package:telaviva/core/config/stream_source.dart';
import 'package:telaviva/data/models/media_type.dart';

/// Finds video files hosted by Wikimedia Commons and only accepts files whose
/// published metadata identifies them as Public Domain or CC0.
class WikimediaCommonsSource {
  WikimediaCommonsSource._();

  static final Dio _dio = Dio(
    BaseOptions(
      baseUrl: 'https://commons.wikimedia.org/w/api.php',
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 12),
      headers: const {
        'accept': 'application/json',
        'user-agent': 'TelaViva/1.0 (in-app legal video discovery)',
      },
    ),
  );

  static Future<StreamSource?> find({
    required String title,
    required MediaType type,
  }) async {
    if (title.trim().isEmpty || type == MediaType.person) return null;

    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '',
        queryParameters: {
          'action': 'query',
          'format': 'json',
          'origin': '*',
          'generator': 'search',
          'gsrnamespace': 6,
          'gsrlimit': 20,
          'gsrsearch': '"${title.trim()}"',
          'prop': 'imageinfo',
          'iiprop': 'url|mime|extmetadata',
        },
      );

      final query = response.data?['query'];
      if (query is! Map<String, dynamic>) return null;
      final rawPages = query['pages'];
      if (rawPages is! Map<String, dynamic>) return null;

      final wanted = _normalize(title);
      for (final raw in rawPages.values) {
        if (raw is! Map<String, dynamic>) continue;
        final filename = raw['title']?.toString() ?? '';
        final normalizedFilename = _normalize(
          filename
              .replaceFirst(RegExp(r'^File:', caseSensitive: false), '')
              .replaceFirst(RegExp(r'\.(mp4|webm)$', caseSensitive: false), ''),
        );
        if (!_matchesTitle(normalizedFilename, wanted)) continue;

        final imageInfo = raw['imageinfo'];
        if (imageInfo is! List ||
            imageInfo.isEmpty ||
            imageInfo.first is! Map<String, dynamic>) {
          continue;
        }
        final info = imageInfo.first as Map<String, dynamic>;
        final mime = info['mime']?.toString().toLowerCase() ?? '';
        if (mime != 'video/mp4' && mime != 'video/webm') continue;

        final metadata = info['extmetadata'];
        if (metadata is! Map<String, dynamic>) continue;
        final license = _metadataValue(metadata['LicenseShortName']).toLowerCase();
        final licenseUrl = _metadataValue(metadata['LicenseUrl']).toLowerCase();
        final isOpenLicense = license.contains('public domain') ||
            license.contains('cc0') ||
            license.contains('cc zero') ||
            licenseUrl.contains('/publicdomain/') ||
            licenseUrl.contains('/zero/');
        if (!isOpenLicense) continue;

        final url = info['url']?.toString();
        if (url == null || !url.startsWith('https://upload.wikimedia.org/')) {
          continue;
        }

        final pageId = raw['pageid']?.toString() ?? filename.hashCode.toString();
        final licenseLabel = license.isEmpty ? 'licença aberta' : license;
        return StreamSource(
          id: 'wikimedia-commons-$pageId',
          name: 'Wikimedia Commons · $licenseLabel',
          movieTemplate: type == MediaType.movie ? url : '',
          tvTemplate: type == MediaType.tv ? url : '',
        );
      }
    } on DioException {
      // Commons being unavailable must never block the catalogue.
    } on FormatException {
      // Ignore malformed metadata and retain the other sources.
    }
    return null;
  }

  static String _metadataValue(Object? value) {
    if (value is Map<String, dynamic>) {
      return value['value']?.toString() ?? '';
    }
    return value?.toString() ?? '';
  }

  static bool _matchesTitle(String candidate, String wanted) {
    if (candidate == wanted) return true;
    return candidate.replaceFirst(RegExp(r'\s+\d{4}$'), '') == wanted;
  }

  static String _normalize(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
}
