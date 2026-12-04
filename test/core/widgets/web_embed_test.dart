import 'package:flutter_test/flutter_test.dart';
import 'package:telaviva/core/widgets/embed/web_embed.dart';

void main() {
  group('WebEmbed.isDirectVideoUrl', () {
    test('recognizes MP4 and WebM files', () {
      expect(WebEmbed.isDirectVideoUrl('https://cdn.example/movie.mp4'), isTrue);
      expect(WebEmbed.isDirectVideoUrl('https://cdn.example/clip.webm?token=abc'), isTrue);
    });

    test('does not mistake provider pages or HLS manifests for direct files', () {
      expect(WebEmbed.isDirectVideoUrl('https://archive.org/embed/example'), isFalse);
      expect(WebEmbed.isDirectVideoUrl('https://service.example/watch/123'), isFalse);
      expect(WebEmbed.isDirectVideoUrl('https://cdn.example/live.m3u8'), isFalse);
    });
  });
}
