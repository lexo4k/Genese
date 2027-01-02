import 'dart:math';

import 'package:dio/dio.dart';
import 'package:telaviva/core/config/app_config.dart';
import 'package:telaviva/core/config/stream_source.dart';
import 'package:telaviva/core/network/tmdb_client.dart';
import 'package:telaviva/data/models/discovery_refs.dart';
import 'package:telaviva/data/models/genre.dart';
import 'package:telaviva/data/models/media_detail.dart';
import 'package:telaviva/data/models/media_filter.dart';
import 'package:telaviva/data/models/media_item.dart';
import 'package:telaviva/data/models/media_type.dart';
import 'package:telaviva/data/models/person_ref.dart';
import 'package:telaviva/data/models/season.dart';
import 'package:telaviva/data/repositories/external_catalog_repository.dart';

/// One page of results plus enough context to ask for the next one.
class MediaPage {
  const MediaPage({
    required this.items,
    required this.page,
    required this.totalPages,
    this.totalResults = 0,
  });

  const MediaPage.empty()
    : items = const [],
      page = 0,
      totalPages = 0,
      totalResults = 0;

  final List<MediaItem> items;
  final int page;
  final int totalPages;
  final int totalResults;

  bool get hasMore => page < totalPages;
}

/// Whether a catalog item may be opened in TelaViva's public player.
/// First-party assets omit businessModel; public-domain and AVOD/FVOD items
/// must explicitly carry playableInPublicPlayer=true.
bool isPubliclyPlayableCatalogEntry(Map<String, dynamic> item) =>
    item['playableInPublicPlayer'] == true || item['businessModel'] == null;

/// Local assets are served from the first-party HLS origin. Partner assets
/// must use the provider-specific route so their MP4/DASH/WebM format is kept.
bool isFirstPartyMediaCatalogEntry(Map<String, dynamic> item) =>
    item['provider'] == null &&
    item['businessModel'] == null &&
    isPubliclyPlayableCatalogEntry(item);

/// Everything TelaViva asks of TMDB.
String partnerPlaybackMasterFilename(Object? rawFormat) {
  final format = rawFormat is String ? rawFormat.trim().toLowerCase() : 'hls';
  return switch (format) {
    'mp4' => 'master.mp4',
    'dash' => 'master.mpd',
    'webm' => 'master.webm',
    _ => 'master.m3u8',
  };
}

class TmdbRepository {
  TmdbRepository({TmdbClient? client})
      : _client = client ?? TmdbClient() {
    _externalCatalog = ExternalCatalogRepository(tmdb: _client);
  }

  final TmdbClient _client;
  late final ExternalCatalogRepository _externalCatalog;
  final _detailCache = <String, MediaDetail>{};
  final _genreCache = <MediaType, List<Genre>>{};
  final _providerCache = <String, List<WatchProviderRef>>{};
  final _personCache = <int, PersonRef>{};
  final _collectionCache = <int, List<MediaItem>>{};

  Future<MediaPage> trending({String window = 'week', int page = 1}) async {
    final result = await _page('/trending/all/$window', page: page);
    // TMDB's /trending/all endpoint also returns people. They are not
    // playable movie or series titles, so keep them out of title rails.
    final titles = result.items
        .where((item) => item.type != MediaType.person)
        .toList(growable: false);
    return MediaPage(
      items: titles,
      page: result.page,
      totalPages: result.totalPages,
      totalResults: result.totalResults,
    );
  }

  final _random = Random();

