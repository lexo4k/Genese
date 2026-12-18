import 'dart:async';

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

  // GET requests are idempotent. Retry brief upstream outages and network
  // timeouts twice with bounded backoff; never retry auth, not-found or
  // validation failures. This keeps a transient 503 from breaking title load.
  static const _retryDelays = [
    Duration(milliseconds: 350),
    Duration(milliseconds: 900),
  ];

  bool _isTransient(DioException error) {
    final status = error.response?.statusCode;
    return status == 502 ||
        status == 503 ||
        status == 504 ||
        error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.connectionError;
  }

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    DioException? lastError;
    for (var attempt = 0; attempt <= _retryDelays.length; attempt++) {
      try {
        final response = await _dio.get<Map<String, dynamic>>(
          path,
          queryParameters: query,
        );
        return response.data ?? const {};
      } on DioException catch (error) {
        lastError = error;
        if (attempt >= _retryDelays.length || !_isTransient(error)) {
          break;
        }
        await Future<void>.delayed(_retryDelays[attempt]);
      }
    }
    throw ApiException.from(lastError!);
  }
}
