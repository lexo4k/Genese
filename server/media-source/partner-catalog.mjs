import { mkdir, readdir, readFile, rename, writeFile } from 'node:fs/promises';
import path from 'node:path';

const SAFE_ID = /^[a-zA-Z0-9_-]{3,100}$/;
const MODELS = new Set(['AVOD', 'SVOD', 'TVOD', 'FVOD']);
const DEFAULT_PARTNERS = ['sofast', 'sofa_dgtl', 'encripta', 'box_brazil', 'sato_company', 'synapse_distribution'];
const RETIRED_PARTNERS = new Set(['o2play']);

// Small starter shelf of feature films whose release dates place them in the
// public domain in Brazil and whose Internet Archive item metadata carries
// a Creative Commons Public Domain Mark or CC0 declaration. These are not commercial feeds.
// Playback is resolved separately by the app's exact-title archive adapter.
const PUBLIC_DOMAIN_FILMS = [
  {
    id: 'public-domain-the-general-1926',
    provider: 'public_domain_archive',
    providerAssetId: 'TheGeneral1926',
    tmdbId: 961,
    kind: 'movie',
    title: 'The General',
    synopsis: "Durante a Guerra Civil Americana, espiões da União roubam a locomotiva de Johnnie Gray e sequestram sua amada junto com o trem. Ele parte para recuperar os dois.",
    posterUrl: 'https://image.tmdb.org/t/p/w500/4NmV1Wei4LxT2lpjViCAScgCZLq.jpg',
    audioLanguages: ['en'],
    subtitleLanguages: [],
    businessModel: 'PUBLIC_DOMAIN',
    format: 'mp4',
    quality: '720p',
    playbackUrl: 'https://archive.org/download/TheGeneral1926/The_General_1926_720p.mp4',
    territories: ['BR'],
    validFrom: null,
    validUntil: null,
    playableInPublicPlayer: true,
    rightsEvidenceUrl: 'https://archive.org/metadata/TheGeneral1926',
    license: 'https://creativecommons.org/publicdomain/mark/1.0/',
  },
  {
    id: 'public-domain-his-girl-friday-1940',
    provider: 'public_domain_archive',
    providerAssetId: 'HisGirlFriday-1940',
    tmdbId: 3085,
    kind: 'movie',
    title: 'His Girl Friday',
    synopsis: 'Um editor de jornal tenta reconquistar sua ex-esposa e principal repórter quando ela decide abandonar a redação e se casar novamente.',
    posterUrl: 'https://image.tmdb.org/t/p/w500/lu86Y9zTPH3neCiUzLzHCEFHf7f.jpg',
    audioLanguages: ['en'],
    subtitleLanguages: [],
    businessModel: 'PUBLIC_DOMAIN',
    format: 'mp4',
    territories: ['BR'],
    validFrom: null,
    validUntil: null,
    playableInPublicPlayer: false,
    rightsEvidenceUrl: 'https://archive.org/metadata/HisGirlFriday-1940',
    license: 'https://creativecommons.org/publicdomain/zero/1.0/',
  },
];
const assertActiveProvider = provider => {
  if (RETIRED_PARTNERS.has(provider)) throw new Error('partner_replaced_in_tela_viva');
};
const isValidProvider = value => /^[a-z0-9][a-z0-9_-]{1,39}$/.test(String(value || ''));

const parseHosts = value => (value || '')
  .split(',')
  .map(host => host.trim().toLowerCase())
  .filter(Boolean);

const hostAllowed = (hostname, allowed) => allowed.some(host =>
  hostname === host || hostname.endsWith('.' + host)
);

const isWithinRightsWindow = item => {
  const now = Date.now();
  if (item.validFrom && Date.parse(item.validFrom) > now) return false;
  if (item.validUntil && Date.parse(item.validUntil) <= now) return false;
  return true;
};

