import 'package:dio/dio.dart';
import 'package:telaviva/core/config/stream_source.dart';
import 'package:telaviva/data/models/media_type.dart';

/// Discovers openly licensed video files indexed by Openverse.
/// Search uses localized and original title aliases; metadata language is not
/// treated as proof of the audio tracks contained in the file.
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

  static bool _matchesTitle(String candidate, Set<String> wantedTitles) {
    final normalized = _normalize(candidate);
    if (normalized.isEmpty) return false;
    final candidateWords = normalized.split(' ').where((word) => word.length > 1).toSet();
    return wantedTitles.any((wanted) {
      if (normalized == wanted || normalized.startsWith('$wanted ')) return true;
      final wantedWords = wanted.split(' ').where((word) => word.length > 1).toSet();
      if (wantedWords.length < 2) return false;
      return wantedWords.every(candidateWords.contains);
    });
  }

  static Future<List<StreamSource>> findAll({
    required String title,
    required MediaType type,
    List<String> alternateTitles = const [],
    int limit = 5,
  }) async {
    if (title.trim().isEmpty || limit < 1) return const [];
    final titles = <String>{
      title.trim(),
      ...alternateTitles.map((value) => value.trim()).where((value) => value.isNotEmpty),
    }.where((value) => value.isNotEmpty).take(4).toList(growable: false);
    final wantedTitles = titles.map(_normalize).where((value) => value.isNotEmpty).toSet();
    final sources = <StreamSource>[];
    final seen = <String>{};

    for (final queryTitle in titles) {
      if (sources.length >= limit) break;
      try {
        final response = await _dio.get<Map<String, dynamic>>(
          '/videos/',
          queryParameters: {
            'q': queryTitle,
            'page_size': limit.clamp(1, 20),
            'page': 1,
          },
        );
        final results = response.data?['results'];
        if (results is! List) continue;
        for (final raw in results.whereType<Map<String, dynamic>>()) {
          if (sources.length >= limit) break;
          final name = raw['title']?.toString().trim() ?? '';
          if (!_matchesTitle(name, wantedTitles)) continue;
          final license = (raw['license']?.toString() ?? '').toLowerCase();
          if (!const {'cc0', 'by', 'by-sa', 'pdm'}.contains(license)) continue;
          final url = raw['url']?.toString() ?? '';
          final uri = Uri.tryParse(url);
          final path = uri?.path.toLowerCase() ?? '';
          if (uri?.scheme != 'https' ||
              !const ['.mp4', '.webm', '.mov', '.m4v', '.ogv'].any(path.endsWith) ||
              !seen.add(url)) {
            continue;
          }
          final id = raw['id']?.toString() ?? url.hashCode.toString();
          final attribution = raw['creator']?.toString().trim() ?? '';
          sources.add(StreamSource(
            id: 'openverse-video-$id',
            name: 'Openverse · ${name.isEmpty ? 'Vídeo aberto' : name}'
                '${attribution.isEmpty ? '' : ' · $attribution'} · Licença $license',
            movieTemplate: type == MediaType.movie ? url : '',
            tvTemplate: type == MediaType.tv ? url : '',
          ));
        }
      } on DioException {
        continue;
      } on FormatException {
        continue;
      }
    }
    return sources;
  }
}
