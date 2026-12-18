const MAX_ITEMS = 100;
const TYPES = new Set(['movie', 'tv']);

function cleanText(value, max = 2000) {
  return typeof value === 'string' ? value.trim().slice(0, max) : '';
}

function normalizeAdultItem(raw) {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null;
  const providerId = cleanText(raw.providerId, 160);
  const title = cleanText(raw.title, 300);
  const type = cleanText(raw.type, 8);
  const territories = Array.isArray(raw.territories) ? raw.territories.map(x => String(x).toUpperCase()) : [];
  const rightsCleared = raw.rightsCleared === true;
  const category = raw.contentCategory === 'explicit_adult';
  if (!providerId || !title || !TYPES.has(type) || !rightsCleared || !category || !territories.includes('BR')) return null;
  const posterUrl = cleanText(raw.posterUrl, 2000);
  if (posterUrl) {
    try { if (new URL(posterUrl).protocol !== 'https:') return null; } catch { return null; }
  }
  return {
    providerId, title, type,
    synopsis: cleanText(raw.synopsis, 4000),
    posterUrl: posterUrl || null,
    contentCategory: 'explicit_adult',
    rightsCleared: true,
    territories: ['BR'],
    businessModels: Array.isArray(raw.businessModels) ? raw.businessModels.map(x => String(x).toUpperCase()).filter(x => ['SVOD','TVOD','AVOD','FVOD'].includes(x)) : [],
    audioLanguages: Array.isArray(raw.audioLanguages) ? raw.audioLanguages.slice(0, 20).map(x => cleanText(x, 32)).filter(Boolean) : [],
    subtitleLanguages: Array.isArray(raw.subtitleLanguages) ? raw.subtitleLanguages.slice(0, 20).map(x => cleanText(x, 32)).filter(Boolean) : [],
  };
}

export async function getLicensedAdultCatalog({ type, page = 1, query = '' } = {}, env = process.env) {
  if (env.ADULT_PROVIDER_BR_RIGHTS_CONFIRMED !== 'true' ||
      !env.ADULT_PROVIDER_API_URL || !env.ADULT_PROVIDER_API_TOKEN) {
    return { configured: false, status: 'awaiting_licensed_provider', territory: 'BR', items: [] };
  }
  let base;
  try { base = new URL(env.ADULT_PROVIDER_API_URL); } catch { throw new Error('adult_provider_api_url_invalid'); }
  if (base.protocol !== 'https:') throw new Error('adult_provider_api_must_use_https');
  if (!TYPES.has(type)) throw new Error('adult_catalog_type_invalid');
  const url = new URL('/v1/catalog', base);
  url.searchParams.set('territory', 'BR');
  url.searchParams.set('type', type);
  url.searchParams.set('page', String(Math.max(1, Math.min(10000, Number(page) || 1))));
  if (query.trim()) url.searchParams.set('query', query.trim().slice(0, 120));
  const response = await fetch(url, {
    headers: { accept: 'application/json', authorization: 'Bearer ' + env.ADULT_PROVIDER_API_TOKEN },
    signal: AbortSignal.timeout(10000),
  });
  if (!response.ok) throw new Error('adult_provider_http_' + response.status);
  const payload = await response.json();
  const sourceItems = Array.isArray(payload?.items) ? payload.items : [];
  const items = sourceItems.slice(0, MAX_ITEMS).map(normalizeAdultItem).filter(Boolean);
  return {
    configured: true,
    status: 'connected',
    territory: 'BR',
    page: Number.isInteger(payload.page) ? payload.page : Math.max(1, Number(page) || 1),
    totalPages: Number.isInteger(payload.totalPages) ? payload.totalPages : 1,
    items,
  };
}

export { normalizeAdultItem };
