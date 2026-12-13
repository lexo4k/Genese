const API = 'https://archive.org/advancedsearch.php';
const METADATA = 'https://archive.org/metadata/';
const ALLOWED_LICENSES = new Set([
  'https://creativecommons.org/publicdomain/zero/1.0/',
  'http://creativecommons.org/publicdomain/zero/1.0/',
  'https://creativecommons.org/publicdomain/mark/1.0/',
  'http://creativecommons.org/publicdomain/mark/1.0/',
  'https://creativecommons.org/licenses/by/4.0/',
  'http://creativecommons.org/licenses/by/4.0/',
  'https://creativecommons.org/licenses/by-sa/4.0/',
  'http://creativecommons.org/licenses/by-sa/4.0/',
]);
const MEDIA_EXTENSIONS = new Set(['.mp4', '.webm', '.ogv']);

function cleanQuery(value) {
  return String(value || '').trim().replace(/[^\p{L}\p{N}\s'-]/gu, ' ').replace(/\s+/g, ' ').slice(0, 120);
}
function normalizeTitle(value) {
  return String(value || '').normalize('NFKD').replace(/[\\u0300-\\u036f]/g, '')
    .toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim();
}
function isExactTitleMatch(candidate, query) {
  const actual = normalizeTitle(candidate);
  const wanted = normalizeTitle(query);
  if (actual === wanted) return true;
  const suffix = actual.startsWith(wanted + ' ') ? actual.slice(wanted.length + 1) : '';
  return /^(18|19|20)\\d{2}$/.test(suffix);
}
function isArchiveUrl(value) {
  try {
    const url = new URL(value);
    return url.protocol === 'https:' && (url.hostname === 'archive.org' || url.hostname.endsWith('.archive.org'));
  } catch { return false; }
}
function mediaExtension(name) {
  const index = String(name || '').lastIndexOf('.');
  return index >= 0 ? String(name).slice(index).toLowerCase() : '';
}
async function fetchJson(url, fetchImpl, timeoutMs) {
  const response = await fetchImpl(url, {
    headers: { accept: 'application/json', 'user-agent': 'TelaViva-open-catalog/1.0' },
    redirect: 'error',
    signal: AbortSignal.timeout(timeoutMs),
  });
  if (!response.ok) throw new Error('archive_http_' + response.status);
  return response.json();
}

/**
 * Searches Internet Archive only for items carrying a commercial-compatible
 * public-domain/Creative Commons license, then probes direct video files.
 * It does not access subscription services, login sessions, DRM or private URLs.
 */
export async function searchOpenArchive(query, options = {}) {
  const term = cleanQuery(query);
  if (!term) throw new Error('search_query_required');
  const fetchImpl = options.fetchImpl || globalThis.fetch;
  const timeoutMs = options.timeoutMs || 8000;
  const limit = Math.max(1, Math.min(Number(options.limit || 8), 12));
  const searchUrl = new URL(API);
  // Quoted title queries return the actual matching title records. The
  // previous parenthesized phrase plus a 3x page-size cap frequently filled
  // the first page with unrelated high-download matches, producing an empty
  // catalogue even when a licensed feature film existed.
  searchUrl.searchParams.set('q', 'mediatype:movies AND title:"' + term.replace(/"/g, '') + '" AND (licenseurl:*publicdomain* OR licenseurl:*zero*)');
  searchUrl.searchParams.set('fl[]', 'identifier,title,licenseurl,year');
  searchUrl.searchParams.set('rows', String(limit * 20));
  searchUrl.searchParams.set('page', '1');
  searchUrl.searchParams.set('output', 'json');
  searchUrl.searchParams.set('sort[]', 'downloads desc');

  const search = await fetchJson(searchUrl, fetchImpl, timeoutMs);
  const docs = search?.response?.docs || [];
  const results = [];
  for (const doc of docs) {
    if (results.length >= limit) break;
    const license = String(doc.licenseurl || '');
    if (!ALLOWED_LICENSES.has(license) || !isExactTitleMatch(doc.title, term)) continue;
    const identifier = String(doc.identifier || '');
    if (!/^[a-zA-Z0-9._-]{1,100}$/.test(identifier)) continue;
    let metadata;
    try {
      metadata = await fetchJson(new URL(encodeURIComponent(identifier), METADATA), fetchImpl, timeoutMs);
    } catch { continue; }
    const files = (metadata?.files || []).filter(file => {
      const name = String(file.name || '');
      return MEDIA_EXTENSIONS.has(mediaExtension(name)) && !file.private &&
        Number(file.size || 0) > 1024 * 100;
    }).sort((a, b) => Number(b.size || 0) - Number(a.size || 0));
    for (const file of files) {
      const playbackUrl = 'https://archive.org/download/' + encodeURIComponent(identifier) + '/' +
        file.name.split('/').map(encodeURIComponent).join('/');
      if (!isArchiveUrl(playbackUrl)) continue;
      let probe;
      try {
        probe = await fetchImpl(playbackUrl, {
          method: 'HEAD', redirect: 'follow', signal: AbortSignal.timeout(timeoutMs),
        });
        // Internet Archive serves files from its own storage hosts. Follow
        // only redirects that remain inside the archive.org domain family.
        if ((probe.url && !isArchiveUrl(probe.url)) || !probe.ok ||
            !/^video\/(mp4|webm|ogg)|application\/octet-stream/i.test(probe.headers.get('content-type') || '')) {
          try { await probe.body?.cancel(); } catch {}
          continue;
        }
      } catch { continue; }
      const contentType = probe.headers.get('content-type') || '';
      try { await probe.body?.cancel(); } catch {}
      results.push({
        identifier,
        title: String(doc.title || metadata?.metadata?.title || identifier).slice(0, 300),
        year: doc.year || null,
        license,
        format: mediaExtension(file.name).slice(1),
        sizeBytes: Number(file.size || 0),
        playbackUrl,
        contentType,
        source: 'Internet Archive',
      });
      break;
    }
  }
  return { query: term, provider: 'internet_archive', checked: docs.length, count: results.length, items: results };
}
