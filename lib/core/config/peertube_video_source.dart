import 'package:dio/dio.dart';
import 'package:telaviva/core/config/stream_source.dart';
import 'package:telaviva/data/models/media_type.dart';

/// Searches public PeerTube instances for openly licensed, exact-title videos.
/// Instances are independent and may be temporarily unavailable; failures
/// are isolated so one server cannot block other playback sources.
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
    final withoutYear = normalized.replaceFirst(RegExp(r'\\s+\\(?(?:19|20)\\d{2}\\)?
    required String title,
    required MediaType type,
    List<String> alternateTitles = const [],
    int limit = 5,
  }) async {
    final searchTitles = <String>{
      title.trim(),
      ...alternateTitles.map((value) => value.trim()).where((value) => value.isNotEmpty),
    }.where((value) => value.isNotEmpty).take(4).toList(growable: false);
    final wanted = searchTitles.map(_normalize).toSet();
    if (wanted.isEmpty || limit < 1) return const [];
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 8),
      headers: const {'accept': 'application/json'},
    ));
    final sources = <StreamSource>[];
    final seen = <String>{};
    for (final instance in _instances) {
      if (sources.length >= limit) break;
      for (final searchTitle in searchTitles) {
        if (sources.length >= limit) break;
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
          final license = raw['licence'] is Map
              ? (raw['licence'] as Map)['id']
              : raw['licence'];
          // PeerTube: 1=CC BY, 2=CC BY-SA, 7=CC0/Public Domain.
          if (license is! num || !const [1, 2, 7].contains(license.toInt())) {
            continue;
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
              if (candidate.startsWith('https://')) {
                playback = candidate;
                break;
              }
            }
          }
          if (playback == null || !seen.add(playback)) continue;
          final uuid = raw['uuid']?.toString() ?? playback.hashCode.toString();
          final account = raw['account'] is Map
              ? (raw['account'] as Map)['displayName']?.toString() ?? ''
              : '';
          sources.add(StreamSource(
            id: 'peertube-$uuid',
            name: 'PeerTube · ${raw['name'] ?? title}'
                '${account.isEmpty ? '' : ' · $account'}',
            movieTemplate: type == MediaType.movie ? playback : '',
            tvTemplate: type == MediaType.tv ? playback : '',
          ));
          if (sources.length >= limit) break;
        }
        } on DioException {
          continue;
        } on FormatException {
          continue;
        }
      }
    }
    dio.close();
    return sources;
  }
}
), '');
    return wantedTitles.any((wanted) {
      if (normalized == wanted || withoutYear == wanted) return true;
      // PeerTube titles commonly append release years, quality tags or
      // episode descriptors. Accept a requested alias as a complete prefix,
      // but never a loose substring match (which causes unrelated results).
      if (normalized.startsWith('$wanted ')) {
        final suffix = normalized.substring(wanted.length + 1);
        return suffix.isNotEmpty;
      }
      return false;
    });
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
    final wanted = searchTitles.map(_normalize).toSet();
    if (wanted.isEmpty || limit < 1) return const [];
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 8),
      headers: const {'accept': 'application/json'},
    ));
    final sources = <StreamSource>[];
    final seen = <String>{};
    for (final instance in _instances) {
      if (sources.length >= limit) break;
      for (final searchTitle in searchTitles) {
        if (sources.length >= limit) break;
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
            if (!wanted.contains(_normalize(raw['name']?.toString() ?? ''))) continue;
          final license = raw['licence'] is Map
              ? (raw['licence'] as Map)['id']
              : raw['licence'];
          // PeerTube: 1=CC BY, 2=CC BY-SA, 7=CC0/Public Domain.
          if (license is! num || !const [1, 2, 7].contains(license.toInt())) {
            continue;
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
              if (candidate.startsWith('https://')) {
                playback = candidate;
                break;
              }
            }
          }
          if (playback == null || !seen.add(playback)) continue;
          final uuid = raw['uuid']?.toString() ?? playback.hashCode.toString();
          final account = raw['account'] is Map
              ? (raw['account'] as Map)['displayName']?.toString() ?? ''
              : '';
          sources.add(StreamSource(
            id: 'peertube-$uuid',
            name: 'PeerTube · ${raw['name'] ?? title}'
                '${account.isEmpty ? '' : ' · $account'}',
            movieTemplate: type == MediaType.movie ? playback : '',
            tvTemplate: type == MediaType.tv ? playback : '',
          ));
          if (sources.length >= limit) break;
        }
        } on DioException {
          continue;
        } on FormatException {
          continue;
        }
      }
    }
    dio.close();
    return sources;
  }
}
