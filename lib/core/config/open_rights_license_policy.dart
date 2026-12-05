/// Conservative parser for explicit public-domain / CC0 declarations returned
/// by source metadata. A Public Domain Mark is a status assertion, not a
/// copyright license or proof of worldwide rights; every item still requires
/// review of the specific file, uploader statement and territorial status.
abstract final class OpenRightsLicensePolicy {
  static bool isPublicDomainOrCc0(Object? raw) {
    final values = raw is Iterable ? raw : [raw];
    return values.any(_isAcceptedUrl);
  }

  static bool _isAcceptedUrl(Object? raw) {
    if (raw == null) return false;
    final uri = Uri.tryParse(raw.toString().trim());
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort) {
      return false;
    }
    final host = uri.host.toLowerCase();
    final path = uri.path.toLowerCase().replaceAll(RegExp(r'/+$'), '');
    if (host != 'creativecommons.org' && host != 'www.creativecommons.org') {
      return false;
    }

    // CC0 1.0 Universal and the Creative Commons Public Domain Mark 1.0.
    // PDM is a rights-status label supplied by the source, not a guarantee
    // that the work is public domain in Brazil or that later additions are free.
    return path == '/publicdomain/zero/1.0' ||
        path == '/publicdomain/mark/1.0' ||
        path == '/licenses/publicdomain';
  }
}
