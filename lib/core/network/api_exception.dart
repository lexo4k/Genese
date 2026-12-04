import 'package:dio/dio.dart';

/// A failure the UI can actually say something useful about.
class ApiException implements Exception {
  const ApiException(this.message, {this.isRetryable = true});

  factory ApiException.from(Object error) {
    if (error is ApiException) return error;
    if (error is! DioException) {
      return const ApiException("Ocorreu um erro inesperado. Tente novamente.");
    }

    return switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout => const ApiException(
        'TMDB demorou para responder. Tente novamente.',
      ),
      DioExceptionType.connectionError => const ApiException(
        'Sem conexão. Verifique sua internet e tente novamente.',
      ),
      DioExceptionType.badResponse => ApiException._fromResponse(error.response),
      _ => const ApiException("Ocorreu um erro inesperado. Tente novamente."),
    };
  }

  factory ApiException._fromResponse(Response<dynamic>? response) {
    final status = response?.statusCode;
    final body = response?.data;
    final detail = body is Map ? body['status_message']?.toString() : null;

    if (status == 401) {
      return const ApiException(
        'TMDB recusou a credencial. O TelaViva agora aceita a chave API v3 ou o token de leitura v4. Confira se a credencial está ativa nas configurações da TMDB e publique novamente.',
        isRetryable: false,
      );
    }
    if (status == 404) {
      return const ApiException(
        'Esse título não está no catálogo da TMDB.',
        isRetryable: false,
      );
    }
    if (status == 429) {
      return const ApiException('Muitas solicitações. Aguarde um pouco.');
    }
    if (detail != null && detail.isNotEmpty) {
      return ApiException('TMDB: $detail');
    }
    return const ApiException('A TMDB está com instabilidade. Tente novamente.');
  }

  final String message;
  final bool isRetryable;

  @override
  String toString() => 'ApiException: $message';
}
