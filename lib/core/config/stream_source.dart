import 'dart:convert';

import 'package:equatable/equatable.dart';
import 'package:telaviva/core/config/app_config.dart';

/// A playback source TelaViva can hand a title off to.
///
/// Add licensed or self-hosted endpoints through TELAVIVA_SOURCES. The built-in
/// provider-page fallbacks are separately host-allowlisted by WebEmbed.
/// Headers are sent to the media server by the native playback engine. Avoid
/// embedding permanent secrets in a distributed client application.
class StreamSource extends Equatable {
  const StreamSource({
    required this.id,
    required this.name,
    required this.movieTemplate,
    required this.tvTemplate,
    this.headers = const {},
    this.quality,
    this.channelTemplate = '',
    this.gameTemplate = '',
    this.eventTemplate = '',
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
      quality: json['quality'] is String ? (json['quality'] as String).trim() : null,
      channelTemplate: _validTemplate(json['channel']),
      gameTemplate: _validTemplate(json['game']),
      eventTemplate: _validTemplate(json['event']),
    );
  }

  final String id;
  final String name;
  final String movieTemplate;
  final String tvTemplate;
  final Map<String, String> headers;
  final String? quality;
  final String channelTemplate;
  final String gameTemplate;
  final String eventTemplate;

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

  String? channelUrl(String name) => _fillSlug(channelTemplate, name);

  String? gameUrl(String name) => _fillSlug(gameTemplate, name);

  String? eventUrl(String slug) => _fillSlug(eventTemplate, slug);

  String? _fillSlug(String template, String value) {
    if (template.isEmpty || value.trim().isEmpty) return null;
    final slug = value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '-');
    return template
        .replaceAll('{name}', Uri.encodeComponent(slug))
        .replaceAll('{slug}', Uri.encodeComponent(slug));
  }

  /// Hide internal catalogue-provider labels from the playback experience.
  /// The required legal attribution remains in the app's credits.
  String get displayName => RegExp(r'\btmdb\b', caseSensitive: false)
          .hasMatch('$id $name')
      ? 'Fonte de vídeo'
      : name;

  /// Only reports quality when it is explicitly supplied or clearly encoded
  /// in the source metadata. Never guesses CAM from a generic .ts extension.
  String? get qualityNotice {
    final metadata = '$quality $id $name $movieTemplate $tvTemplate';
    if (RegExp(
      r'\b(?:cam(?:rip)?|hdcam|telesync|hdts)\b',
      caseSensitive: false,
    ).hasMatch(metadata)) {
      return 'CAM — gravação de cinema';
    }
    final explicit = quality?.trim();
    if (explicit != null && explicit.isNotEmpty) {
      return 'Qualidade: $explicit';
    }
    final resolution = RegExp(
      r'\b(?:2160p|4k|1080p|720p|480p|sd)\b',
      caseSensitive: false,
    ).firstMatch(metadata)?.group(0);
    return resolution == null ? null : 'Qualidade: ${resolution.toUpperCase()}';
  }

  /// Third-party iframe providers do not expose reliable playback events to
  /// the app, so a rights-cleared direct source should outrank them during
  /// initial source discovery.
  bool get isProviderEmbed {
    const providerHosts = {
      'vidrift.in', 'vidrift.net',
      'bingeapi.st',
      'streambetter.me', 'streambetter.homes',
    };
    if (const {'myembed', 'bingeapi', 'streambetter', 'vidrift'}.contains(id.toLowerCase())) {
      return true;
    }
    return [movieTemplate, tvTemplate].any((template) {
      final normalized = template.replaceAll(RegExp(r'\{[^}]*\}'), 'placeholder');
      final host = Uri.tryParse(normalized)?.host.toLowerCase() ?? '';
      return providerHosts.any((domain) => host == domain || host.endsWith('.$domain'));
    });
  }

  /// MyEmbed's former domain now serves unrelated content, not movie streams.
  /// Block it by provider ID and hostname, including custom TELAVIVA_SOURCES.
  bool get isBlockedProvider {
    if (id.toLowerCase() == 'myembed') return true;
    const blockedHosts = {'myembed.shop', 'myembed.biz'};
    return [
      movieTemplate,
      tvTemplate,
      channelTemplate,
      gameTemplate,
      eventTemplate,
    ].any((template) {
      final normalized = template.replaceAll(
        RegExp(r'\{[^}]*\}'),
        'placeholder',
      );
      final host = Uri.tryParse(normalized)?.host.toLowerCase() ?? '';
      return blockedHosts.any(
        (domain) => host == domain || host.endsWith('.$domain'),
      );
    });
  }

  /// A promotional URL is never a valid full-film/episode source.
  bool get isPromotional {
    final value =
        '$id $name $movieTemplate $tvTemplate $channelTemplate $gameTemplate $eventTemplate';
    return RegExp(
      r'(?:^|[\s._/?=&-])(trailer|teaser|promo|promotional|featurette|preview|sample|clip)(?:$|[\s._/?&#=-])',
      caseSensitive: false,
    ).hasMatch(value);
  }

  @override
  List<Object?> get props => [
        id,
        name,
        movieTemplate,
        tvTemplate,
        headers,
        quality,
        channelTemplate,
        gameTemplate,
        eventTemplate,
      ];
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

/// Built-in embed fallbacks, configured partner sources and first-party origin.
abstract final class StreamSources {
  static List<StreamSource>? _cache;

  static List<StreamSource> get all => _cache ??= _parse();

  static bool get isEmpty => all.isEmpty;

  static List<StreamSource> _parse() {
    // Keep the previously requested VidRift embed as the immediate fallback.
    // Rights-cleared direct/partner sources are discovered in parallel and may
    // replace it only during the short initial selection window or after failure.
    final sources = <StreamSource>[
      const StreamSource(
        id: 'vidrift',
        name: 'VidRift · Embed',
        movieTemplate: 'https://embed.vidrift.net/embed/movie/{tmdbId}',
        tvTemplate: 'https://embed.vidrift.net/embed/tv/{tmdbId}/{season}/{episode}',
      ),
      const StreamSource(
        id: 'streambetter',
        name: 'StreamBetter · Embed',
        movieTemplate: 'https://streambetter.me/filme/{tmdbId}',
        tvTemplate: 'https://streambetter.homes/serie/{tmdbId}/{season}/{episode}',
      ),
      const StreamSource(
        id: 'bingeapi',
        name: 'BingeAPI · Embed',
        movieTemplate: 'https://bingeapi.st/embed/movie/{tmdbId}',
        tvTemplate: '',
      ),
    ];
    final ids = <String>{'vidrift', 'streambetter', 'bingeapi'};
    final origin = AppConfig.mediaSourceBaseUrl.trim().replaceAll(
      RegExp(r'/+$'),
      '',
    );
    final originUri = Uri.tryParse(origin);
    if (originUri != null &&
        (originUri.scheme == 'https' || originUri.scheme == 'http') &&
        originUri.host.isNotEmpty) {
      sources.add(StreamSource(
        id: 'telaviva-origin',
        name: 'TelaViva · Catálogo próprio',
        movieTemplate: '$origin/v1/public/movie/{tmdbId}/master.m3u8',
        tvTemplate: '$origin/v1/public/tv/{tmdbId}/{season}/{episode}/master.m3u8',
      ));
      ids.add('telaviva-origin');
    }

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
        if (source.isBlockedProvider ||
            source.isPromotional ||
            (source.movieTemplate.isEmpty &&
                source.tvTemplate.isEmpty &&
                source.channelTemplate.isEmpty &&
                source.gameTemplate.isEmpty &&
                source.eventTemplate.isEmpty)) {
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
