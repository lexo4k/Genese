import 'package:flutter_test/flutter_test.dart';
import 'package:telaviva/core/config/nasa_video_source.dart';
import 'package:telaviva/data/models/media_type.dart';

void main() {
  test('does not search NASA for an empty title', () async {
    final source = await NasaVideoSource.find(
      title: '   ',
      type: MediaType.movie,
    );
    expect(source, isNull);
  });

  test('does not expose NASA video assets as TV episode sources', () async {
    final source = await NasaVideoSource.find(
      title: 'Pilot',
      type: MediaType.tv,
    );
    expect(source, isNull);
  });
}