  /// A random title worth watching, for the "Surprise me" pick. When the
  /// viewer has favourite [genreIds], it discovers a random popular film in
  /// one of them; otherwise it pulls from what's trending. Null only if TMDB
  /// returns nothing at all.
  Future<MediaItem?> surprise({List<int> genreIds = const []}) async {
    if (genreIds.isNotEmpty) {
      final genre = genreIds[_random.nextInt(genreIds.length)];
      final result = await _page(
        '/discover/movie',
        page: 1 + _random.nextInt(5),
        fallbackType: MediaType.movie,
        query: {
          'with_genres': '$genre',
          'sort_by': 'popularity.desc',
          'vote_count.gte': 100,
        },
      );
      final pool = result.items.where((e) => e.posterPath != null).toList();
      if (pool.isNotEmpty) return pool[_random.nextInt(pool.length)];
      // Fall through to trending if the genre came back empty.
    }

    final result = await trending(page: 1 + _random.nextInt(5));
    final pool = result.items.where((e) => e.posterPath != null).toList();
    if (pool.isEmpty) return null;
    return pool[_random.nextInt(pool.length)];
  }

  Future<MediaPage> movies(MovieFeed feed, {int page = 1}) =>
      _page('/movie/${feed.path}', page: page, fallbackType: MediaType.movie);

  /// Released films across the catalogue, not only the current cinema window.
  Future<MediaPage> releasedMovies({int page = 1}) {
    final today = _dateOnly(DateTime.now());
    return _page(
      '/discover/movie',
      page: page,
      fallbackType: MediaType.movie,
      query: {
        'include_adult': false,
        'primary_release_date.lte': today,
        'sort_by': 'primary_release_date.desc',
      },
    );
  }

  /// Films with a scheduled primary release strictly after today.
  Future<MediaPage> upcomingMovies({int page = 1}) {
    final tomorrow = _dateOnly(DateTime.now().add(const Duration(days: 1)));
    return _page(
      '/discover/movie',
      page: page,
      fallbackType: MediaType.movie,
      query: {
        'include_adult': false,
        'primary_release_date.gte': tomorrow,
        'sort_by': 'primary_release_date.asc',
      },
    );
  }

