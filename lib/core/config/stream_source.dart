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

/// Configured sources plus the first-party TelaViva media origin, if enabled.
abstract final class StreamSources {
  static List<StreamSource>? _cache;

  static List<StreamSource> get all => _cache ??= _parse();

  static bool get isEmpty => all.isEmpty;

  static List<StreamSource> _parse() {
    // MyEmbed remains the default because it is the provider already
    // confirmed working in TelaViva. BingeAPI is retained as the next
    // candidate until real playback and PT-BR audio are verified.
    final sources = <StreamSource>[
      const StreamSource(
        id: 'myembed',
        name: 'MyEmbed · Player 1',
        movieTemplate: 'https://myembed.biz/filme/{id}',
        tvTemplate: 'https://myembed.biz/serie/{id}/{season}/{episode}',
      ),
      const StreamSource(
        id: 'bingeapi',
        name: 'BingeAPI · Player 2',
        movieTemplate: 'https://bingeapi.st/embed/movie/{id}?color=e50914&bg=0b0b0b&sub_lang=pob&sub_os=1&right_click=0',
        tvTemplate: 'https://bingeapi.st/embed/tv/{id}/{season}/{episode}?color=e50914&bg=0b0b0b&sub_lang=pob&sub_os=1&right_click=0',
      ),
      const StreamSource(
        id: 'streambetter',
        name: 'StreamBetter · Player 3',
        movieTemplate: 'https://streambetter.me/filme/{id}?fonte=dublado',
        tvTemplate: 'https://streambetter.me/serie/{id}/{season}/{episode}?fonte=dublado',
        channelTemplate: 'https://streambetter.me/canal/{name}',
        gameTemplate: 'https://streambetter.me/jogo/{name}',
        eventTemplate: 'https://streambetter.me/evento/{slug}',
      ),
      // VidRift is an optional embedded provider. It stays after the existing
      // sources so it never replaces MyEmbed as the initial playback choice.
      const StreamSource(
        id: 'vidrift',
        name: 'VidRift · Player 4 (alternativo)',
        movieTemplate: 'https://embed.vidrift.net/embed/movie/{id}?brandColor=e50914&exit=1',
        tvTemplate: 'https://embed.vidrift.net/embed/tv/{id}/{season}/{episode}?brandColor=e50914&exit=1',
      ),
    ];
    final ids = <String>{'myembed', 'bingeapi', 'streambetter', 'vidrift'};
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
        if (source.isPromotional ||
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
