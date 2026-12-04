import 'package:flutter_test/flutter_test.dart';
import 'package:telaviva/core/widgets/embed/web_embed.dart';

void main() {
  group('WebEmbed source classification', () {
    test('recognizes progressive media, HLS and DASH manifests', () {
      expect(
        WebEmbed.classify('https://cdn.example/movie.mp4'),
        PlaybackAddressKind.progressive,
      );
      expect(
        WebEmbed.classify('https://cdn.example/clip.webm?token=abc'),
        PlaybackAddressKind.progressive,
      );
      expect(
        WebEmbed.classify('https://cdn.example/movie.m4v'),
        PlaybackAddressKind.progressive,
      );
      expect(
        WebEmbed.classify('https://cdn.example/movie.mkv'),
        PlaybackAddressKind.progressive,
      );
      expect(
        WebEmbed.classify('https://cdn.example/live.m3u8?token=abc'),
        PlaybackAddressKind.hls,
      );
      expect(
        WebEmbed.classify('https://cdn.example/film.mpd'),
        PlaybackAddressKind.dash,
      );
    });

    test('keeps provider pages separate from direct media', () {
      expect(
        WebEmbed.classify('https://archive.org/embed/example'),
        PlaybackAddressKind.providerPage,
      );
      expect(
        WebEmbed.classify('https://service.example/embed/123'),
        PlaybackAddressKind.providerPage,
      );
      expect(
        WebEmbed.classify('https://www.youtube.com/watch?v=abc'),
        PlaybackAddressKind.providerPage,
      );
      expect(
        WebEmbed.classify('https://service.example/watch/123'),
        PlaybackAddressKind.unknownHttp,
      );
      expect(
        WebEmbed.isDirectVideoUrl('https://service.example/watch/123'),
        isTrue,
      );
    });

    test('attempts extensionless and signed HTTP stream URLs in the player', () {
      expect(
        WebEmbed.classify('https://cdn.example/live?id=123&token=abc'),
        PlaybackAddressKind.unknownHttp,
      );
      expect(
        WebEmbed.isDirectVideoUrl('https://cdn.example/live?id=123&token=abc'),
        isTrue,
      );
    });

    test('routes native streaming protocols to the advanced engine', () {
      for (final url in [
        'rtsp://stream.example/live',
        'rtp://stream.example/live',
        'rtmp://stream.example/live',
        'rtmps://stream.example/live',
        'udp://stream.example:1234',
        'tcp://stream.example:1234',
        'srt://stream.example:1234',
        'rist://stream.example:1234',
      ]) {
        expect(
          WebEmbed.classify(url),
          PlaybackAddressKind.nativeStream,
          reason: url,
        );
      }
    });

    test('recognizes local files for native playback', () {
      expect(
        WebEmbed.classify('file:///storage/emulated/0/Movies/video.mkv'),
        PlaybackAddressKind.progressive,
      );
    });

    test('rejects unsupported schemes and malformed addresses', () {
      expect(
        WebEmbed.classify('ftp://cdn.example/video'),
        PlaybackAddressKind.unsupportedProtocol,
      );
      expect(
        WebEmbed.classify('not-a-url'),
        PlaybackAddressKind.invalid,
      );
    });
  });
}