  static String _dateOnly(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  Future<MediaPage> series(SeriesFeed feed, {int page = 1}) =>
      _page('/tv/${feed.path}', page: page, fallbackType: MediaType.tv);

  /// The ten most popular titles matching [filter] — films and series
  /// together, ranked by TMDB's live popularity. Used for the per-service
  /// Top 10s: TMDB has no official Netflix or Prime chart, so this ranks what
  /// the service carries instead. Same query as the browse page's "See all".
  Future<List<MediaItem>> topTen(MediaFilter filter) async {
    Future<List<(double, MediaItem)>> fetch(MediaType type) async {
      final json = await _client.get(
        '/discover/${type.wire}',
        query: {'page': 1, ...filter.toQuery(type)},
      );
      return (json['results'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(
                (e) => (
                  (e['popularity'] as num?)?.toDouble() ?? 0,
                  MediaItem.fromJson(e, fallbackType: type),
                ),
              )
              .toList() ??
          const [];
    }

    final results = await Future.wait([
      fetch(MediaType.movie),
      fetch(MediaType.tv),
    ]);
    final ranked = [...results[0], ...results[1]]
      ..sort((a, b) => b.$1.compareTo(a.$1));
    return ranked
        .map((e) => e.$2)
        .where((e) => e.posterPath != null)
        .take(10)
        .toList();
  }

  /// Titles returned by TelaViva's own media origin. This endpoint includes
  /// our processed first-party assets and eligible partner streams; it is the
  /// playback catalogue, not TMDB discovery metadata. The watch resolver checks
  /// the exact movie/episode against this same source before mounting the player.
  Future<bool> hasPlayableFirstPartyAsset({
    required MediaType type,
    required int tmdbId,
    int? season,
    int? episode,
  }) async {
    var origin = AppConfig.mediaSourceBaseUrl.trim();
    while (origin.endsWith('/')) {
      origin = origin.substring(0, origin.length - 1);
    }
    if (origin.isEmpty || tmdbId <= 0) return false;
    try {
      final response = await Dio(
        BaseOptions(
          baseUrl: origin,
          connectTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 5),
          headers: const {'accept': 'application/json'},
        ),
      ).get<Map<String, dynamic>>('/v1/catalog');
      final entries = response.data?['items'];
      if (entries is! List) return false;
      return entries.whereType<Map<String, dynamic>>().any((item) {
        final kind = type == MediaType.movie ? 'movie' : 'episode';
        if (item['tmdbId'] != tmdbId || item['kind'] != kind) return false;
        if (type == MediaType.tv &&
            (item['seasonNumber'] != season || item['episodeNumber'] != episode)) {
          return false;
        }
        // /v1/catalog already rights-filters first-party assets.
        // Public-domain and AVOD/FVOD assets explicitly flag player eligibility.
        // Partner catalog items must use their format-specific /sources route.
        // Only locally ingested HLS assets belong on the first-party origin route.
        return isFirstPartyMediaCatalogEntry(item);
      });
    } on Object {
      return false;
    }
  }
  /// Returns each healthy, rights-cleared partner source for this exact title.
  /// The API exposes provider labels and opaque source IDs, never raw CDN URLs.
  Future<List<StreamSource>> partnerPlaybackSources({
    required MediaType type,
    required int tmdbId,
    int? season,
    int? episode,
  }) async {
    var origin = AppConfig.mediaSourceBaseUrl.trim();
    while (origin.endsWith('/')) {
      origin = origin.substring(0, origin.length - 1);
    }
    if (origin.isEmpty || tmdbId <= 0) return const [];
    if (type == MediaType.tv && (season == null || episode == null)) {
      return const [];
    }
    final path = type == MediaType.movie
        ? '/v1/public/movie/$tmdbId/sources'
        : '/v1/public/tv/$tmdbId/$season/$episode/sources';
    try {
      final response = await Dio(BaseOptions(
        baseUrl: origin,
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 12),
        headers: const {'accept': 'application/json'},
      )).get<Map<String, dynamic>>(path);
      final entries = response.data?['items'];
      if (entries is! List) return const [];
      final sources = <StreamSource>[];
      final seen = <String>{};
      for (final raw in entries.whereType<Map<String, dynamic>>()) {
        final id = raw['id'];
        final provider = raw['provider'];
        if (id is! String || provider is! String ||
            id.trim().isEmpty || provider.trim().isEmpty) {
          continue;
        }
        final sourceId = 'partner-$provider-$id';
        if (!seen.add(sourceId)) continue;
        final encodedId = Uri.encodeComponent(id);
        final masterFile = partnerPlaybackMasterFilename(raw['format']);
        final playbackPath = type == MediaType.movie
            ? '/v1/public/movie/$tmdbId/sources/$encodedId/$masterFile'
            : '/v1/public/tv/$tmdbId/$season/$episode/sources/$encodedId/$masterFile';
        const knownLabels = {
          'vip_play': 'VIP Play',
          'vipplay': 'VIP Play',
          'embed_play': 'Embed Play',
          'embedplay': 'Embed Play',
        };
        final label = knownLabels[provider.toLowerCase()] ??
            provider
                .replaceAll('_', ' ')
                .replaceAll('-', ' ')
                .split(' ')
                .where((part) => part.isNotEmpty)
                .map((part) => part.length <= 2
                    ? part.toUpperCase()
                    : part[0].toUpperCase() + part.substring(1))
                .join(' ');
        final sourceQuality = raw['quality'] ?? raw['videoQuality'] ?? raw['sourceQuality'];
        sources.add(StreamSource(
          id: sourceId,
          name: label,
          movieTemplate: type == MediaType.movie ? '$origin$playbackPath' : '',
          tvTemplate: type == MediaType.tv ? '$origin$playbackPath' : '',
          quality: sourceQuality is String ? sourceQuality : null,
        ));
      }
      return sources;
    } on Object {
      return const [];
    }
  }

  /// Resolves StreamBetter's explicitly labelled hosted audio versions.
  /// The provider key remains on the media server; expiring playback URLs are
  /// fetched per title/session and never written to persistent storage.
  Future<List<StreamSource>> streamBetterAudioSources({
    required MediaType type,
    required int tmdbId,
    int? season,
    int? episode,
  }) async {
    var origin = AppConfig.mediaSourceBaseUrl.trim();
    while (origin.endsWith('/')) {
      origin = origin.substring(0, origin.length - 1);
    }
    if (origin.isEmpty || tmdbId <= 0) return const [];
    if (type == MediaType.tv && (season == null || episode == null)) {
      return const [];
    }
    final path = type == MediaType.movie
        ? '/v1/public/movie/$tmdbId/audio-sources'
        : '/v1/public/tv/$tmdbId/$season/$episode/audio-sources';
    try {
      final response = await Dio(BaseOptions(
        baseUrl: origin,
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 12),
        headers: const {'accept': 'application/json'},
      )).get<Map<String, dynamic>>(path);
      final entries = response.data?['items'];
      if (entries is! List) return const [];
      final sources = <StreamSource>[];
      for (final raw in entries.whereType<Map<String, dynamic>>()) {
        final id = raw['id'];
        final name = raw['name'];
        final audio = raw['audio'];
        final mediaUrl = raw['url'];
        if (id is! String ||
            name is! String ||
            audio is! String ||
            mediaUrl is! String ||
            !id.startsWith('streambetter-audio-') ||
            !['dublado', 'legendado'].contains(audio)) {
          continue;
        }
        final uri = Uri.tryParse(mediaUrl);
        if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
          continue;
        }
        sources.add(StreamSource(
          id: id,
          name: name,
          movieTemplate: type == MediaType.movie ? mediaUrl : '',
          tvTemplate: type == MediaType.tv ? mediaUrl : '',
        ));
      }
      sources.sort((a, b) {
        final aDubbed = a.id.endsWith('-dublado');
        final bDubbed = b.id.endsWith('-dublado');
        return aDubbed == bDubbed ? 0 : (aDubbed ? -1 : 1);
      });
      return sources;
    } on Object {
      // Missing API credentials or a provider outage must not break embeds.
      return const [];
    }
  }

  Future<List<MediaItem>> partnerCatalog({int limit = 60}) async {
    var origin = AppConfig.mediaSourceBaseUrl.trim();
    while (origin.endsWith('/')) {
      origin = origin.substring(0, origin.length - 1);
    }
    if (origin.isEmpty) return const [];
    try {
      final response = await Dio(
        BaseOptions(
          baseUrl: origin,
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 12),
          headers: const {'accept': 'application/json'},
        ),
      ).get<Map<String, dynamic>>('/v1/catalog');
      final entries = response.data?['items'];
      if (entries is! List) return const [];
      final seen = <String>{};
      final items = <MediaItem>[];
      for (final raw in entries.whereType<Map<String, dynamic>>()) {
        // The public catalogue endpoint also reports SVOD/TVOD partner
        // metadata for internal administration. Only AVOD/FVOD assets are
        // actually cleared for the public player; first-party items omit the
        // businessModel field and are checked by the origin's rights registry.
        if (raw['businessModel'] != null &&
            raw['playableInPublicPlayer'] != true) {
          continue;
        }
        final tmdbId = raw['tmdbId'];
        final kind = raw['kind'];
        // This rail is a film shelf. Do not turn an individual episode into
        // a fake series card: the watch route would otherwise open S01E01.
        if (tmdbId is! int || tmdbId <= 0 || kind != 'movie') {
          continue;
        }
        const type = MediaType.movie;
        final key = '${type.wire}/$tmdbId';
        if (!seen.add(key)) continue;
        final title = raw['title'];
        if (title is! String || title.trim().isEmpty) continue;
        items.add(MediaItem(
          id: tmdbId,
          type: type,
          title: title.trim(),
          overview: raw['synopsis'] as String? ?? '',
          externalPosterUrl: raw['posterUrl'] as String?,
        ));
        if (items.length >= limit) break;
      }
      return items;
    } on Object {
      // Partner delivery is optional during rollout; it must not take down
      // the public metadata catalogue when a provider feed is unavailable.
      return const [];
    }
  }
  Future<MediaPage> search(String query, {int page = 1}) async {
    if (query.trim().isEmpty) return const MediaPage.empty();
    final normalized = query.trim();
    // Start the supplementary catalogues at the same time as TMDB. They have
    // a strict deadline so a slow third-party API never blocks the main search.
    final externalFuture = _externalCatalog
        .search(normalized)
        .timeout(const Duration(seconds: 8), onTimeout: () => const <MediaItem>[]);
    final ownCatalogFuture = partnerCatalog(limit: 100)
        .timeout(const Duration(seconds: 8), onTimeout: () => const <MediaItem>[]);
    final result = await _page(
      '/search/multi',
      page: page,
      query: {'query': normalized, 'include_adult': false},
    );
    final supplementary = page == 1
        ? await Future.wait([externalFuture, ownCatalogFuture])
        : const <List<MediaItem>>[[], []];
    final merged = <String, MediaItem>{};
    for (final item in result.items.where((e) => e.type != MediaType.person)) {
      merged['${item.type.wire}/${item.id}'] = item;
    }
    // Include verified first-party and partner catalog entries in search.
    // TMDB remains metadata; only the media origin decides playback availability.
    for (final item in supplementary[0]) {
      merged.putIfAbsent('${item.type.wire}/${item.id}', () => item);
    }
    for (final item in supplementary[1]) {
      merged.putIfAbsent('${item.type.wire}/${item.id}', () => item);
    }
    return MediaPage(
      items: merged.values.toList(growable: false),
      page: result.page,
      totalPages: result.totalPages,
      totalResults: result.totalResults + supplementary[0].length + supplementary[1].length,
    );
  }

  /// Dedicated explicit-adult catalogue. It deliberately does not use TMDB's
  /// generic adult flag: that flag includes ordinary age-restricted titles.
  /// The media origin must return only rights-cleared, public-player-eligible
  /// entries explicitly classified as explicit_adult.
  Future<MediaPage> adultCatalog(
    MediaType type, {
    int page = 1,
    String query = '',
  }) async {
    var origin = AppConfig.mediaSourceBaseUrl.trim();
    while (origin.endsWith('/')) {
      origin = origin.substring(0, origin.length - 1);
    }
    if (origin.isEmpty) return const MediaPage.empty();

    try {
      final response = await Dio(BaseOptions(
        baseUrl: origin,
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 12),
        headers: const {'accept': 'application/json'},
      )).get<Map<String, dynamic>>(
        '/v1/public/adult/catalog',
        queryParameters: {
          'type': type.wire,
          'page': page,
          if (query.trim().isNotEmpty) 'query': query.trim(),
        },
      );
      final payload = response.data ?? const <String, dynamic>{};
      final entries = payload['items'];
      if (entries is! List) return const MediaPage.empty();

      final items = <MediaItem>[];
      for (final raw in entries.whereType<Map<String, dynamic>>()) {
        final category = raw['contentCategory'];
        final rightsCleared = raw['rightsCleared'] == true;
        final playable = raw['playableInPublicPlayer'] == true;
        final businessModel = raw['businessModel'];
        final id = raw['tmdbId'];
        final title = raw['title'];
        final kind = raw['type'] ?? raw['kind'];
        final expectedKind = type == MediaType.movie ? 'movie' : 'tv';
        if (category != 'explicit_adult' ||
            !rightsCleared ||
            !playable ||
            businessModel != null ||
            id is! int ||
            id <= 0 ||
            title is! String ||
            title.trim().isEmpty ||
            kind != expectedKind) {
          continue;
        }
        items.add(MediaItem(
          id: id,
          type: type,
          title: title.trim(),
          overview: raw['synopsis'] as String? ?? '',
          externalPosterUrl: raw['posterUrl'] as String?,
          isAdult: true,
        ));
      }
      return MediaPage(
        items: items,
        page: payload['page'] as int? ?? page,
        totalPages: payload['totalPages'] as int? ?? page,
        totalResults: items.length,
      );
    } on Object {
      return const MediaPage.empty();
    }
  }

  Future<MediaPage> discover(
    MediaType type, {
    int page = 1,
    MediaFilter filter = const MediaFilter(),
  }) => _page(
    '/discover/${type.wire}',
    page: page,
    fallbackType: type,
    query: filter.toQuery(type),
  );

  /// People, for the cast filter. Ordered by how well known they are, since
  /// a name like "Chris" otherwise returns dozens of unfamiliar matches.
  Future<List<PersonRef>> searchPeople(String query) async {
    if (query.trim().isEmpty) return const [];
    final json = await _client.get(
      '/search/person',
      query: {'query': query.trim(), 'include_adult': false},
    );
    final people =
        (json['results'] as List<dynamic>?)
            ?.whereType<Map<String, dynamic>>()
            .map(PersonRef.fromJson)
            .toList() ??
        const <PersonRef>[];
    return people..sort((a, b) => b.popularity.compareTo(a.popularity));
  }

  Future<PersonRef> person(int id) async {
    final cached = _personCache[id];
    if (cached != null) return cached;
    final json = await _client.get('/person/$id');
    return _personCache[id] = PersonRef.fromJson(json);
  }

  Future<List<KeywordRef>> searchKeywords(String query) async {
    if (query.trim().isEmpty) return const [];
    final json = await _client.get(
      '/search/keyword',
      query: {'query': query.trim()},
    );
    return (json['results'] as List<dynamic>?)
            ?.whereType<Map<String, dynamic>>()
            .map(KeywordRef.fromJson)
            .toList() ??
        const [];
  }

  Future<List<CompanyRef>> searchCompanies(String query) async {
    if (query.trim().isEmpty) return const [];
    final json = await _client.get(
      '/search/company',
      query: {'query': query.trim()},
    );
    return (json['results'] as List<dynamic>?)
            ?.whereType<Map<String, dynamic>>()
            .map(CompanyRef.fromJson)
            .toList() ??
        const [];
  }

  /// Services carrying titles in [region], most prominent first.
  /// Per-title streaming, rental and purchase availability for Brazil.
  /// TMDB's provider data is supplied by JustWatch; it returns discovery
  /// links, not playable video streams.
  Future<Map<String, dynamic>?> titleWatchAvailability(
    MediaType type,
    int id, {
    String region = 'BR',
  }) async {
    final json = await _client.get('/${type.wire}/$id/watch/providers');
    final results = json['results'];
    if (results is! Map) return null;
    final country = results[region];
    return country is Map<String, dynamic> ? country : null;
  }

  Future<List<WatchProviderRef>> watchProviders(
    MediaType type,
    String region,
  ) async {
    final key = '${type.wire}/$region';
    final cached = _providerCache[key];
    if (cached != null) return cached;

    final json = await _client.get(
      '/watch/providers/${type.wire}',
      query: {'watch_region': region},
    );
    final providers =
        (json['results'] as List<dynamic>?)
                  ?.whereType<Map<String, dynamic>>()
                  .map(WatchProviderRef.fromJson)
                  .toList() ??
              <WatchProviderRef>[]
          ..sort((a, b) => a.priority.compareTo(b.priority));
    return _providerCache[key] = providers;
  }

  Future<List<Genre>> genres(MediaType type) async {
    final cached = _genreCache[type];
    if (cached != null) return cached;
    final json = await _client.get('/genre/${type.wire}/list');
    final parsed =
        (json['genres'] as List<dynamic>?)
            ?.whereType<Map<String, dynamic>>()
            .map(Genre.fromJson)
            .toList() ??
        const <Genre>[];
    return _genreCache[type] = parsed;
  }

  /// Curated films whose underlying works are in the public domain in Brazil.
  /// Video discovery still verifies a playable Commons/Archive source at watch time.
  Future<List<MediaItem>> publicDomainClassics() async {
    const ids = [775, 32673, 2963, 234, 653];
    final results = await Future.wait(ids.map((id) async {
      try {
        final json = await _client.get('/movie/$id');
        return MediaItem.fromJson(json, fallbackType: MediaType.movie);
      } on Object {
        return null;
      }
    }));
    return results
        .whereType<MediaItem>()
        .where((item) => item.posterPath != null)
        .toList(growable: false);
  }

  Future<MediaDetail> detail(MediaType type, int id) async {
    final key = '${type.wire}/$id';
    final cached = _detailCache[key];
    if (cached != null) return cached;

    final append = type == MediaType.movie
        ? 'credits,videos,recommendations,release_dates,alternative_titles'
        : 'credits,videos,recommendations,content_ratings,alternative_titles';

    final json = await _client.get(
      '/${type.wire}/$id',
      query: {'append_to_response': append},
    );
    return _detailCache[key] = MediaDetail.fromJson(json, type: type);
  }

  /// Titles TMDB recommends for a given title — used for "Because you added…".
  Future<MediaPage> recommendations(MediaType type, int id, {int page = 1}) =>
      _page(
        '/${type.wire}/$id/recommendations',
        page: page,
        fallbackType: type,
      );

  /// The films in a franchise (TMDB `belongs_to_collection`), oldest first.
  Future<List<MediaItem>> collectionParts(int collectionId) async {
    final cached = _collectionCache[collectionId];
    if (cached != null) return cached;

    final json = await _client.get('/collection/$collectionId');
    final parts =
        (json['parts'] as List<dynamic>?)
            ?.whereType<Map<String, dynamic>>()
            .map((e) => MediaItem.fromJson(e, fallbackType: MediaType.movie))
            .where((e) => e.posterPath != null)
            .toList() ??
        <MediaItem>[];

    return _collectionCache[collectionId] = parts
      ..sort((a, b) {
        final ad = a.releaseDate;
        final bd = b.releaseDate;
        if (ad == null && bd == null) return 0;
        if (ad == null) return 1;
        if (bd == null) return -1;
        return ad.compareTo(bd);
      });
  }

  Future<List<Episode>> episodes(int tvId, int seasonNumber) async {
    final json = await _client.get('/tv/$tvId/season/$seasonNumber');
    return (json['episodes'] as List<dynamic>?)
            ?.whereType<Map<String, dynamic>>()
            .map(Episode.fromJson)
            .toList() ??
        const [];
  }

  Future<MediaPage> _page(
    String path, {
    required int page,
    MediaType? fallbackType,
    Map<String, dynamic>? query,
  }) async {
    final json = await _client.get(
      path,
      query: {'page': page, ...?query},
    );
    final items =
        (json['results'] as List<dynamic>?)
            ?.whereType<Map<String, dynamic>>()
            .map((e) => MediaItem.fromJson(e, fallbackType: fallbackType))
            .toList() ??
        const <MediaItem>[];

    return MediaPage(
      items: items,
      page: json['page'] as int? ?? page,
      totalPages: json['total_pages'] as int? ?? 1,
      totalResults: json['total_results'] as int? ?? items.length,
    );
  }
}

enum MovieFeed {
  popular('popular', 'Filmes populares'),
  topRated('top_rated', 'Mais bem avaliados'),
  nowPlaying('now_playing', 'Em cartaz nos cinemas'),
  upcoming('upcoming', 'Em breve');

  const MovieFeed(this.path, this.label);

  final String path;
  final String label;
}

enum SeriesFeed {
  popular('popular', 'Séries populares'),
  topRated('top_rated', 'Séries mais bem avaliadas'),
  airingToday('airing_today', 'No ar hoje'),
  onTheAir('on_the_air', 'Em exibição');

  const SeriesFeed(this.path, this.label);

  final String path;
  final String label;
}
