import 'package:flutter_test/flutter_test.dart';
import 'package:telaviva/features/providers/view/vod_platforms_page.dart';

void main() {
  test('ANCINE 2025 directory contains 106 unique services', () {
    final names = VodPlatformDirectory.platforms.map((item) => item.name);
    expect(VodPlatformDirectory.platforms, hasLength(106));
    expect(names.toSet(), hasLength(106));
  });
}
