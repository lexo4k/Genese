import 'package:flutter_test/flutter_test.dart';
import 'package:telaviva/core/config/open_rights_license_policy.dart';

void main() {
  test('accepts the canonical CC0 1.0 URL', () {
    expect(
      OpenRightsLicensePolicy.isPublicDomainOrCc0(
        'https://creativecommons.org/publicdomain/zero/1.0/',
      ),
      isTrue,
    );
  });

  test('recognizes Public Domain Mark metadata for item-level review', () {
    expect(
      OpenRightsLicensePolicy.isPublicDomainOrCc0(
        'https://creativecommons.org/publicdomain/mark/1.0/',
      ),
      isTrue,
    );
  });

  test('rejects labels and unrelated URLs that merely contain publicdomain', () {
    expect(
      OpenRightsLicensePolicy.isPublicDomainOrCc0('Public Domain'),
      isFalse,
    );
    expect(
      OpenRightsLicensePolicy.isPublicDomainOrCc0(
        'https://example.com/not-publicdomain/zero/',
      ),
      isFalse,
    );
  });

  test('accepts CC0 when provider returns a list of license URLs', () {
    expect(
      OpenRightsLicensePolicy.isPublicDomainOrCc0([
        'https://creativecommons.org/licenses/by/4.0/',
        'https://creativecommons.org/publicdomain/zero/1.0/',
      ]),
      isTrue,
    );
  });
}
