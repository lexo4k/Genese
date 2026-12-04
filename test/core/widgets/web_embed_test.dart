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
        WebEmbed.classify('https://cdn.example/movie.mov'),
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
        WebEmbed.classify('https://service.example/watch/123'),
        PlaybackAddressKind.providerPage,
      );
      expect(
        WebEmbed.isDirectVideoUrl('https://service.example/watch/123'),
        isFalse,
      );
    });

    test('identifies unsupported transport schemes explicitly', () {
      expect(
        WebEmbed.classify('rtsp://stream.example/live'),
        PlaybackAddressKind.unsupportedProtocol,
      );
      expect(
        WebEmbed.classify('rtmp://stream.example/live'),
        PlaybackAddressKind.unsupportedProtocol,
      );
    });

    test('rejects malformed or scheme-less addresses', () {
      expect(
        WebEmbed.classify('not-a-url'),
        PlaybackAddressKind.invalid,
      );
    });
  });
}
