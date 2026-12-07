import 'package:dio/dio.dart';
import 'package:telaviva/core/config/stream_source.dart';
import 'package:telaviva/data/models/media_type.dart';

/// Searches independent public PeerTube instances for openly licensed videos.
/// Instances are queried concurrently so a slow community server cannot delay
/// every other source. Only CC BY, CC BY-SA and CC0/Public Domain entries pass.
class PeerTubeVideoSource {
  PeerTubeVideoSource._();

  static const _instances = [
    'https://peertube.tv',
    'https://tilvids.com',
    'https://framatube.org',
    'https://tube.tchncs.de',
    'https://video.blender.org',
  ];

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
    final withoutYear = normalized.replaceFirst(
      RegExp(r'\s+\(?((?:19|20)\d{2})\)?$'),
      '',
    );
    return wantedTitles.any((wanted) {
      if (normalized == wanted || withoutYear == wanted) return true;
      return normalized.startsWith('$wanted ');
    });
  }

  static StreamSource? _sourceFrom(
    Map<String, dynamic> raw,
    String fallbackTitle,
    MediaType type,
  ) {
    final license = raw['licence'] is Map
        ? (raw['licence'] as Map)['id']
        : raw['licence'];
    // PeerTube: 1=CC BY, 2=CC BY-SA, 7=CC0/Public Domain.
    if (license is! num || !const [1, 2, 7].contains(license.toInt())) {
      return null;
    }

    final playlists = raw['streamingPlaylists'];
    final files = raw['files'];
    String? playback;
    if (playlists is List) {
      for (final playlist in playlists.whereType<Map<String, dynamic>>()) {
        final candidate = playlist['playlistUrl']?.toString() ?? '';
        if (candidate.startsWith('https://') &&
            candidate.toLowerCase().contains('.m3u8')) {
          playback = candidate;
          break;
        }
      }
    }
    if (playback == null && files is List) {
      for (final file in files.whereType<Map<String, dynamic>>()) {
        final candidate = file['fileUrl']?.toString() ?? '';
        final uri = Uri.tryParse(candidate);
        if (uri != null &&
            uri.scheme == 'https' &&
            const ['.mp4', '.webm', '.m4v', '.ogv']
                .any(uri.path.toLowerCase().endsWith)) {
          playback = candidate;
          break;
        }
      }
    }
    if (playback == null) return null;

    final uuid = raw['uuid']?.toString() ?? playback;
    final account = raw['account'] is Map
        ? (raw['account'] as Map)['displayName']?.toString() ?? ''
        : '';
    final name = raw['name']?.toString() ?? fallbackTitle;
    return StreamSource(
      id: 'peertube-$uuid',
      name: 'PeerTube · $name${account.isEmpty ? '' : ' · $account'}',
      movieTemplate: type == MediaType.movie ? playback : '',
      tvTemplate: type == MediaType.tv ? playback : '',
    );
  }

  static Future<List<StreamSource>> findAll({
    required String title,
    required MediaType type,
    List<String> alternateTitles = const [],
    int limit = 5,
  }) async {
    final searchTitles = <String>{
      title.trim(),
      ...alternateTitles.map((value) => value.trim()).where((value) => value.isNotEmpty),
    }.where((value) => value.isNotEmpty).take(4).toList(growable: false);
    if (searchTitles.isEmpty || limit < 1) return const [];
    final wanted = searchTitles.map(_normalize).where((value) => value.isNotEmpty).toSet();
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 8),
      headers: const {'accept': 'application/json'},
    ));

    try {
      // Each instance is independent: query all in parallel, then merge in
      // stable instance order. A down instance no longer blocks the rest.
      final batches = await Future.wait(_instances.map((instance) async {
        final found = <StreamSource>[];
        for (final searchTitle in searchTitles) {
          try {
            final response = await dio.get<Map<String, dynamic>>(
              '$instance/api/v1/search/videos',
              queryParameters: {
                'search': searchTitle,
                'count': 10,
                'sort': '-match',
                'nsfw': 'false',
              },
            );
            final videos = response.data?['data'];
            if (videos is! List) continue;
            for (final raw in videos.whereType<Map<String, dynamic>>()) {
              if (!_matchesTitle(raw['name']?.toString() ?? '', wanted)) continue;
              final source = _sourceFrom(raw, searchTitle, type);
              if (source != null) found.add(source);
            }
          } on DioException {
            continue;
          } on FormatException {
            continue;
          }
          if (found.length >= limit) break;
        }
        return found;
      }));

      final unique = <String, StreamSource>{};
      for (final batch in batches) {
        for (final source in batch) {
          unique.putIfAbsent(source.id, () => source);
          if (unique.length >= limit) return unique.values.toList(growable: false);
        }
      }
      return unique.values.toList(growable: false);
    } finally {
      dio.close(force: true);
    }
  }
}
