const API_BASE = 'https://streambetter.me/api/v1/stream';

function isFuture(value, now) {
  const timestamp = Date.parse(String(value || ''));
  return Number.isFinite(timestamp) && timestamp > now;
}

/**
 * Resolves only StreamBetter-hosted, expiring MP4 files whose API explicitly
 * labels their audio version. Never scrapes embeds or extracts third-party URLs.
 */
export async function discoverStreamBetterAudioSources({
  tmdbId,
  type,
  season,
  episode,
  apiKey = process.env.STREAMBETTER_API_KEY || '',
  fetchImpl = fetch,
  now = Date.now(),
} = {}) {
  if (!apiKey) return { configured: false, items: [] };
  if (!Number.isInteger(Number(tmdbId)) || Number(tmdbId) <= 0) {
    throw new Error('valid_tmdb_id_required');
  }
  if (!['movie', 'tv'].includes(type)) throw new Error('invalid_stream_type');
  if (type === 'tv' &&
      (!Number.isInteger(Number(season)) || Number(season) < 1 ||
       !Number.isInteger(Number(episode)) || Number(episode) < 1)) {
    throw new Error('season_and_episode_required');
  }

  const url = new URL(API_BASE);
  url.searchParams.set('tmdb_id', String(tmdbId));
  url.searchParams.set('type', type);
  if (type === 'tv') {
    url.searchParams.set('season', String(season));
    url.searchParams.set('episode', String(episode));
  }

  const response = await fetchImpl(url, {
    method: 'GET',
    headers: {
      accept: 'application/json',
      authorization: 'Bearer ' + apiKey,
    },
    signal: AbortSignal.timeout(10000),
  });
  if (!response.ok) throw new Error('streambetter_api_http_' + response.status);
  const payload = await response.json();
  if (payload?.success !== true || !Array.isArray(payload.sources)) {
    return { configured: true, items: [] };
  }

  const items = [];
  const seen = new Set();
  for (const source of payload.sources) {
    const audio = String(source?.audio || '').toLowerCase();
    const format = String(source?.format || '').toLowerCase();
    if (source?.kind !== 'stream' || format !== 'mp4' ||
        !['dublado', 'legendado'].includes(audio) ||
        !isFuture(source.expires_at, now)) continue;
    let mediaUrl;
    try { mediaUrl = new URL(source.url); } catch { continue; }
    if (mediaUrl.protocol !== 'https:' || !mediaUrl.hostname ||
        ['localhost', '127.0.0.1', '::1'].includes(mediaUrl.hostname)) continue;
    if (seen.has(audio)) continue;
    seen.add(audio);
    items.push({
      id: 'streambetter-audio-' + audio,
      provider: 'streambetter',
      audio,
      format: 'mp4',
      url: mediaUrl.toString(),
      expiresAt: new Date(source.expires_at).toISOString(),
      name: audio === 'dublado'
        ? 'StreamBetter · Dublado'
        : 'StreamBetter · Legendado',
    });
  }
  items.sort((a, b) => (a.audio === 'dublado' ? -1 : 1) -
    (b.audio === 'dublado' ? -1 : 1));
  return { configured: true, items };
}
