/// Provider-specific iframe isolation policy.
///
/// Only providers whose published embed documentation explicitly forbids
/// the iframe `sandbox` attribute are allowed to run without it. Unknown
/// providers and all other external pages remain sandboxed.
const _providersRequiringUnsandboxedIframe = <String>{
  'streambetter.me',
  'bingeapi.st',
  'vidrift.in',
  'vidrift.net',
};

bool providerRequiresUnsandboxedIframe(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
    return false;
  }

  final host = uri.host.toLowerCase();
  if (host.isEmpty) return false;

  return _providersRequiringUnsandboxedIframe.any(
    (domain) => host == domain || host.endsWith('.$domain'),
  );
}
