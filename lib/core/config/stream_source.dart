import 'dart:convert';

import 'package:equatable/equatable.dart';
import 'package:telaviva/core/config/app_config.dart';

/// A playback source TelaViva can hand a title off to.
///
/// Configure only licensed or self-hosted endpoints via TELAVIVA_SOURCES.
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
    final headers = <String, String>{};
    if (rawHeaders is Map) {
      for (final entry in rawHeaders.entries) {
        final key = entry.key.toString().trim();
        final value = entry.value;
        if (key.isNotEmpty &&
            value is String &&
            !value.contains('\r') &&
            !value.contains('\n')) {
          headers[key] = value;
        }
      }
    }
    return StreamSource(
      id: (json['id'] is String ? json['id'] as String : '').trim(),
      name: (json['name'] is String ? json['name'] as String : '').trim(),
      movieTemplate: _validTemplate(json['movie']),
      tvTemplate: _validTemplate(json['tv']),
      headers: Map.unmodifiable(headers),
    );
  }

  final String id;
  final String name;
  final String movieTemplate;
  final String tvTemplate;
  final Map<String, String> headers;

  String? movieUrl(int tmdbId) {
    if (movieTemplate.isEmpty) return null;
    return movieTemplate
        .replaceAll('{id}', tmdbId.toString())
        .replaceAll('{tmdbId}', tmdbId.toString());
  }

  String? episodeUrl(int tmdbId, int season, int episode) {
    if (tvTemplate.isEmpty) return null;
    return tvTemplate
        .replaceAll('{id}', tmdbId.toString())
        .replaceAll('{tmdbId}', tmdbId.toString())
        .replaceAll('{season}', season.toString())
        .replaceAll('{episode}', episode.toString());
  }

  /// A promotional URL is never a valid full-film/episode source.
  bool get isPromotional {
    final value = '$id $name $movieTemplate $tvTemplate';
    return RegExp(
      r'(?:^|[\s._/?=&-])(trailer|teaser|promo|promotional|featurette|preview|sample|clip)(?:$|[\s._/?&#=-])',
      caseSensitive: false,
    ).hasMatch(value);
  }

  @override
  List<Object?> get props => [id, name, movieTemplate, tvTemplate, headers];
}

String _validTemplate(Object? value) {
  if (value is! String) return '';
  final template = value.trim();
  final match = RegExp(
    r'^([a-z][a-z0-9+.-]*)://\S+$',
    caseSensitive: false,
  ).firstMatch(template);
  if (match == null) return '';
  const allowedSchemes = {
    'http', 'https', 'file', 'rtsp', 'rtp', 'rtmp', 'rtmps', 'rtmpe',
    'rtmpt', 'rtmpte', 'rtmpts', 'udp', 'udplite', 'tcp', 'sctp',
    'srt', 'srtp', 'rist', 'ftp', 'ftps', 'gopher', 'icecast',
    'mmsh', 'mmst', 'mms', 'unix',
  };
  return allowedSchemes.contains(match.group(1)!.toLowerCase())
      ? template
      : '';
}

/// Configured sources plus the first-party TelaViva media origin, if enabled.
abstract final class StreamSources {
  static List<StreamSource>? _cache;

  static List<StreamSource> get all => _cache ??= _parse();

  static bool get isEmpty => all.isEmpty;

  /// The first-party origin is offered only after the API confirms that the
  /// exact title has a playable, rights-cleared asset. It is not a default
  /// setting because most catalogue titles do not have an origin asset.
  static StreamSource? get firstPartyOrigin {
    final origin = AppConfig.mediaSourceBaseUrl.trim().replaceAll(
      RegExp(r'/+
    if (raw.isEmpty) return List.unmodifiable(sources);
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return List.unmodifiable(sources);
      for (final item in decoded) {
        if (item is! Map) continue;
        final json = <String, dynamic>{
          for (final entry in item.entries) entry.key.toString(): entry.value,
        };
        final id = json['id'];
        final name = json['name'];
        if (id is! String ||
            name is! String ||
            id.trim().isEmpty ||
            name.trim().isEmpty) {
          continue;
        }
        final source = StreamSource.fromJson(json);
        if (source.isPromotional ||
            (source.movieTemplate.isEmpty && source.tvTemplate.isEmpty)) {
          continue;
        }
        if (!_isSafeHeaders(source.headers) || !ids.add(source.id)) continue;
        sources.add(source);
      }
      return List.unmodifiable(sources);
    } on Object {
      return List.unmodifiable(sources);
    }
  }

  static bool _isSafeHeaders(Map<String, String> headers) =>
      headers.keys.every((key) =>
          key.trim().isNotEmpty && !key.contains('\r') && !key.contains('\n'));
}
),
      '',
    );
    final uri = Uri.tryParse(origin);
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty) {
      return null;
    }
    return StreamSource(
      id: 'telaviva-origin',
      name: 'TelaViva · Catálogo próprio',
      movieTemplate: '$origin/v1/public/movie/{tmdbId}/master.m3u8',
      tvTemplate: '$origin/v1/public/tv/{tmdbId}/{season}/{episode}/master.m3u8',
    );
  }

  static List<StreamSource> _parse() {
    // No third-party player is assumed to be live. The former MyEmbed
    // hostname now resolves to an unrelated website, so it is not shipped as
    // a default source. Only explicitly configured providers are listed.
    final sources = <StreamSource>[];
    final ids = <String>{};
    final raw = AppConfig.streamSourcesJson.trim();
    if (raw.isEmpty) return List.unmodifiable(sources);
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return List.unmodifiable(sources);
      for (final item in decoded) {
        if (item is! Map) continue;
        final json = <String, dynamic>{
          for (final entry in item.entries) entry.key.toString(): entry.value,
        };
        final id = json['id'];
        final name = json['name'];
        if (id is! String ||
            name is! String ||
            id.trim().isEmpty ||
            name.trim().isEmpty) {
          continue;
        }
        final source = StreamSource.fromJson(json);
        if (source.isPromotional ||
            (source.movieTemplate.isEmpty && source.tvTemplate.isEmpty)) {
          continue;
        }
        if (!_isSafeHeaders(source.headers) || !ids.add(source.id)) continue;
        sources.add(source);
      }
      return List.unmodifiable(sources);
    } on Object {
      return List.unmodifiable(sources);
    }
  }

  static bool _isSafeHeaders(Map<String, String> headers) =>
      headers.keys.every((key) =>
          key.trim().isNotEmpty && !key.contains('\r') && !key.contains('\n'));
}
