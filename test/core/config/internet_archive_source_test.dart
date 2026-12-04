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

  test('does not expose episode sources for a movie request mismatch', () async {
    final sources = await InternetArchiveSource.findAll(
      title: '',
      type: MediaType.movie,
    );
    expect(sources, isEmpty);
  });
}
