import 'package:dio/dio.dart';
import 'package:telaviva/core/config/app_config.dart';
import 'package:telaviva/core/network/api_exception.dart';

/// Thin Dio wrapper that knows how TMDB wants to be talked to.
class TmdbClient {
  TmdbClient({Dio? dio}) : _dio = dio ?? Dio() {
    _dio
      ..options = _dio.options.copyWith(
        baseUrl: AppConfig.tmdbBaseUrl,
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 15),
        headers: {
          'accept': 'application/json',
          if (AppConfig.effectiveTmdbReadToken.isNotEmpty)
            'Authorization': 'Bearer ${AppConfig.effectiveTmdbReadToken}',
        },
      )
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            // Use the v3 query key when no valid v4 JWT is configured.
            if (AppConfig.effectiveTmdbReadToken.isEmpty &&
                AppConfig.effectiveTmdbApiKey.isNotEmpty) {
              options.queryParameters['api_key'] =
                  AppConfig.effectiveTmdbApiKey;
            }
            options.queryParameters.putIfAbsent('language', () => 'pt-BR');
            handler.next(options);
          },
        ),
      );
  }

  final Dio _dio;

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        path,
        queryParameters: query,
      );
      return response.data ?? const {};
    } on DioException catch (error) {
      throw ApiException.from(error);
    }
  }
}
