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

    test('allows only the configured provider domains to be embedded', () {
      for (final url in [
        'https://myembed.biz/embed/123',
        'https://streambetter.me/title/123',
        'https://player.streambetter.me/watch/123',
        'https://bingeapi.st/title/123',
        'https://embed.bingeapi.st/watch/123',
      ]) {
        expect(WebEmbed.isSupportedProviderEmbed(url), isTrue, reason: url);
      }
      expect(
        WebEmbed.isSupportedProviderEmbed('https://untrusted.example/watch/123'),
        isFalse,
      );
    });

    test('recognizes VidRift host and subdomains as provider pages', () {
      expect(
        WebEmbed.classify('https://vidrift.in/embed/123'),
        PlaybackAddressKind.providerPage,
      );
      expect(
        WebEmbed.classify('https://player.vidrift.in/watch/123'),
        PlaybackAddressKind.providerPage,
      );
    });

    test('allows VidRift as a contained provider embed', () {
      for (final url in [
        'https://vidrift.in/embed/123',
        'https://player.vidrift.in/watch/123',
      ]) {
        expect(WebEmbed.isSupportedProviderEmbed(url), isTrue, reason: url);
      }
    });

    test('recognizes the documented VidRift .net movie and TV embeds', () {\n      expect(WebEmbed.classify('https://embed.vidrift.net/embed/movie/27205'), PlaybackAddressKind.providerPage);\n      expect(WebEmbed.classify('https://embed.vidrift.net/embed/tv/84773/1/1'), PlaybackAddressKind.providerPage);\n      expect(WebEmbed.isSupportedProviderEmbed('https://embed.vidrift.net/embed/movie/27205'), isTrue);\n    });\n\n    test('keeps direct HLS and MP4 URLs on the direct media route', () {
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
