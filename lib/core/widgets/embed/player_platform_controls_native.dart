import 'package:media_kit/media_kit.dart';

/// Applies an HLS bitrate policy through libmpv on native platforms.
Future<void> setHlsBitrate(Player player, String value) async {
  final platform = player.platform;
  if (platform is NativePlayer) {
    await platform.setProperty('hls-bitrate', value);
  }
}
