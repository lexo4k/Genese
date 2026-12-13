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

  test('builds Archive.org URLs without double-encoding filenames', () {
    final url = InternetArchiveSource.buildDownloadUrl(
      'example-item',
      'Feature Film 1080p.mp4',
    );
    expect(url, contains('/download/example-item/Feature%20Film%201080p.mp4'));
    expect(url, isNot(contains('%2520')));
  });

  test('only exposes containers supported by mobile Chromium on web', () {
    expect(InternetArchiveSource.isBrowserPlayableFile('film.mp4'), isTrue);
    expect(InternetArchiveSource.isBrowserPlayableFile('film.m4v'), isTrue);
    expect(InternetArchiveSource.isBrowserPlayableFile('film.webm'), isTrue);
    expect(InternetArchiveSource.isBrowserPlayableFile('film.mkv'), isFalse);
    expect(InternetArchiveSource.isBrowserPlayableFile('film.avi'), isFalse);
    expect(InternetArchiveSource.isBrowserPlayableFile('film.mpg'), isFalse);
  });

  test('accepts verified MP4 files with generic octet-stream MIME', () {
    expect(
      InternetArchiveSource.isPlayableMediaContentType('mp4', 'application/octet-stream'),
      isTrue,
    );
    expect(
      InternetArchiveSource.isPlayableMediaContentType('mp4', 'video/mp4; charset=binary'),
      isTrue,
    );
    expect(
      InternetArchiveSource.isPlayableMediaContentType('mp4', 'text/html'),
      isFalse,
    );
    expect(
      InternetArchiveSource.isPlayableMediaContentType('webm', 'application/octet-stream'),
      isFalse,
    );
  });

  test('does not expose episode sources for a movie request mismatch', () async {
    final sources = await InternetArchiveSource.findAll(
      title: '',
      type: MediaType.movie,
    );
    expect(sources, isEmpty);
  });
}
