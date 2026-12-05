import 'package:dio/dio.dart';
import 'package:telaviva/core/config/stream_source.dart';
import 'package:telaviva/core/config/open_rights_license_policy.dart';
import 'package:telaviva/data/models/media_type.dart';

/// Discovers National Screening Room media only when its item record exposes
/// an explicit CC0 or Public Domain Mark declaration. The marker is a candidate
/// rights signal, not proof of worldwide commercial clearance. Item-level chain
/// of title and Brazilian territorial rights still require review.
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

        final licenseUrls = _extractHttpsUrls(item['rights_advisory']);
        if (!OpenRightsLicensePolicy.isPublicDomainOrCc0(licenseUrls)) {
          continue;
        }

        final mediaUrl = _findVideoUrl(data['resources']);
        if (mediaUrl == null) continue;

        final id = item['id']?.toString() ?? itemUrl;
        final stableId = Uri.encodeComponent(id.split('/').where((s) => s.isNotEmpty).last);
        return StreamSource(
          id: 'loc-national-screening-room-$stableId',
          name: 'Biblioteca do Congresso · CC0 1.0 declarado',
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

  static List<String> _extractHttpsUrls(Object? value) {
    final text = value is List ? value.join(' ') : value?.toString() ?? '';
    return RegExp(r'https://[^\s<>]+')
        .allMatches(text)
        .map((match) => match.group(0)!)
        .toList(growable: false);
  }

  static String _normalize(String value) {
    var normalized = value.toLowerCase();
    const replacements = {
      'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a',
      'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
      'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i',
      'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o',
      'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u',
      'ç': 'c', 'ñ': 'n',
    };
    for (final entry in replacements.entries) {
      normalized = normalized.replaceAll(entry.key, entry.value);
    }
    return normalized.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
  }
}
