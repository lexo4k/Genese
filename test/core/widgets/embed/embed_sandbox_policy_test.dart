import 'package:flutter_test/flutter_test.dart';
import 'package:telaviva/core/widgets/embed/embed_sandbox_policy.dart';

void main() {
  group('provider iframe isolation policy', () {
    test('only the explicitly supported embed hosts bypass sandbox', () {
      for (final url in [
        'https://streambetter.me/filme/550',
        'https://player.bingeapi.st/embed/550',
        'https://vidrift.in/embed/550',
        'https://cdn.vidrift.net/embed/550',
      ]) {
        expect(providerRequiresUnsandboxedIframe(url), isTrue, reason: url);
      }
    });

    test('unknown hosts and lookalike domains remain sandboxed', () {
      for (final url in [
        'https://example.com/embed/550',
        'https://notvidrift.in/embed/550',
        'https://vidrift.in.attacker.example/embed/550',
        'http://vidrift.in/embed/550',
        'javascript:alert(1)',
      ]) {
        expect(providerRequiresUnsandboxedIframe(url), isFalse, reason: url);
      }
    });

    test('Bunny Stream embed remains sandboxed by default', () {
      expect(
        providerRequiresUnsandboxedIframe(
          'https://player.mediadelivery.net/embed/123/abc',
        ),
        isFalse,
      );
    });
  });
}
