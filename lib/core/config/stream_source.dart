import 'dart:convert';

import 'package:equatable/equatable.dart';
import 'package:telaviva/core/config/app_config.dart';

/// A playback source TelaViva can hand a title off to.
///
/// Configure only licensed or self-hosted endpoints via TELAVIVA_SOURCES:
///
/// ```json
/// [
///   {
///     "id": "my-library",
///     "name": "My Library",
///     "movie": "https://example.com/movie/{tmdbId}/master.m3u8",
///     "tv": "https://example.com/tv/{tmdbId}/{season}/{episode}/master.m3u8",
///     "headers": {
///       "Authorization": "Bearer YOUR_SHORT_LIVED_TOKEN",
///       "Referer": "https://example.com/"
///     }
///   }
/// ]
/// ```
///
/// Headers are sent to the media server by the native playback engine. Avoid
/// embedding permanent secrets in a distributed client application.
class StreamSource extends Equatable {
  const StreamSource({
    required this.id,
    required this.name,
    required this.movieTemplate,
    required this.tvTemplate,
    this.headers = const {},
  });

  factory StreamSource.fromJson(Map<String, dynamic> json) {
    final rawHeaders = json['headers'];
    final headers = rawHeaders is Map
        ? rawHeaders.map(
            (key, value) => MapEntry(key.toString(), value.toString()),
          )
        : const <String, String>{};
    return StreamSource(
      id: json['id'] as String,
      name: json['name'] as String,
      movieTemplate: json['movie'] as String? ?? '',
      tvTemplate: json['tv'] as String? ?? '',
      headers: headers,
    );
  }

  final String id;
  final String name;
  final String movieTemplate;
  final String tvTemplate;
  final Map<String, String> headers;

  String? movieUrl(int tmdbId) {
    if (movieTemplate.isEmpty) return null;
    return movieTemplate.replaceAll('{tmdbId}', '$tmdbId');
  }

  String? episodeUrl(int tmdbId, int season, int episode) {
    if (tvTemplate.isEmpty) return null;
    return tvTemplate
        .replaceAll('{tmdbId}', '$tmdbId')
        .replaceAll('{season}', '$season')
        .replaceAll('{episode}', '$episode');
  }

  @override
  List<Object?> get props =>
      [id, name, movieTemplate, tvTemplate, headers];
}

/// Parses the TELAVIVA_SOURCES define once, at first use.
abstract final class StreamSources {
  static List<StreamSource>? _cache;

  static List<StreamSource> get all => _cache ??= _parse();

  static bool get isEmpty => all.isEmpty;

  static List<StreamSource> _parse() {
    final raw = AppConfig.streamSourcesJson.trim();
    if (raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(StreamSource.fromJson)
          .toList();
    } on FormatException {
      return const [];
    }
  }
}
