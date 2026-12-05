import 'package:dio/dio.dart';
import 'package:telaviva/core/config/stream_source.dart';
import 'package:telaviva/data/models/media_type.dart';

/// Discovers openly licensed video files indexed by Openverse.
/// Openverse is a discovery index; each result is checked for a reusable
/// license and a direct HTTPS video URL before it reaches the player.
class OpenverseVideoSource {
  OpenverseVideoSource._();

  static final Dio _dio = Dio(
    BaseOptions(
      baseUrl: 'https://api.openverse.org/v1',
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 12),
      headers: const {'accept': 'application/json'},
    ),
  );

  static Future<List<StreamSource>> findAll({
    required String title,
    required MediaType type,
    int limit = 5,
  }) async {
    if (title.trim().isEmpty || limit < 1) return const [];
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/videos/',
        queryParameters: {
          'q': title.trim(),
          'page_size': limit.clamp(1, 20),
          'page': 1,
        },
      );
      final results = response.data?['results'];
      if (results is! List) return const [];
      final sources = <StreamSource>[];
      final seen = <String>{};
      for (final raw in results.whereType<Map<String, dynamic>>()) {
        final license = (raw['license']?.toString() ?? '').toLowerCase();
        if (!const {'cc0', 'by', 'by-sa', 'pdm'}.contains(license)) continue;
        final url = raw['url']?.toString() ?? '';
        final uri = Uri.tryParse(url);
        final path = uri?.path.toLowerCase() ?? '';
        if (uri?.scheme != 'https' ||
            !const ['.mp4', '.webm', '.mov', '.m4v', '.ogv']
                .any(path.endsWith) ||
            !seen.add(url)) {
          continue;
        }
        final id = raw['id']?.toString() ?? url.hashCode.toString();
        final name = raw['title']?.toString().trim() ?? '';
        final attribution = raw['creator']?.toString().trim() ?? '';
        sources.add(StreamSource(
          id: 'openverse-video-$id',
          name: 'Openverse · ${name.isEmpty ? 'Vídeo aberto' : name}'
              '${attribution.isEmpty ? '' : ' · $attribution'} · Licença $license',
          movieTemplate: type == MediaType.movie ? url : '',
          tvTemplate: type == MediaType.tv ? url : '',
        ));
        if (sources.length >= limit) break;
      }
      return sources;
    } on DioException {
      return const [];
    } on FormatException {
      return const [];
    }
  }
}
