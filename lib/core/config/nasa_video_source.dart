import 'package:dio/dio.dart';
import 'package:telaviva/core/config/stream_source.dart';
import 'package:telaviva/data/models/media_type.dart';

/// Discovers exact-title videos in NASA's public Image and Video Library.
/// NASA media can include third-party material, so this adapter only surfaces
/// exact-title video assets and keeps attribution metadata in the source name.
class NasaVideoSource {
  NasaVideoSource._();

  static final Dio _dio = Dio(
    BaseOptions(
      baseUrl: 'https://images-api.nasa.gov',
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 12),
      headers: const {
        'accept': 'application/json',
        'user-agent': 'TelaViva/1.0 (NASA public media discovery)',
      },
    ),
  );

  static Future<StreamSource?> find({
    required String title,
    required MediaType type,
  }) async {
    final requestedTitle = _normalize(title);
    if (requestedTitle.isEmpty || type != MediaType.movie) return null;

    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/search',
        queryParameters: {
          'q': title.trim(),
          'media_type': 'video',
          'page': 1,
          'page_size': 30,
        },
      );
      final collection = response.data?['collection'];
      if (collection is! Map<String, dynamic>) return null;
      final items = collection['items'];
      if (items is! List) return null;

      for (final raw in items.whereType<Map<String, dynamic>>()) {
        final data = raw['data'];
        if (data is! List || data.isEmpty || data.first is! Map) continue;
        final metadata = Map<String, dynamic>.from(data.first as Map);
        final candidateTitle = metadata['title']?.toString() ?? '';
        if (_normalize(candidateTitle) != requestedTitle) continue;

        final nasaId = metadata['nasa_id']?.toString() ?? '';
        if (nasaId.isEmpty) continue;
        final asset = await _dio.get<Map<String, dynamic>>(
          '/asset/${Uri.encodeComponent(nasaId)}',
        );
        final assetCollection = asset.data?['collection'];
        if (assetCollection is! Map<String, dynamic>) continue;
        final files = assetCollection['items'];
        if (files is! List) continue;

        final urls = files
            .whereType<Map<String, dynamic>>()
            .map((entry) => entry['href']?.toString() ?? '')
            .where((url) {
              final uri = Uri.tryParse(url);
              final path = uri?.path.toLowerCase() ?? '';
              return uri?.scheme == 'https' &&
                  (path.endsWith('.mp4') || path.endsWith('.mov'));
            })
            .toList(growable: false);
        if (urls.isEmpty) continue;
        urls.sort((a, b) {
          final aMp4 = Uri.parse(a).path.toLowerCase().endsWith('.mp4');
          final bMp4 = Uri.parse(b).path.toLowerCase().endsWith('.mp4');
          return (aMp4 ? 0 : 1).compareTo(bMp4 ? 0 : 1);
        });

        final center = metadata['center']?.toString().trim() ?? '';
        final creator = metadata['secondary_creator']?.toString().trim() ?? '';
        final attribution = [
          if (center.isNotEmpty) center,
          if (creator.isNotEmpty) creator,
        ].join(' · ');
        return StreamSource(
          id: 'nasa-video-${Uri.encodeComponent(nasaId)}',
          name: 'NASA Image and Video Library'
              '${attribution.isEmpty ? '' : ' · $attribution'}',
          movieTemplate: urls.first,
          tvTemplate: '',
        );
      }
    } on DioException {
      // NASA's public archive is optional; other sources remain available.
    } on FormatException {
      // Ignore malformed upstream metadata.
    }
    return null;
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
