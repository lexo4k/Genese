import 'package:flutter_test/flutter_test.dart';
import 'package:telaviva/core/config/wikimedia_commons_source.dart';
import 'package:telaviva/data/models/media_type.dart';

void main() {
  test('does not expose standalone Commons videos as TV episodes', () async {
    final source = await WikimediaCommonsSource.find(
      title: 'Pilot',
      type: MediaType.tv,
    );
    expect(source, isNull);
  });
}
