/// Conservative parser for public-domain declarations used by discovery adapters.
///
/// This is a discovery filter, not a legal opinion or proof of chain of title.
/// Every title still requires item-level rights review before commercial use.
abstract final class OpenRightsLicensePolicy {
  static bool isPublicDomainOrCc0(Object? raw) {
    final values = raw is Iterable ? raw : [raw];
    return values.any(_isAcceptedUrl);
  }

  static bool _isAcceptedUrl(Object? raw) {
    if (raw == null) return false;
    final uri = Uri.tryParse(raw.toString().trim());
    if (uri == null || uri.scheme != 'https') return false;
    final host = uri.host.toLowerCase();
    final path = uri.path.toLowerCase().replaceAll(RegExp(r'/+$'), '');
    if (host != 'creativecommons.org') return false;

    // CC0 1.0 Universal.
    if (path == '/publicdomain/zero/1.0') return true;

    // Public Domain Mark 1.0 is a status label, not a copyright license.
    // It is surfaced for manual review, never treated as an automatic
    // commercial clearance by itself.
    return false;
  }
}
