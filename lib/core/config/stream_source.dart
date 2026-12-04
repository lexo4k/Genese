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
  List<Object?> get props => [id, name, movieTemplate, tvTemplate, headers];
}

String _validTemplate(Object? value) {
  if (value is! String) return '';
  final template = value.trim();
  final match = RegExp(
    r'^([a-z][a-z0-9+.-]*)://\S+,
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

/// Parses the TELAVIVA_SOURCES define once, at first use. Invalid entries are
/// skipped individually so one malformed source cannot prevent the app from
/// starting or hide other valid sources.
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
      final sources = <StreamSource>[];
      final ids = <String>{};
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
        if (source.movieTemplate.isEmpty && source.tvTemplate.isEmpty) {
          continue;
        }
        if (!_isSafeHeaders(source.headers) || !ids.add(source.id)) continue;
        sources.add(source);
      }
      return List.unmodifiable(sources);
    } on Object {
      // A bad build-time define must not crash the application.
      return const [];
    }
  }

  static bool _isSafeHeaders(Map<String, String> headers) =>
      headers.keys.every((key) =>
          key.trim().isNotEmpty && !key.contains('\r') && !key.contains('\n'));


}
,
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

/// Parses the TELAVIVA_SOURCES define once, at first use. Invalid entries are
/// skipped individually so one malformed source cannot prevent the app from
/// starting or hide other valid sources.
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
      final sources = <StreamSource>[];
      final ids = <String>{};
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
        if (source.movieTemplate.isEmpty && source.tvTemplate.isEmpty) {
          continue;
        }
        if (!_isSafeHeaders(source.headers) || !ids.add(source.id)) continue;
        sources.add(source);
      }
      return List.unmodifiable(sources);
    } on Object {
      // A bad build-time define must not crash the application.
      return const [];
    }
  }

  static bool _isSafeHeaders(Map<String, String> headers) =>
      headers.keys.every((key) =>
          key.trim().isNotEmpty && !key.contains('\r') && !key.contains('\n'));


}
