const DEFAULT_TIMEOUT_MS = 5000;

function expectedContentType(format) {
  return ({
    hls: /mpegurl|vnd\.apple\.mpegurl|application\/octet-stream/i,
    dash: /dash\+xml|application\/xml|text\/xml|application\/octet-stream/i,
    mp4: /video\/mp4|application\/octet-stream/i,
    webm: /video\/webm|application\/octet-stream/i,
  })[format] || /video|mpegurl|dash/i;
}

async function probe(candidate, fetchImpl, timeoutMs) {
  let response;
  try {
    response = await fetchImpl(candidate.playbackUrl, {
      method: 'HEAD', redirect: 'error', signal: AbortSignal.timeout(timeoutMs),
    });
  } catch {
    try {
      response = await fetchImpl(candidate.playbackUrl, {
        method: 'GET', headers: { range: 'bytes=0-0' }, redirect: 'error',
        signal: AbortSignal.timeout(timeoutMs),
      });
    } catch {
      return { available: false, reason: 'source_unreachable' };
    }
  }
  if (!response.ok) {
    try { await response.body?.cancel(); } catch {}
    return { available: false, reason: 'source_http_' + response.status };
  }
  const contentType = response.headers.get('content-type') || '';
  if (!expectedContentType(candidate.format).test(contentType) && contentType && !/application\/octet-stream/i.test(contentType)) {
    try { await response.body?.cancel(); } catch {}
    return { available: false, reason: 'source_content_type_mismatch' };
  }
  try { await response.body?.cancel(); } catch {}
  return { available: true, status: response.status, contentType };
}

/**
 * Selects the best currently reachable partner stream. Candidates are already
 * filtered by the partner catalog for Brazil territory, AVOD/FVOD rights and
 * the active license window. Redirects are rejected so a partner cannot send
 * the server to an unvalidated host.
 */
export async function discoverPlayableSource(candidates, options = {}) {
  const fetchImpl = options.fetchImpl || globalThis.fetch;
  const timeoutMs = options.timeoutMs || DEFAULT_TIMEOUT_MS;
  const maxCandidates = Math.min(Number(options.maxCandidates || 5), 10);
  for (const candidate of (candidates || []).slice(0, maxCandidates)) {
    if (!candidate?.playbackUrl || !['hls', 'dash', 'mp4', 'webm'].includes(candidate.format)) continue;
    const result = await probe(candidate, fetchImpl, timeoutMs);
    if (result.available) return { ...candidate, health: result };
  }
  return null;
}
