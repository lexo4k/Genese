import 'package:flutter_test/flutter_test.dart';
import 'package:telaviva/core/widgets/embed/web_embed.dart';

void main() {
  group('WebEmbed provider routing', () {
    test('recognizes StreamBetter host and subdomains as provider pages', () {
      expect(
        WebEmbed.classify('https://streambetter.me/title/123'),
        PlaybackAddressKind.providerPage,
      );
      expect(
        WebEmbed.classify('https://player.streambetter.me/watch/123'),
        PlaybackAddressKind.providerPage,
      );
    });

    test('recognizes BingeAPI host and subdomains as provider pages', () {
      expect(
        WebEmbed.classify('https://bingeapi.st/title/123'),
        PlaybackAddressKind.providerPage,
      );
      expect(
        WebEmbed.classify('https://embed.bingeapi.st/watch/123'),
        PlaybackAddressKind.providerPage,
      );
    });

    test('keeps direct HLS and MP4 URLs on the direct media route', () {
      expect(
        WebEmbed.classify('https://cdn.example.com/video/master.m3u8'),
        PlaybackAddressKind.hls,
      );
      expect(
        WebEmbed.classify('https://cdn.example.com/video.mp4'),
        PlaybackAddressKind.progressive,
      );
    });
  });
}
