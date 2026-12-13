import 'package:dio/dio.dart';
import 'package:telaviva/core/config/app_config.dart';

/// Best-effort operational events for measuring player reliability.
///
/// Events deliberately exclude account identifiers, title IDs, titles,
/// email addresses, IP addresses, playback URLs, and authentication tokens.
abstract final class PlaybackTelemetry {
  static final Dio _client = Dio(
    BaseOptions(
      baseUrl: AppConfig.mediaSourceBaseUrl,
      connectTimeout: const Duration(seconds: 2),
      receiveTimeout: const Duration(seconds: 2),
      sendTimeout: const Duration(seconds: 2),
      headers: const {'content-type': 'application/json'},
    ),
  );

  static Future<void> record({
    required String event,
    required String mediaType,
    String? sourceId,
  }) async {
    try {
      await _client.post<void>(
        '/v1/telemetry/playback',
        data: {
          'event': event,
          'mediaType': mediaType,
          if (sourceId != null && sourceId.isNotEmpty) 'sourceId': sourceId,
        },
      );
    } on Object {
      // Telemetry must never delay or interrupt playback.
    }
  }
}
