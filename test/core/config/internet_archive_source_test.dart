import 'package:flutter_test/flutter_test.dart';
import 'package:telaviva/core/config/internet_archive_source.dart';
import 'package:telaviva/data/models/media_type.dart';

void main() {
  test('does not search unrelated titles for an empty query', () async {
    final sources = await InternetArchiveSource.findAll(
      title: '   ',
      type: MediaType.tv,
    );
    expect(sources, isEmpty);
  });

  test('rejects trailers and promotional clips as feature sources', () {
    for (final label in [
      'The Film Trailer.mp4',
      'teaser_1080p.mp4',
      'official-promo.webm',
      'behind-the-scenes.mov',
      'featurette.mkv',
      'preview.mp4',
      'sample.mp4',
      'interview.mp4',
      'clip.mp4',
    ]) {
      expect(
        InternetArchiveSource.isPromotionalAsset(label),
        isTrue,
        reason: label,
      );
    }
    expect(
      InternetArchiveSource.isPromotionalAsset('the-full-feature-film.mp4'),
      isFalse,
    );
  });

  test('ranks Brazilian Portuguese archive metadata ahead of other languages', () {
    expect(InternetArchiveSource.languageMetadataPriority('pt-br'), 300);
    expect(InternetArchiveSource.languageMetadataPriority('Brazilian Portuguese'), 300);
    expect(InternetArchiveSource.languageMetadataPriority('Portuguese'), 200);
    expect(InternetArchiveSource.languageMetadataPriority('English'), 0);
  });

  test('does not expose episode sources for a movie request mismatch', () async {
    final sources = await InternetArchiveSource.findAll(
      title: '',
      type: MediaType.movie,
    );
    expect(sources, isEmpty);
  });
}
