import 'package:flutter_test/flutter_test.dart';
import 'package:telaviva/core/widgets/embed/embed_sandbox_policy.dart';
import 'package:telaviva/core/widgets/embed/web_embed.dart';

void main() {
  group('WebEmbed provider routing', () {
    test('recognizes StreamBetter host and subdomains as provider pages', () {
      expect(WebEmbed.classify('https://streambetter.me/filme/350'),
          PlaybackAddressKind.providerPage);
      expect(WebEmbed.classify('https://player.streambetter.me/filme/350'),
          PlaybackAddressKind.providerPage);
      expect(WebEmbed.classify('https://streambetter.homes/filme/350'),
          PlaybackAddressKind.providerPage);
      expect(WebEmbed.classify('https://player.streambetter.homes/serie/1416/1/1'),
          PlaybackAddressKind.providerPage);
      expect(WebEmbed.isSupportedProviderEmbed('https://player.streambetter.homes/filme/350'), isTrue);
    });

    test('recognizes BingeAPI host and subdomains as provider pages', () {
      expect(WebEmbed.classify('https://bingeapi.st/embed/movie/27205'),
          PlaybackAddressKind.providerPage);
      expect(WebEmbed.classify('https://embed.bingeapi.st/embed/movie/27205'),
          PlaybackAddressKind.providerPage);
    });

    test('recognizes VidRift .in and .net embeds', () {
      for (final url in [
        'https://vidrift.in/embed/movie/27205',
        'https://player.vidrift.in/embed/movie/27205',
        'https://embed.vidrift.net/embed/movie/27205',
        'https://embed.vidrift.net/embed/tv/84773/1/1',
      ]) {
        expect(WebEmbed.classify(url), PlaybackAddressKind.providerPage,
            reason: url);
        expect(WebEmbed.isSupportedProviderEmbed(url), isTrue, reason: url);
      }
    });

    test('allows only configured provider domains to be embedded', () {
      for (final url in [
        'https://streambetter.me/filme/350',
        'https://player.streambetter.me/filme/350',
        'https://streambetter.homes/filme/350',
        'https://player.streambetter.homes/filme/350',
        'https://bingeapi.st/embed/movie/27205',
        'https://embed.bingeapi.st/embed/movie/27205',
        'https://vidrift.in/embed/movie/27205',
        'https://embed.vidrift.net/embed/movie/27205',
      ]) {
        expect(WebEmbed.isSupportedProviderEmbed(url), isTrue, reason: url);
      }
      expect(WebEmbed.isSupportedProviderEmbed('https://myembed.biz/filme/550'), isFalse);
      expect(WebEmbed.isSupportedProviderEmbed('https://player.myembed.biz/filme/550'), isFalse);
      expect(WebEmbed.classify('https://myembed.shop/filme/550'), PlaybackAddressKind.providerPage);
      expect(WebEmbed.classify('https://myembed.shop/serie/123/1/1'), PlaybackAddressKind.providerPage);
      expect(WebEmbed.isSupportedProviderEmbed('https://myembed.shop/filme/550'), isFalse);
      expect(WebEmbed.isSupportedProviderEmbed('https://myembed.shop/serie/123/1/1'), isFalse);
      expect(WebEmbed.isSupportedProviderEmbed('https://untrusted.example/watch/123'),
          isFalse);
      expect(WebEmbed.isSupportedProviderEmbed('https://streambetter.me.attacker.test/filme/350'),
          isFalse);
    });

    test('removes iframe sandbox only for documented provider requirements', () {
      for (final url in [
        'https://streambetter.me/filme/350',
        'https://player.streambetter.me/filme/350',
        'https://streambetter.homes/filme/350',
        'https://player.streambetter.homes/filme/350',
        'https://bingeapi.st/embed/movie/27205',
        'https://vidrift.in/embed/movie/27205',
        'https://embed.vidrift.net/embed/movie/27205',
      ]) {
        expect(providerRequiresUnsandboxedIframe(url), isTrue, reason: url);
      }
    });

    test('keeps sandbox for MyEmbed, YouTube and unknown hosts', () {
      for (final url in [
        'https://myembed.biz/embed/123',
        'https://myembed.shop/embed/123',
        'https://youtube.com/embed/abc123',
        'https://untrusted.example/watch/123',
        'http://streambetter.me/filme/350',
        'javascript://vidrift.in/embed/movie/27205',
      ]) {
        expect(providerRequiresUnsandboxedIframe(url), isFalse, reason: url);
      }
    });

    test('treats first-party master.m3u8 redirects as progressive MP4 media', () {
      expect(
        WebEmbed.classify('https://telaviva-media-source.onrender.com/v1/public/movie/961/master.m3u8'),
        PlaybackAddressKind.progressive,
      );
      expect(
        WebEmbed.classify('https://telaviva-media-source.onrender.com/v1/public/movie/961/sources/public-domain-the-general-1926/master.m3u8'),
        PlaybackAddressKind.progressive,
      );
      expect(
        WebEmbed.classify('https://telaviva-media-source.onrender.com/v1/public/movie/961/sources/public-domain-the-general-1926/master.mp4'),
        PlaybackAddressKind.progressive,
      );
      expect(
        WebEmbed.classify('https://cdn.example.com/video/master.m3u8'),
        PlaybackAddressKind.hls,
      );
    });

    test('keeps direct HLS and MP4 URLs on the direct media route', () {
      expect(WebEmbed.classify('https://cdn.example.com/video/master.m3u8'),
          PlaybackAddressKind.hls);
      expect(WebEmbed.classify('https://cdn.example.com/video.mp4'),
          PlaybackAddressKind.progressive);
    });
  });
}
