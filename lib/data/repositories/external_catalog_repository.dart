import 'package:dio/dio.dart';
import 'package:telaviva/core/config/app_config.dart';
import 'package:telaviva/core/network/tmdb_client.dart';
import 'package:telaviva/data/models/media_item.dart';
import 'package:telaviva/data/models/media_type.dart';

/// Cross-references external catalogues through IMDb IDs and TMDB's /find
/// endpoint. This keeps TelaViva's existing TMDB IDs as the canonical route.
class ExternalCatalogRepository {
  ExternalCatalogRepository({required TmdbClient tmdb, Dio? dio})
      : _tmdb = tmdb,
        _dio = dio ?? Dio(BaseOptions(
          connectTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 6),
          headers: const {'accept': 'application/json'},
        ));

  final TmdbClient _tmdb;
  final Dio _dio;
  String? _tvdbToken;
  Future<String?>? _tvdbLogin;

  Future<List<MediaItem>> search(String query) async {
    final tasks = await Future.wait<List<MediaItem>>([
      _searchTvMaze(query),
      _searchOmdb(query),
      _searchTvdb(query),
    ]);
    final unique = <String, MediaItem>{};
    for (final items in tasks) {
      for (final item in items) {
        unique.putIfAbsent('${item.type.wire}/${item.id}', () => item);
      }
    }
    return unique.values.toList(growable: false);
  }

  Future<List<MediaItem>> _searchTvMaze(String query) async {
    try {
      final response = await _dio.get<List<dynamic>>(
        'https://api.tvmaze.com/search/shows',
        queryParameters: {'q': query},
      );
      final ids = (response.data ?? const [])
          .whereType<Map<String, dynamic>>()
          .map((entry) => entry['show'])
          .whereType<Map<String, dynamic>>()
          .map((show) => show['externals'])
          .whereType<Map<String, dynamic>>()
          .map((external) => external['imdb'])
          .whereType<String>()
          .where((id) => id.startsWith('tt'))
          .toSet();
      return await _resolveImdb(ids);
    } on Object {
      return const [];
    }
  }

  Future<List<MediaItem>> _searchOmdb(String query) async {
    if (AppConfig.omdbApiKey.isEmpty) return const [];
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        'https://www.omdbapi.com/',
        queryParameters: {'apikey': AppConfig.omdbApiKey, 's': query},
      );
      final results = response.data?['Search'];
      if (results is! List) return const [];
      final ids = results
          .whereType<Map<String, dynamic>>()
          .map((entry) => entry['imdbID'])
          .whereType<String>()
          .where((id) => id.startsWith('tt'))
          .toSet();
      return await _resolveImdb(ids);
    } on Object {
      return const [];
    }
  }

  Future<List<MediaItem>> _searchTvdb(String query) async {
    if (AppConfig.theTvDbApiKey.isEmpty) return const [];
    try {
      final token = await (_tvdbLogin ??= _loginTvdb());
      if (token == null) return const [];
      final response = await _dio.get<Map<String, dynamic>>(
        'https://api4.thetvdb.com/v4/search',
        queryParameters: {'query': query},
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      final data = response.data?['data'];
      if (data is! List) return const [];
      final ids = <String>{};
      for (final entry in data.whereType<Map<String, dynamic>>()) {
        final remoteIds = entry['remoteIds'];
        if (remoteIds is List) {
          for (final remote in remoteIds.whereType<Map<String, dynamic>>()) {
            final value = remote['id']?.toString() ?? '';
            if (value.startsWith('tt')) ids.add(value);
          }
        }
        final imdb = entry['imdbId'];
        if (imdb is String && imdb.startsWith('tt')) ids.add(imdb);
      }
      return await _resolveImdb(ids);
    } on Object {
      _tvdbLogin = null;
      return const [];
    }
  }

  Future<String?> _loginTvdb() async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        'https://api4.thetvdb.com/v4/login',
        data: {'apikey': AppConfig.theTvDbApiKey},
      );
      final token = response.data?['data']?['token'];
      _tvdbToken = token is String ? token : null;
      return _tvdbToken;
    } on Object {
      return null;
    }
  }

  Future<List<MediaItem>> _resolveImdb(Iterable<String> imdbIds) async {
    final ids = imdbIds.take(12).toList(growable: false);
    final results = await Future.wait(ids.map((imdb) async {
      try {
        final json = await _tmdb.get(
          '/find/$imdb',
          query: {'external_source': 'imdb_id'},
        );
        final found = <MediaItem>[];
        for (final entry in (json['movie_results'] as List<dynamic>? ?? const [])) {
          if (entry is Map<String, dynamic>) {
            found.add(MediaItem.fromJson(entry, fallbackType: MediaType.movie));
          }
        }
        for (final entry in (json['tv_results'] as List<dynamic>? ?? const [])) {
          if (entry is Map<String, dynamic>) {
            found.add(MediaItem.fromJson(entry, fallbackType: MediaType.tv));
          }
        }
        return found;
      } on Object {
        return const <MediaItem>[];
      }
    }));
    return results.expand((items) => items).toList(growable: false);
  }
}