export async function createPartnerCatalog(dataDir) {
  const directory = path.join(dataDir, 'partner-catalog');
  await mkdir(directory, { recursive: true });
  const configFile = path.join(dataDir, 'partner-feed-config.json');
  const savedConfig = async () => { try { return JSON.parse(await readFile(configFile, 'utf8')); } catch { return {}; } };
  const providerConfig = async provider => {
    if (!isValidProvider(provider)) throw new Error('invalid_partner_id');
    const prefix = provider.toUpperCase().replace(/[^A-Z0-9]/g, '_');
    const saved = (await savedConfig())[provider] || {};
    return {
      feedUrl: process.env[prefix + '_CATALOG_FEED_URL'] || saved.feedUrl || '',
      apiToken: process.env[prefix + '_API_TOKEN'] || saved.apiToken || '',
      feedHosts: parseHosts(process.env[prefix + '_FEED_HOSTS'] || (saved.feedHosts || []).join(',')),
      streamHosts: parseHosts(process.env[prefix + '_STREAM_HOSTS'] || (saved.streamHosts || []).join(',')),
    };
  };

  async function all() {
    const entries = [];
    for (const filename of await readdir(directory)) {
      if (!filename.endsWith('.json')) continue;
      try {
        entries.push(JSON.parse(await readFile(path.join(directory, filename), 'utf8')));
      } catch {}
    }
    return entries;
  }

  async function status() {
    const entries = await all();
    const configured = Object.keys(await savedConfig()).filter(provider => isValidProvider(provider) && !RETIRED_PARTNERS.has(provider));
    const providers = [...new Set([...DEFAULT_PARTNERS, ...configured])].sort();
    const partnerStatuses = await Promise.all(providers.map(async provider => {
      const config = await providerConfig(provider);
      const providerItems = entries.filter(item => item.provider === provider);
      const feedConfigured = Boolean(config.feedUrl && config.apiToken && config.feedHosts.length);
      const playbackConfigured = config.streamHosts.length > 0;
      return {
        provider,
        feedConfigured,
        playbackConfigured,
        importedTitles: providerItems.length,
        playableFreeTitles: providerItems.filter(item =>
          ['AVOD', 'FVOD'].includes(item.businessModel) &&
          item.territories?.includes('BR') && isWithinRightsWindow(item)
        ).length,
      };
    }));
    // Only report distributor feeds that are actually configured in the
    // media service. Third-party embed pages are intentionally not advertised
    // as first-party playback integrations.
    return partnerStatuses.map(item => ({
      ...item,
      displayName: item.provider.replace(/_/g, ' ').replace(/\b\w/g, value => value.toUpperCase()),
      sourceType: 'partner_feed',
      registered: true,
      integrationConfigured: item.feedConfigured && item.playbackConfigured,
      feedRequired: true,
    }));
  }

  async function configure(provider, input) {
    assertActiveProvider(provider);
    if (!isValidProvider(provider)) throw new Error('invalid_partner_id');
    const feedUrl = String(input.feedUrl || '').trim();
    const apiToken = String(input.apiToken || '').trim();
    const feedHosts = parseHosts(Array.isArray(input.feedHosts) ? input.feedHosts.join(',') : String(input.feedHosts || ''));
    const streamHosts = parseHosts(Array.isArray(input.streamHosts) ? input.streamHosts.join(',') : String(input.streamHosts || ''));
    if (!feedUrl || !apiToken || !feedHosts.length || !streamHosts.length) throw new Error('feed_url_token_feed_hosts_and_stream_hosts_required');
    let parsed;
    try { parsed = new URL(feedUrl); } catch { throw new Error('valid_feed_url_required'); }
    if (parsed.protocol !== 'https:' || !hostAllowed(parsed.hostname.toLowerCase(), feedHosts)) throw new Error('feed_host_not_in_feed_allowlist');
    const current = await savedConfig();
    current[provider] = { feedUrl, apiToken, feedHosts, streamHosts, updatedAt: new Date().toISOString() };
    const temp = configFile + '.tmp';
    await writeFile(temp, JSON.stringify(current, null, 2), { mode: 0o600 });
    await rename(temp, configFile);
    return { provider, configured: true, feedHost: parsed.hostname, feedHosts, streamHosts };
  }

  // One portable manifest represents the complete partner catalogue.
  // Runtime storage remains one validated record per title.
  async function manifest() {
    const items = (await all()).filter(item => !RETIRED_PARTNERS.has(item.provider));
    return { schemaVersion: 1, generatedAt: new Date().toISOString(), items };
  }

  async function importManifest(body) {
    if (body?.schemaVersion !== 1 || !Array.isArray(body.items) || body.items.length > 5000) {
      throw new Error('catalog_manifest_schema_v1_items_required_max_5000');
    }
    const groups = new Map();
    for (const item of body.items) {
      const provider = String(item?.provider || '').toLowerCase();
      if (!isValidProvider(provider) || RETIRED_PARTNERS.has(provider)) throw new Error('valid_active_provider_required');
      if (!groups.has(provider)) groups.set(provider, []);
      const { provider: ignored, ...record } = item;
      groups.get(provider).push(record);
    }
    const results = [];
    for (const [provider, items] of groups) results.push(await ingest(provider, { items }));
    return { schemaVersion: 1, providers: results, received: body.items.length,
      imported: results.reduce((sum, result) => sum + result.imported, 0),
      rejected: results.reduce((sum, result) => sum + result.rejected, 0) };
  }

  async function adminItems() {
    return (await all()).filter(item => !RETIRED_PARTNERS.has(item.provider)).map(item => ({
      id: item.id, provider: item.provider, providerAssetId: item.providerAssetId,
      tmdbId: item.tmdbId, kind: item.kind, seasonNumber: item.seasonNumber,
      episodeNumber: item.episodeNumber, title: item.title, businessModel: item.businessModel,
      territories: item.territories, format: item.format, importedAt: item.importedAt,
      validFrom: item.validFrom, validUntil: item.validUntil,
    }));
  }

  async function ingest(provider, body) {
    assertActiveProvider(provider);
    if (!isValidProvider(provider)) throw new Error('invalid_partner_id');
    if (!Array.isArray(body?.items) || body.items.length === 0 || body.items.length > 5000) {
      throw new Error('items_array_required_max_5000');
    }

    const allowedHosts = (await providerConfig(provider)).streamHosts;
    if (allowedHosts.length === 0) throw new Error(provider + '_stream_hosts_not_configured');

    let imported = 0;
    let rejected = 0;
    const errors = [];
    for (let index = 0; index < body.items.length; index++) {
      const raw = body.items[index] || {};
      try {
        if (raw.rightsConfirmed !== true || typeof raw.rightsReference !== 'string' || !raw.rightsReference.trim()) {
          throw new Error('rights_confirmation_required');
        }
        const tmdbId = Number(raw.tmdbId);
        if (!Number.isSafeInteger(tmdbId) || tmdbId <= 0) throw new Error('valid_tmdb_id_required');
        if (!['movie', 'episode'].includes(raw.kind)) throw new Error('kind_must_be_movie_or_episode');
        const seasonNumber = raw.kind === 'episode' ? Number(raw.seasonNumber) : null;
        const episodeNumber = raw.kind === 'episode' ? Number(raw.episodeNumber) : null;
        if (raw.kind === 'episode' &&
            (!Number.isInteger(seasonNumber) || seasonNumber < 1 ||
             !Number.isInteger(episodeNumber) || episodeNumber < 1)) {
          throw new Error('episode_requires_season_and_episode');
        }
        if (typeof raw.title !== 'string' || !raw.title.trim() || raw.title.length > 300) {
          throw new Error('valid_title_required');
        }
        const model = String(raw.businessModel || '').toUpperCase();
        if (!MODELS.has(model)) throw new Error('businessModel_must_be_AVOD_SVOD_TVOD_or_FVOD');
        const territories = Array.isArray(raw.territories)
          ? [...new Set(raw.territories.map(value => String(value).toUpperCase()))]
          : [];
        if (!territories.includes('BR')) throw new Error('brazil_rights_required');
        const source = new URL(String(raw.playbackUrl || raw.fileUrl || raw.downloadUrl || ''));
        if (source.protocol !== 'https:' || !hostAllowed(source.hostname.toLowerCase(), allowedHosts)) {
          throw new Error('playback_host_not_allowlisted');
        }
        const sourcePath = source.pathname.toLowerCase();
        const inferredFormat = sourcePath.endsWith('.mp4') || sourcePath.endsWith('.m4v') ? 'mp4'
          : sourcePath.endsWith('.mpd') ? 'dash'
          : sourcePath.endsWith('.webm') ? 'webm'
          : 'hls';
        const format = String(raw.format || inferredFormat).toLowerCase();
        if (!['hls', 'mp4', 'dash', 'webm'].includes(format)) {
          throw new Error('format_must_be_hls_mp4_dash_or_webm');
        }
        const id = String(raw.id || (provider + '-' + tmdbId + '-' + (seasonNumber || 0) + '-' + (episodeNumber || 0)));
        if (!SAFE_ID.test(id)) throw new Error('invalid_asset_id');
        const validFrom = raw.validFrom ? new Date(raw.validFrom).toISOString() : null;
        const validUntil = raw.validUntil ? new Date(raw.validUntil).toISOString() : null;
        if (validFrom && validUntil && Date.parse(validUntil) <= Date.parse(validFrom)) {
          throw new Error('invalid_rights_window');
        }
        const item = {
          id, provider, providerAssetId: String(raw.providerAssetId || id).slice(0, 200),
          tmdbId, kind: raw.kind, seasonNumber, episodeNumber,
          title: raw.title.trim(), synopsis: String(raw.synopsis || '').slice(0, 4000),
          quality: String(raw.quality || raw.videoQuality || raw.sourceQuality || '')
            .trim().replace(/[^\\p{L}\\p{N} ._-]/gu, '').slice(0, 40) || null,
          posterUrl: String(raw.posterUrl || '').slice(0, 2000),
          audioLanguages: Array.isArray(raw.audioLanguages) ? raw.audioLanguages.slice(0, 20) : [],
          subtitleLanguages: Array.isArray(raw.subtitleLanguages) ? raw.subtitleLanguages.slice(0, 20) : [],
          businessModel: model, territories, format, playbackUrl: source.toString(),
          rightsReference: raw.rightsReference.trim().slice(0, 2000),
          validFrom, validUntil, importedAt: new Date().toISOString(),
        };
        const temp = path.join(directory, id + '.tmp');
        const target = path.join(directory, id + '.json');
        await writeFile(temp, JSON.stringify(item, null, 2), { flag: 'w' });
        await rename(temp, target);
        imported++;
      } catch (error) {
        rejected++;
        if (errors.length < 25) errors.push({ index, error: String(error.message || error) });
      }
    }
    return { provider, received: body.items.length, imported, rejected, errors };
  }

  async function sync(provider) {
    assertActiveProvider(provider);
    if (!isValidProvider(provider)) throw new Error('invalid_partner_id');
    const config = await providerConfig(provider);
    const feedUrl = config.feedUrl;
    const token = config.apiToken;
    const allowedFeedHosts = config.feedHosts;
    if (!feedUrl || !token || allowedFeedHosts.length === 0) {
      throw new Error(provider + '_feed_url_token_and_feed_hosts_required');
    }
    const url = new URL(feedUrl);
    if (url.protocol !== 'https:' || !hostAllowed(url.hostname.toLowerCase(), allowedFeedHosts)) {
      throw new Error(provider + '_feed_host_not_allowlisted');
    }
    const response = await fetch(url, {
      method: 'GET',
      headers: { accept: 'application/json', authorization: 'Bearer ' + token },
      redirect: 'error',
      signal: AbortSignal.timeout(30000),
    });
    if (!response.ok) throw new Error(provider + '_feed_http_' + response.status);
    const body = await response.json();
    return ingest(provider, body);
  }

  async function publicItems() {
    const partnerItems = (await all()).filter(item =>
      !RETIRED_PARTNERS.has(item.provider) && item.territories?.includes('BR') && isWithinRightsWindow(item)
    ).map(item => ({
      id: item.id, provider: item.provider, providerAssetId: item.providerAssetId,
      tmdbId: item.tmdbId, kind: item.kind, seasonNumber: item.seasonNumber,
      episodeNumber: item.episodeNumber, title: item.title, synopsis: item.synopsis,
      posterUrl: item.posterUrl, quality: item.quality || null, audioLanguages: item.audioLanguages,
      subtitleLanguages: item.subtitleLanguages, businessModel: item.businessModel, format: item.format,
      territories: item.territories, validFrom: item.validFrom, validUntil: item.validUntil,
      playableInPublicPlayer: ['AVOD', 'FVOD'].includes(item.businessModel),
    }));
    return [...PUBLIC_DOMAIN_FILMS.filter(item => item.playableInPublicPlayer), ...partnerItems];
  }

  async function resolvePlaybackCandidates({ tmdbId, kind, seasonNumber, episodeNumber, territory = 'BR' }) {
    const matchesTitle = item => item.tmdbId === Number(tmdbId) &&
      item.kind === kind &&
      (kind === 'movie' || (item.seasonNumber === Number(seasonNumber) && item.episodeNumber === Number(episodeNumber))) &&
      item.territories?.includes(String(territory).toUpperCase()) &&
      isWithinRightsWindow(item);
    // Public-domain archive assets are first-party catalogue entries, not partner
    // AVOD/FVOD feeds. Keep them in the same resolver so the public playback
    // endpoint can redirect the native player to the verified direct media file.
    const publicDomainCandidates = PUBLIC_DOMAIN_FILMS
      .filter(item => item.playableInPublicPlayer && item.playbackUrl && matchesTitle(item))
      .map(item => ({ ...item, importedAt: '1970-01-01T00:00:00.000Z' }));
    const partnerCandidates = (await all()).filter(item =>
      !RETIRED_PARTNERS.has(item.provider) && matchesTitle(item) &&
      ['AVOD', 'FVOD'].includes(item.businessModel)
    );
    const candidates = [...publicDomainCandidates, ...partnerCandidates];
    candidates.sort((a, b) => {
      const ptA = a.audioLanguages?.some(x => /^pt-BR$/i.test(String(x))) ? 1 : 0;
      const ptB = b.audioLanguages?.some(x => /^pt-BR$/i.test(String(x))) ? 1 : 0;
      return ptB - ptA || Date.parse(b.importedAt || 0) - Date.parse(a.importedAt || 0);
    });
    return candidates.map(item => ({
      id: item.id, provider: item.provider, title: item.title, format: item.format,
      quality: item.quality || null,
      audioLanguages: item.audioLanguages || [], subtitleLanguages: item.subtitleLanguages || [],
      playbackUrl: item.playbackUrl, importedAt: item.importedAt,
    }));
  }

  // Do not preflight partner URLs with HEAD/Range requests. Several valid
  // providers reject HEAD, require signed redirects, or return non-standard
  // content types even though their playback URL works in the player. A
  // transport probe incorrectly hid working sources from the title screen.
  // Rights, territory and validity are checked by resolvePlaybackCandidates.
  async function discoverPlayableSources(input) {
    const candidates = await resolvePlaybackCandidates(input);
    return candidates.map(candidate => ({
      id: candidate.id,
      provider: candidate.provider,
      title: candidate.title,
      format: candidate.format,
      quality: candidate.quality || null,
      audioLanguages: candidate.audioLanguages,
      subtitleLanguages: candidate.subtitleLanguages,
    }));
  }

  async function resolvePlayback(input) {
    return (await resolvePlaybackCandidates(input))[0]?.playbackUrl || null;
  }


  // Keep the legacy single-source resolver compatible with providers that
  // do not support HEAD or unauthenticated range probes. The catalog has
  // already enforced rights, territory, format and the validity window.
  async function discoverPlayableSource(input) {
    const candidate = (await resolvePlaybackCandidates(input))[0];
    return candidate ? { ...candidate, health: { available: true, status: null, contentType: null, checked: false } } : null;
  }

  return { configure, adminItems, manifest, importManifest, ingest, sync, status, publicItems, resolvePlayback, resolvePlaybackCandidates, discoverPlayableSource, discoverPlayableSources };
}
