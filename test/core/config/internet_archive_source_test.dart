import 'package:flutter_test/flutter_test.dart';
import 'package:telaviva/core/config/internet_archive_source.dart';
import 'package:telaviva/data/models/media_type.dart';

void main() {
  test('does not expose movie archive files as TV episodes', () async {
    final sources = await InternetArchiveSource.findAll(
      title: 'Pilot',
      type: MediaType.tv,
      seriesTitle: 'Example Series',
    );
    expect(sources, isEmpty);
  });
}
