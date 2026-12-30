import { createServer } from 'node:http';
import { createReadStream, createWriteStream } from 'node:fs';
import { mkdir, readFile, writeFile, rename, rm, stat } from 'node:fs/promises';
import { spawn } from 'node:child_process';
import { createHmac, timingSafeEqual, randomUUID } from 'node:crypto';
import { pipeline } from 'node:stream/promises';
import path from 'node:path';
import { createPartnerCatalog } from './partner-catalog.mjs';
import { buildHlsPackaging, inspectAudioTracks, rewriteHlsManifest } from './audio-tracks.mjs';
import { validateHlsOutput } from './hls-validation.mjs';
import { searchOpenArchive } from './open-library-discovery.mjs';
import { analyzeStreamManifest } from './stream-analysis.mjs';
import { resolveViewer } from './viewer-access.mjs';
import { discoverStreamBetterAudioSources } from './streambetter-audio.mjs';


const SAFE_ID = /^[a-f0-9-]{36}$/i;
const MODELS = new Set(['AVOD', 'FVOD', 'SVOD', 'TVOD']);

async function createRightsRegistry(dataDir) {
  const directory = path.join(dataDir, 'rights');
  await mkdir(directory, { recursive: true });
  const file = path.join(directory, 'submissions.json');
  const load = async () => { try { return JSON.parse(await readFile(file, 'utf8')); } catch { return []; } };
  const save = async items => {
    const tmp = file + '.tmp';
    await writeFile(tmp, JSON.stringify(items, null, 2), { mode: 0o600 });
    await rename(tmp, file);
  };
  const clean = item => ({
    id: item.id, title: item.title, kind: item.kind, creatorName: item.creatorName,
    contactEmail: item.contactEmail, company: item.company, synopsis: item.synopsis,
    releaseYear: item.releaseYear, runtimeMinutes: item.runtimeMinutes,
    rightsHolder: item.rightsHolder, rightsBasis: item.rightsBasis,
    evidenceUrl: item.evidenceUrl, contractReference: item.contractReference,
    territories: item.territories, businessModels: item.businessModels,
    validFrom: item.validFrom, validUntil: item.validUntil, exclusive: item.exclusive,
    audioLanguages: item.audioLanguages, subtitleLanguages: item.subtitleLanguages,
    status: item.status, createdAt: item.createdAt, reviewedAt: item.reviewedAt,
    reviewNote: item.reviewNote, linkedAssetId: item.linkedAssetId,
  });
  async function submit(input) {
    const required = ['title','creatorName','contactEmail','rightsHolder','rightsBasis','evidenceUrl'];
    for (const key of required) if (typeof input?.[key] !== 'string' || !input[key].trim()) throw new Error(key + '_required');
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(input.contactEmail)) throw new Error('valid_contact_email_required');
    if (!['movie','episode'].includes(input.kind)) throw new Error('kind_must_be_movie_or_episode');
    let evidence;
    try { evidence = new URL(input.evidenceUrl); } catch { throw new Error('valid_evidence_url_required'); }
    if (evidence.protocol !== 'https:') throw new Error('evidence_url_must_use_https');
    const territories = [...new Set((Array.isArray(input.territories) ? input.territories : []).map(x => String(x).toUpperCase()))];
    if (!territories.includes('BR')) throw new Error('brazil_territory_required');
    const businessModels = [...new Set((Array.isArray(input.businessModels) ? input.businessModels : []).map(x => String(x).toUpperCase()))];
    if (!businessModels.length || businessModels.some(x => !MODELS.has(x))) throw new Error('valid_business_models_required');
    const validFrom = input.validFrom ? new Date(input.validFrom).toISOString() : null;
    const validUntil = input.validUntil ? new Date(input.validUntil).toISOString() : null;
    if (validFrom && validUntil && Date.parse(validUntil) <= Date.parse(validFrom)) throw new Error('invalid_rights_window');
    const item = {
      id: randomUUID(), title: input.title.trim().slice(0,300), kind: input.kind,
      creatorName: input.creatorName.trim().slice(0,200), contactEmail: input.contactEmail.trim().slice(0,254),
      company: String(input.company || '').trim().slice(0,200), synopsis: String(input.synopsis || '').slice(0,4000),
      releaseYear: Number.isInteger(Number(input.releaseYear)) ? Number(input.releaseYear) : null,
      runtimeMinutes: Number.isFinite(Number(input.runtimeMinutes)) ? Number(input.runtimeMinutes) : null,
      rightsHolder: input.rightsHolder.trim().slice(0,300), rightsBasis: input.rightsBasis.trim().slice(0,100),
      evidenceUrl: evidence.toString(), contractReference: String(input.contractReference || '').trim().slice(0,500),
      territories, businessModels, validFrom, validUntil, exclusive: input.exclusive === true,
      audioLanguages: Array.isArray(input.audioLanguages) ? input.audioLanguages.slice(0,20) : [],
      subtitleLanguages: Array.isArray(input.subtitleLanguages) ? input.subtitleLanguages.slice(0,20) : [],
      declarationAccepted: input.declarationAccepted === true, status: 'pending_review',
      createdAt: new Date().toISOString(), reviewedAt: null, reviewNote: null, linkedAssetId: null,
    };
    if (!item.declarationAccepted) throw new Error('rights_declaration_required');
    const items = await load(); items.push(item); await save(items);
    return clean(item);
  }
  async function list() { return (await load()).map(clean).sort((a,b) => b.createdAt.localeCompare(a.createdAt)); }
  async function get(id) { if (!SAFE_ID.test(id)) return null; return (await load()).find(x => x.id === id) || null; }
  async function review(id, decision, note = '') {
    if (!SAFE_ID.test(id)) throw new Error('invalid_submission_id');
    if (!['approved','rejected','needs_changes'].includes(decision)) throw new Error('invalid_review_decision');
    const items = await load(); const item = items.find(x => x.id === id);
    if (!item) throw new Error('submission_not_found');
    if (item.status !== 'pending_review' && item.status !== 'needs_changes') throw new Error('submission_already_reviewed');
    if (decision === 'approved' && (!item.declarationAccepted || !item.territories.includes('BR') || !item.evidenceUrl)) throw new Error('rights_evidence_incomplete');
    item.status = decision; item.reviewedAt = new Date().toISOString(); item.reviewNote = String(note).slice(0,2000);
    await save(items); return clean(item);
  }
  async function assertApproved(id) {
    const item = await get(id);
    if (!item || item.status !== 'approved') throw new Error('approved_rights_submission_required');
    if (item.validFrom && Date.parse(item.validFrom) > Date.now()) throw new Error('rights_window_not_started');
    if (item.validUntil && Date.parse(item.validUntil) <= Date.now()) throw new Error('rights_window_expired');
    return clean(item);
  }
  async function linkAsset(id, assetId) {
    const items = await load(); const item = items.find(x => x.id === id);
    if (!item || item.status !== 'approved') throw new Error('approved_rights_submission_required');
    item.linkedAssetId = assetId; await save(items); return clean(item);
  }
  async function isPublishable(id, model = 'AVOD') {
    try { const item = await assertApproved(id); return (model === 'PUBLIC_FREE' ? item.businessModels.some(x => ['AVOD','FVOD'].includes(x)) : item.businessModels.includes(model)) && item.territories.includes('BR'); }
    catch { return false; }
  }
  return { submit, list, get, review, assertApproved, linkAsset, isPublishable };
}


const PORT = Number(process.env.PORT || 8080);
const DATA_DIR = path.resolve(process.env.DATA_DIR || './data');
const MEDIA_DIR = path.join(DATA_DIR, 'media');
const TMP_DIR = path.join(DATA_DIR, 'tmp');
const ADMIN_TOKEN = process.env.ADMIN_TOKEN || '';
const SIGNING_SECRET = process.env.SIGNING_SECRET || '';
const PUBLIC_BASE_URL = (process.env.PUBLIC_BASE_URL || '').replace(/\/$/, '');
const TOKEN_TTL_SECONDS = Number(process.env.TOKEN_TTL_SECONDS || 900);
const playbackTelemetry = {
  startedAt: new Date().toISOString(),
  windowStartedAt: Date.now(),
  requestsInWindow: 0,
  counts: Object.create(null),
  bySource: Object.create(null),
  recent: [],
};
const PLAYBACK_EVENTS = new Set([
  'watch_load_started',
  'watch_load_failed',
  'player_source_selected',
  'player_source_switch',
  'player_source_failed',
  'player_all_sources_failed',
  'episode_changed',
  'trailer_selected',
]);

const MAX_UPLOAD_BYTES = Number(process.env.MAX_UPLOAD_BYTES || 20 * 1024 * 1024 * 1024);
const FFMPEG = process.env.FFMPEG_PATH || 'ffmpeg';
const FFPROBE = process.env.FFPROBE_PATH || 'ffprobe';

if (!ADMIN_TOKEN || ADMIN_TOKEN.length < 24) throw new Error('ADMIN_TOKEN must contain at least 24 characters');
if (!SIGNING_SECRET || SIGNING_SECRET.length < 32) throw new Error('SIGNING_SECRET must contain at least 32 characters');
if (!PUBLIC_BASE_URL) throw new Error('PUBLIC_BASE_URL is required (for example https://media.example.com)');

await Promise.all([mkdir(MEDIA_DIR, { recursive: true }), mkdir(TMP_DIR, { recursive: true })]);
const partnerCatalog = await createPartnerCatalog(DATA_DIR);
const rightsRegistry = await createRightsRegistry(DATA_DIR);

const DEMO_DIR = path.resolve(process.env.DEMO_DIR || './demo');

const CORS_HEADERS = {
  'access-control-allow-origin': '*',
  'access-control-allow-headers': 'authorization, apikey, content-type',
  'access-control-allow-methods': 'GET, POST, PUT, OPTIONS',
};
const json = (res, status, value, headers = {}) => {
  res.writeHead(status, {
    'content-type': 'application/json; charset=utf-8',
    'cache-control': 'no-store',
    ...CORS_HEADERS,
    ...headers,
  });
  res.end(JSON.stringify(value));
};
const safeId = value => /^[a-zA-Z0-9_-]{3,80}$/.test(value);
const assetDir = id => path.join(MEDIA_DIR, id);
const publicPrefix = item => item.kind === 'movie'
  ? '/v1/public/movie/' + item.tmdbId + '/'
  : '/v1/public/tv/' + item.tmdbId + '/' + item.seasonNumber + '/' + item.episodeNumber + '/';
const metadataPath = id => path.join(assetDir(id), 'asset.json');
const isAdmin = req => {
  const header = req.headers.authorization || '';
  const supplied = header.startsWith('Bearer ') ? header.slice(7) : '';
  const a = Buffer.from(supplied), b = Buffer.from(ADMIN_TOKEN);
  return a.length === b.length && timingSafeEqual(a, b);
};
const sign = (id, expires) => createHmac('sha256', SIGNING_SECRET).update(id + ':' + expires).digest('hex');
const validSignature = (id, expires, signature) => {
  if (!/^\d+$/.test(expires || '') || Number(expires) < Math.floor(Date.now() / 1000)) return false;
  const expected = Buffer.from(sign(id, expires), 'hex');
  const actual = Buffer.from(signature || '', 'hex');
  return actual.length === expected.length && timingSafeEqual(actual, expected);
};
const playbackUrl = (id, relativePath, expires, signature) =>
  PUBLIC_BASE_URL + '/v1/play/' + encodeURIComponent(id) + '/' +
  relativePath.split('/').map(encodeURIComponent).join('/') +
  '?expires=' + expires + '&sig=' + signature;
const readJson = async file => JSON.parse(await readFile(file, 'utf8'));
const run = (command, args) => new Promise((resolve, reject) => {
  const child = spawn(command, args, { stdio: ['ignore', 'ignore', 'pipe'] });
  let stderr = '';
  child.stderr.on('data', chunk => { stderr += chunk.toString(); if (stderr.length > 12000) stderr = stderr.slice(-12000); });
  child.on('error', reject);
  child.on('close', code => code === 0 ? resolve() : reject(new Error(stderr || command + ' exited ' + code)));
});
const sendFile = async (res, file, contentType) => {
  const info = await stat(file);
  res.writeHead(200, { 'content-type': contentType, 'content-length': info.size, 'cache-control': 'private, max-age=60', 'x-content-type-options': 'nosniff', 'access-control-allow-origin': '*' });
  createReadStream(file).pipe(res);
};

async function handle(req, res) {
  const url = new URL(req.url, PUBLIC_BASE_URL);
  if (req.method === 'OPTIONS') {
    res.writeHead(204, CORS_HEADERS);
    return res.end();
  }
  if (req.method === 'GET' && url.pathname === '/admin/media') {
    res.writeHead(200, { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'no-store', 'x-content-type-options': 'nosniff' });
    return res.end(`<!doctype html><html lang="pt-BR"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>TelaViva · Ingestão de mídia</title><style>
      body{font:16px system-ui;background:#10131a;color:#eef2f7;margin:0;padding:20px}main{max-width:760px;margin:auto}section{background:#1b2230;border:1px solid #344054;border-radius:14px;padding:18px;margin:14px 0}input,select,button{font:inherit;padding:11px;border-radius:8px;border:1px solid #596579;background:#101722;color:#fff;box-sizing:border-box;width:100%;margin:5px 0 12px}button{cursor:pointer;background:#315bd6;border:0}small,#status{color:#b7c6da;white-space:pre-wrap}.grid{display:grid;grid-template-columns:1fr 1fr;gap:12px}@media(max-width:560px){.grid{grid-template-columns:1fr}}
      </style><main><h1>TelaViva · Ingestão de mídia</h1><p>Cadastre um título com autorização interna aprovada e envie o arquivo original. O servidor analisa o vídeo e gera HLS para o player.</p>
      <section><label>Token administrativo<input id="token" type="password" autocomplete="off"></label><small>Usado apenas nesta sessão.</small></section>
      <section><h2>1. Cadastro do título</h2><label>ID da autorização aprovada<input id="rights" placeholder="UUID da submissão aprovada"></label><label>Título<input id="title" maxlength="300"></label><div class="grid"><label>Tipo<select id="kind"><option value="movie">Filme</option><option value="episode">Episódio</option></select></label><label>TMDB ID<input id="tmdb" type="number" min="1"></label><label>Temporada (episódio)<input id="season" type="number" min="1"></label><label>Episódio<input id="episode" type="number" min="1"></label></div><button id="register">Cadastrar título</button><small id="asset">Nenhum título cadastrado.</small></section>
      <section><h2>2. Arquivo de vídeo</h2><input id="file" type="file" accept="video/*,.mkv,.mov,.mp4,.webm,.avi,.m4v,.ts"><button id="upload" disabled>Enviar e processar mídia</button><div id="status">Aguardando cadastro.</div></section>
      <p><a href="/admin" style="color:#9bb8ff">Voltar à administração</a></p></main><script>
      const el=id=>document.getElementById(id);let assetId=null;
      const headers=()=>({Authorization:'Bearer '+el('token').value});
      async function request(path,method,body){const r=await fetch(path,{method,headers:{...headers(),'Content-Type':'application/json'},body:JSON.stringify(body)});const j=await r.json();if(!r.ok)throw Error(j.error||'HTTP '+r.status);return j}
      el('register').onclick=async()=>{try{el('asset').textContent='Cadastrando...';const body={rightsSubmissionId:el('rights').value.trim(),title:el('title').value.trim(),kind:el('kind').value,tmdbId:Number(el('tmdb').value),seasonNumber:Number(el('season').value),episodeNumber:Number(el('episode').value)};const j=await request('/v1/admin/assets/'+crypto.randomUUID(),'POST',body);assetId=j.asset.id;el('asset').textContent='Cadastro criado: '+assetId;el('upload').disabled=false;el('status').textContent='Selecione o arquivo original.'}catch(e){el('asset').textContent='Erro: '+e.message}};
      el('upload').onclick=async()=>{const file=el('file').files[0];if(!assetId||!file)return;el('upload').disabled=true;el('status').textContent='Enviando '+file.name+' ('+file.size+' bytes)...';try{const r=await fetch('/v1/admin/assets/'+assetId+'/source',{method:'PUT',headers:headers(),body:file});const j=await r.json();if(!r.ok)throw Error(j.detail||j.error||'HTTP '+r.status);el('status').textContent='Processamento concluído. Estado: '+j.asset.status+'\nDuração: '+Math.round(j.asset.durationSeconds)+' s\nRota HLS: '+j.playback+'\nO catálogo público depende das regras internas de publicação.'}catch(e){el('status').textContent='Falha: '+e.message;el('upload').disabled=false}};
      </script></html>`);
  }
  if (req.method === 'GET' && url.pathname === '/admin') {
    res.writeHead(200, { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'no-store', 'x-content-type-options': 'nosniff' });
    return res.end(`<!doctype html><html lang="pt-BR"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>TelaViva · Administração de fontes</title><style>
      body{font:16px system-ui;background:#10131a;color:#eef2f7;margin:0;padding:24px}main{max-width:980px;margin:auto}section{background:#1b2230;border:1px solid #344054;border-radius:14px;padding:18px;margin:16px 0}input,button{font:inherit;padding:11px;border-radius:8px;border:1px solid #596579;background:#101722;color:#fff;max-width:100%;box-sizing:border-box}input{width:100%;margin:5px 0 12px}button{cursor:pointer;background:#315bd6;border:0;margin:4px 6px 4px 0}small,.muted{color:#aab6c8}.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(260px,1fr));gap:12px}.item{padding:12px;border-bottom:1px solid #344054}#status{white-space:pre-wrap;color:#b7d6ff}
      </style><main><h1>TelaViva · Administração</h1><p class="muted"><a href="/admin/media" style="color:#9bb8ff">Ingestão de filmes e episódios</a> · <a href="/admin/rights" style="color:#9bb8ff">Análise de autorizações</a></p><p class="muted">Configure os feeds de parceiros, sincronize os catálogos e acompanhe os títulos importados.</p>
      <section><label>Token administrativo <input id="token" type="password" autocomplete="off" placeholder="ADMIN_TOKEN"></label><small>O token fica apenas nesta sessão da página e não é gravado no navegador.</small></section>
      <div class="grid"><section><h2>SOFA DGTL</h2><label>URL do feed<input id="sofa_dgtl-url" placeholder="Fornecida pela distribuidora"></label><label>Token/API<input id="sofa_dgtl-token" type="password"></label><label>Hosts do feed<input id="sofa_dgtl-feed-hosts"></label><label>Hosts de reprodução/CDN<input id="sofa_dgtl-stream-hosts"></label><button onclick="save('sofa_dgtl')">Salvar feed SOFA DGTL</button><button onclick="sync('sofa_dgtl')">Sincronizar</button></section><section><h2>Encripta</h2><label>URL do feed<input id="encripta-url" placeholder="Fornecida pela distribuidora"></label><label>Token/API<input id="encripta-token" type="password"></label><label>Hosts do feed<input id="encripta-feed-hosts"></label><label>Hosts de reprodução/CDN<input id="encripta-stream-hosts"></label><button onclick="save('encripta')">Salvar feed Encripta</button><button onclick="sync('encripta')">Sincronizar</button></section><section><h2>Box Brazil / Media Mundus</h2><label>URL do feed<input id="box_brazil-url" placeholder="Fornecida pela distribuidora"></label><label>Token/API<input id="box_brazil-token" type="password"></label><label>Hosts do feed<input id="box_brazil-feed-hosts"></label><label>Hosts de reprodução/CDN<input id="box_brazil-stream-hosts"></label><button onclick="save('box_brazil')">Salvar feed Box Brazil</button><button onclick="sync('box_brazil')">Sincronizar</button></section><section><h2>Sato Company</h2><label>URL do feed<input id="sato_company-url" placeholder="Fornecida pela distribuidora"></label><label>Token/API<input id="sato_company-token" type="password"></label><label>Hosts do feed<input id="sato_company-feed-hosts"></label><label>Hosts de reprodução/CDN<input id="sato_company-stream-hosts"></label><button onclick="save('sato_company')">Salvar feed Sato</button><button onclick="sync('sato_company')">Sincronizar</button></section><section><h2>Synapse Distribution</h2><label>URL do feed<input id="synapse_distribution-url" placeholder="Fornecida pela distribuidora"></label><label>Token/API<input id="synapse_distribution-token" type="password"></label><label>Hosts do feed<input id="synapse_distribution-feed-hosts"></label><label>Hosts de reprodução/CDN<input id="synapse_distribution-stream-hosts"></label><button onclick="save('synapse_distribution')">Salvar feed Synapse</button><button onclick="sync('synapse_distribution')">Sincronizar</button></section></div><section><h2>Adicionar qualquer parceiro autorizado</h2><label>Identificador do serviço<input id="custom-id" placeholder="ex.: pluto-tv, plex, jellyfin"></label><label>URL HTTPS do feed<input id="custom-url" placeholder="https://parceiro.exemplo/catalog.json"></label><label>Token/API<input id="custom-token" type="password" autocomplete="off"></label><label>Hosts permitidos do feed<input id="custom-feed-hosts" placeholder="feed.exemplo.com"></label><label>Hosts permitidos de reprodução/CDN<input id="custom-stream-hosts" placeholder="cdn.exemplo.com"></label><button onclick="saveCustom()">Salvar parceiro</button><button onclick="syncCustom()">Sincronizar parceiro</button><p class="muted">Use apenas credenciais, feeds, URLs de reprodução e títulos licenciados fornecidos pelo próprio serviço. O identificador deve conter letras minúsculas, números, hífen ou sublinhado.</p></section>
      <section><h2>Estado das fontes</h2><button onclick="refresh()">Atualizar estado</button><div id="status" class="muted">Aguardando autenticação.</div></section>
      <section><h2>Títulos importados</h2><button onclick="titles()">Carregar títulos</button><div id="titles"></div></section></main>
      <script>
      const el=id=>document.getElementById(id), auth=()=>({Authorization:'Bearer '+el('token').value});
      async function call(path,method='GET',body){const r=await fetch(path,{method,headers:{...auth(),...(body?{'Content-Type':'application/json'}:{})},body:body?JSON.stringify(body):undefined});const j=await r.json();if(!r.ok)throw Error(j.error||('HTTP '+r.status));return j}
      async function save(p){try{const v=id=>el(p+'-'+id).value.trim();const r=await call('/v1/admin/partners/'+p+'/config','POST',{feedUrl:v('url'),apiToken:v('token'),feedHosts:v('feed-hosts').split(',').map(x=>x.trim()).filter(Boolean),streamHosts:v('stream-hosts').split(',').map(x=>x.trim()).filter(Boolean)});el('status').textContent='Feed '+p+' salvo. Host: '+r.feedHost;await refresh()}catch(e){el('status').textContent='Erro: '+e.message}}
      async function saveCustom(){const p=el('custom-id').value.trim().toLowerCase();try{const v=id=>el('custom-'+id).value.trim();const r=await call('/v1/admin/partners/'+encodeURIComponent(p)+'/config','POST',{feedUrl:v('url'),apiToken:v('token'),feedHosts:v('feed-hosts').split(',').map(x=>x.trim()).filter(Boolean),streamHosts:v('stream-hosts').split(',').map(x=>x.trim()).filter(Boolean)});el('status').textContent='Parceiro '+p+' configurado. Host: '+r.feedHost;await refresh()}catch(e){el('status').textContent='Erro: '+e.message}}
      async function syncCustom(){const p=el('custom-id').value.trim().toLowerCase();try{const r=await call('/v1/admin/partners/'+encodeURIComponent(p)+'/sync','POST',{});el('status').textContent=JSON.stringify(r,null,2);await refresh();await titles()}catch(e){el('status').textContent='Erro: '+e.message}}
      async function sync(p){try{const r=await call('/v1/admin/partners/'+p+'/sync','POST',{});el('status').textContent=JSON.stringify(r,null,2);await refresh();await titles()}catch(e){el('status').textContent='Erro: '+e.message}}
      async function refresh(){try{const r=await fetch('/v1/partners/status').then(x=>x.json());el('status').textContent=JSON.stringify(r.providers,null,2)}catch(e){el('status').textContent='Erro: '+e.message}}
      async function titles(){try{const r=await call('/v1/admin/partners/titles');const root=el('titles');root.replaceChildren();if(!r.items.length){root.textContent='Nenhum título importado ainda.';return}for(const item of r.items){const d=document.createElement('div');d.className='item';d.textContent=item.title+' · '+item.provider.toUpperCase()+' · TMDB '+item.tmdbId+' · '+item.businessModel+' · '+item.format;root.appendChild(d)}}catch(e){el('titles').textContent='Erro: '+e.message}}
      </script></html>`);
  }
  if (req.method === 'GET' && url.pathname === '/creators') {
    res.writeHead(200, { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'no-store', 'x-content-type-options': 'nosniff' });
    return res.end(`<!doctype html><html lang="pt-BR"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>TelaViva · Envie sua obra</title><style>
      *{box-sizing:border-box}body{margin:0;background:#0b1020;color:#f4f6fb;font:16px system-ui;padding:24px}main{max-width:760px;margin:auto}header{padding:28px 0}h1{font-size:clamp(30px,6vw,48px);margin:8px 0}p{color:#aebbd0;line-height:1.55}.panel{background:#151e31;border:1px solid #2d3a53;border-radius:16px;padding:22px;margin:18px 0}.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(220px,1fr));gap:12px}label{display:block;font-size:14px;color:#c8d2e2;margin:10px 0}input,select,textarea{display:block;width:100%;margin-top:6px;padding:12px;border-radius:9px;border:1px solid #42516c;background:#0d1526;color:#fff;font:inherit}textarea{min-height:90px}button{background:#e9b85b;color:#17130b;border:0;border-radius:9px;padding:13px 18px;font-weight:700;font:inherit;cursor:pointer}small{color:#91a0b8}#result{white-space:pre-wrap;overflow-wrap:anywhere;color:#c8e5ff}
      </style><main><header><div style="letter-spacing:4px;color:#e9b85b">TELAVIVA ORIGINALS & CRIADORES</div><h1>Sua obra pode chegar ao TelaViva.</h1><p>Envie os dados do filme ou episódio e a documentação que demonstra seus direitos. O portal está em preparação. O recebimento de propostas será liberado após a configuração de armazenamento persistente; não envie documentos ou dados pessoais nesta etapa.</p></header>
      <form id="form" class="panel"><div class="grid">
      <label>Nome da obra *<input name="title" required maxlength="300"></label><label>Tipo *<select name="kind"><option value="movie">Filme</option><option value="episode">Episódio</option></select></label>
      <label>Nome do criador/produtora *<input name="creatorName" required></label><label>E-mail de contato *<input name="contactEmail" type="email" required></label>
      <label>Empresa (opcional)<input name="company"></label><label>Titular dos direitos *<input name="rightsHolder" required></label>
      <label>Base dos direitos *<select name="rightsBasis"><option value="owner">Sou o titular</option><option value="exclusive_license">Licença exclusiva</option><option value="non_exclusive_license">Licença não exclusiva</option><option value="public_domain">Domínio público comprovado</option><option value="open_license">Licença aberta</option></select></label>
      <label>Link HTTPS da prova/contrato/licença *<input name="evidenceUrl" type="url" placeholder="https://" required></label>
      <label>Referência do contrato (opcional)<input name="contractReference"></label><label>Ano de lançamento<input name="releaseYear" type="number" min="1888" max="2100"></label>
      <label>Duração em minutos<input name="runtimeMinutes" type="number" min="1"></label><label>Modelos de exibição *<select name="businessModels" multiple size="4"><option selected>AVOD</option><option>FVOD</option><option>SVOD</option><option>TVOD</option></select><small>Use Ctrl ou toque para selecionar mais de um.</small></label>
      </div><label>Sinopse<textarea name="synopsis"></textarea></label><label>Idiomas de áudio (separados por vírgula)<input name="audioLanguages" placeholder="pt-BR, en"></label><label>Idiomas de legenda<input name="subtitleLanguages" placeholder="pt-BR, en"></label>
      <label><input name="exclusive" type="checkbox" value="true" style="display:inline;width:auto"> Concessão exclusiva ao TelaViva</label>
      <label><input name="declarationAccepted" type="checkbox" required style="display:inline;width:auto"> Declaro que sou titular ou possuo poderes para conceder os direitos informados, e que as informações e documentos são verdadeiros. *</label>
      <button type="submit">Enviar obra para análise</button><p id="result"></p></form><small>Não envie arquivos de vídeo por este formulário. Após a análise e aprovação, a equipe fornecerá o procedimento seguro de entrega do master. Nunca compartilhe senhas ou tokens.</small></main>
      <script>
      const form=document.getElementById('form'),out=document.getElementById('result');
      form.addEventListener('submit',async e=>{e.preventDefault();const d=new FormData(form);const val=k=>d.get(k)||'';const body={title:val('title'),kind:val('kind'),creatorName:val('creatorName'),contactEmail:val('contactEmail'),company:val('company'),rightsHolder:val('rightsHolder'),rightsBasis:val('rightsBasis'),evidenceUrl:val('evidenceUrl'),contractReference:val('contractReference'),releaseYear:val('releaseYear'),runtimeMinutes:val('runtimeMinutes'),businessModels:[...form.elements.businessModels.selectedOptions].map(x=>x.value),territories:['BR'],synopsis:val('synopsis'),audioLanguages:val('audioLanguages').split(',').map(x=>x.trim()).filter(Boolean),subtitleLanguages:val('subtitleLanguages').split(',').map(x=>x.trim()).filter(Boolean),exclusive:form.elements.exclusive.checked,declarationAccepted:form.elements.declarationAccepted.checked};
      try{const r=await fetch('/v1/creators/submissions',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify(body)});const j=await r.json();if(!r.ok)throw Error(j.error||'Falha no envio');out.textContent='Submissão recebida. Protocolo: '+j.submission.id+'\nStatus: '+j.submission.status+'\nGuarde este protocolo para acompanhamento.';form.reset()}catch(err){out.textContent='Não foi possível enviar: '+err.message}});
      </script></html>`);
  }
  if (req.method === 'GET' && url.pathname === '/admin/rights') {
    res.writeHead(200, { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'no-store', 'x-content-type-options': 'nosniff' });
    return res.end(`<!doctype html><html lang="pt-BR"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>TelaViva · Direitos</title><style>body{font:16px system-ui;background:#10131a;color:#eef2f7;padding:24px}main{max-width:1000px;margin:auto}.item{background:#1b2230;border:1px solid #344054;border-radius:12px;padding:16px;margin:12px 0}button{padding:9px 12px;margin:4px;background:#315bd6;color:white;border:0;border-radius:7px}input{padding:9px;width:min(500px,100%);background:#101722;color:white;border:1px solid #596579}small{color:#aab6c8}pre{white-space:pre-wrap;overflow-wrap:anywhere}</style><main><h1>TelaViva · Análise de direitos</h1><label>Token administrativo <input id="adminToken" type="password" autocomplete="off" placeholder="ADMIN_TOKEN"></label><p>Submissões de criadores. Aprovar significa que a equipe revisou a evidência apresentada; a publicação ainda depende do cadastro do ativo e do processamento do vídeo.</p><button onclick="load()">Atualizar</button><div id="items"></div></main><script>
      const auth=()=>({Authorization:'Bearer '+document.getElementById('adminToken').value});
      async function act(id,decision){const note=prompt('Observação da análise (obrigatória para rejeitar/ajustes):')||'';try{const r=await fetch('/v1/admin/rights/'+id+'/review',{method:'POST',headers:{'content-type':'application/json',...auth()},body:JSON.stringify({decision,note})});const j=await r.json();if(!r.ok)throw Error(j.error);load()}catch(e){alert(e.message)}}
      async function load(){const root=document.getElementById('items');root.textContent='Carregando…';try{const r=await fetch('/v1/admin/rights/submissions',{headers:auth()});const j=await r.json();if(!r.ok)throw Error(j.error);root.replaceChildren();if(!j.items.length){root.textContent='Nenhuma submissão.';return}for(const x of j.items){const d=document.createElement('section');d.className='item';const pre=document.createElement('pre');pre.textContent=JSON.stringify(x,null,2);d.append(pre);if(['pending_review','needs_changes'].includes(x.status)){for(const [label,value] of [['Aprovar','approved'],['Solicitar ajustes','needs_changes'],['Rejeitar','rejected']]){const b=document.createElement('button');b.textContent=label;b.onclick=()=>act(x.id,value);d.append(b)}}root.append(d)}}catch(e){root.textContent='Erro: '+e.message}}load();</script></main></html>`);
  }
  if (req.method === 'POST' && url.pathname === '/v1/creators/submissions') {
    if (process.env.PERSISTENT_STORAGE_CONFIRMED !== 'true') return json(res, 503, { error: 'creator_intake_paused_until_durable_storage_is_configured' });
    const chunks=[]; let size=0;
    for await (const chunk of req) { size+=chunk.length; if(size>128*1024) return json(res,413,{error:'submission_too_large'}); chunks.push(chunk); }
    let body; try { body=JSON.parse(Buffer.concat(chunks).toString('utf8')); } catch { return json(res,400,{error:'invalid_json'}); }
    try { const submission=await rightsRegistry.submit(body); return json(res,201,{submission:{id:submission.id,status:submission.status,createdAt:submission.createdAt}}); }
    catch(error) { return json(res,400,{error:String(error.message||error)}); }
  }
  if (url.pathname.startsWith('/v1/admin/rights/')) {
    if (!isAdmin(req)) return json(res,401,{error:'admin_auth_required'});
    if (req.method==='GET' && url.pathname==='/v1/admin/rights/submissions') return json(res,200,{items:await rightsRegistry.list()});
    const match=url.pathname.match(/^\/v1\/admin\/rights\/([a-f0-9-]{36})\/review$/i);
    if (req.method==='POST' && match) {
      const chunks=[]; let size=0; for await(const chunk of req){size+=chunk.length;if(size>16*1024)return json(res,413,{error:'review_too_large'});chunks.push(chunk);}
      let body;try{body=JSON.parse(Buffer.concat(chunks).toString('utf8'));}catch{return json(res,400,{error:'invalid_json'});}
      try{return json(res,200,{submission:await rightsRegistry.review(match[1],body.decision,body.note)});}
      catch(error){return json(res,400,{error:String(error.message||error)});}
    }
    return json(res,404,{error:'not_found'});
  }

  if (req.method === 'GET' && url.pathname === '/') {
    return json(res, 200, {
      service: 'TelaViva Media Source',
      status: 'online',
      health: '/health',
      catalog: '/v1/catalog',
      partners: '/v1/partners/status',
      message: 'API ativa. Abra /health para verificar a disponibilidade do serviço.',
    });
  }
  if (req.method === 'GET' && url.pathname === '/health') return json(res, 200, { ok: true, service: 'telaviva-media-source', version: 1 });
  if (req.method === 'POST' && url.pathname === '/v1/telemetry/playback') {
    // Anonymous, privacy-minimised operational events. No account, title,
    // email, IP, playback URL, token, or persistent viewer identifier is stored.
    if (Date.now() - playbackTelemetry.windowStartedAt >= 60_000) {
      playbackTelemetry.windowStartedAt = Date.now();
      playbackTelemetry.requestsInWindow = 0;
    }
    playbackTelemetry.requestsInWindow += 1;
    if (playbackTelemetry.requestsInWindow > 300) {
      return json(res, 429, { error: 'telemetry_rate_limited' });
    }
    const chunks = [];
    let size = 0;
    for await (const chunk of req) {
      size += chunk.length;
      if (size > 2048) return json(res, 413, { error: 'telemetry_event_too_large' });
      chunks.push(chunk);
    }
    let body;
    try { body = JSON.parse(Buffer.concat(chunks).toString('utf8')); }
    catch { return json(res, 400, { error: 'invalid_json' }); }
    const event = typeof body.event === 'string' ? body.event : '';
    const mediaType = typeof body.mediaType === 'string' ? body.mediaType : '';
    const sourceId = typeof body.sourceId === 'string' ? body.sourceId : '';
    if (!PLAYBACK_EVENTS.has(event)) return json(res, 400, { error: 'invalid_telemetry_event' });
    if (!['movie', 'tv'].includes(mediaType)) return json(res, 400, { error: 'invalid_media_type' });
    if (sourceId && !/^[a-zA-Z0-9_-]{1,80}$/.test(sourceId)) {
      return json(res, 400, { error: 'invalid_source_id' });
    }
    const record = { at: new Date().toISOString(), event, mediaType, ...(sourceId ? { sourceId } : {}) };
    playbackTelemetry.counts[event] = (playbackTelemetry.counts[event] || 0) + 1;
    if (sourceId) {
      playbackTelemetry.bySource[sourceId] ||= Object.create(null);
      playbackTelemetry.bySource[sourceId][event] = (playbackTelemetry.bySource[sourceId][event] || 0) + 1;
    }
    playbackTelemetry.recent.push(record);
    if (playbackTelemetry.recent.length > 500) playbackTelemetry.recent.shift();
    process.stdout.write(JSON.stringify({ type: 'telaviva_playback_telemetry', ...record }) + '\n');
    return json(res, 202, { accepted: true });
  }
  if (req.method === 'GET' && url.pathname === '/v1/admin/telemetry/playback') {
    if (!isAdmin(req)) return json(res, 401, { error: 'admin_auth_required' });
    return json(res, 200, {
      startedAt: playbackTelemetry.startedAt,
      retention: 'in-memory since last process start; structured events also appear in service logs',
      counts: playbackTelemetry.counts,
      bySource: playbackTelemetry.bySource,
      recent: playbackTelemetry.recent.slice(-50),
    });
  }


  if (req.method === 'GET' && url.pathname === '/v1/viewer/me') {
    const viewer = await resolveViewer(req);
    if (!viewer.ok) return json(res, viewer.status, { error: viewer.error });
    return json(res, 200, {
      user: viewer.user,
      entitlement: viewer.entitlement,
      active: viewer.active,
    });
  }
  if (req.method === 'GET' && url.pathname === '/v1/partners/status') {
    return json(res, 200, { providers: await partnerCatalog.status() });
  }
  if (req.method === 'GET' && url.pathname === '/v1/catalog') {
    const entries = [];
    for (const name of await (await import('node:fs/promises')).readdir(MEDIA_DIR)) {
      if (!safeId(name)) continue;
      try {
        const item = await readJson(metadataPath(name));
        if (item.status === 'ready' && await rightsRegistry.isPublishable(item.rightsSubmissionId, 'PUBLIC_FREE')) entries.push({ id: item.id, tmdbId: item.tmdbId, seasonNumber: item.seasonNumber, episodeNumber: item.episodeNumber, title: item.title, kind: item.kind, synopsis: item.synopsis, posterUrl: item.posterUrl, audioLanguages: item.audioLanguages, audioTracks: item.audioTracks || [], subtitleLanguages: item.subtitleLanguages, durationSeconds: item.durationSeconds });
      } catch {}
    }
    // Flutter Web runs on GitHub Pages, separate from this media origin.
    // Without CORS here, the browser hides the real playable catalogue from
    // both the home shelf and the watch-source resolver.
    return json(res, 200, { items: [...entries, ...await partnerCatalog.publicItems()] }, {
      'access-control-allow-origin': '*',
      'access-control-allow-methods': 'GET, OPTIONS',
    });
  }

  if (url.pathname === '/v1/admin/catalog/manifest') {
    if (!isAdmin(req)) return json(res, 401, { error: 'admin_auth_required' });
    if (req.method === 'GET') return json(res, 200, await partnerCatalog.manifest());
    if (req.method === 'POST') {
      const chunks = []; let size = 0;
      for await (const chunk of req) { size += chunk.length; if (size > 10 * 1024 * 1024) return json(res, 413, { error: 'manifest_too_large' }); chunks.push(chunk); }
      let body; try { body = JSON.parse(Buffer.concat(chunks).toString('utf8')); } catch { return json(res, 400, { error: 'invalid_json' }); }
      try { return json(res, 200, await partnerCatalog.importManifest(body)); }
      catch (error) { return json(res, 400, { error: String(error.message || error) }); }
    }
    return json(res, 405, { error: 'method_not_allowed' });
  }

  const partnerConfigMatch = url.pathname.match(/^\/v1\/admin\/partners\/([a-z0-9][a-z0-9_-]{1,39})\/config$/);
  if (partnerConfigMatch) {
    if (!isAdmin(req)) return json(res, 401, { error: 'admin_auth_required' });
    if (req.method !== 'POST') return json(res, 405, { error: 'method_not_allowed' });
    const chunks = []; let size = 0;
    for await (const chunk of req) { size += chunk.length; if (size > 64 * 1024) return json(res, 413, { error: 'config_too_large' }); chunks.push(chunk); }
    let body; try { body = JSON.parse(Buffer.concat(chunks).toString('utf8')); } catch { return json(res, 400, { error: 'invalid_json' }); }
    try { return json(res, 200, await partnerCatalog.configure(partnerConfigMatch[1], body)); }
    catch (error) { return json(res, 400, { error: String(error.message || error) }); }
  }
  if (req.method === 'GET' && url.pathname === '/v1/admin/partners/titles') {
    if (!isAdmin(req)) return json(res, 401, { error: 'admin_auth_required' });
    return json(res, 200, { items: await partnerCatalog.adminItems() });
  }

  const partnerAdminMatch = url.pathname.match(/^\/v1\/admin\/partners\/([a-z0-9][a-z0-9_-]{1,39})\/(catalog|sync)$/);
  if (partnerAdminMatch) {
    if (!isAdmin(req)) return json(res, 401, { error: 'admin_auth_required' });
    if (req.method !== 'POST') return json(res, 405, { error: 'method_not_allowed' });
    try {
      if (partnerAdminMatch[2] === 'sync') {
        const result = await partnerCatalog.sync(partnerAdminMatch[1]);
        return json(res, 200, result);
      }
      const chunks = [];
      let size = 0;
      for await (const chunk of req) {
        size += chunk.length;
        if (size > 5 * 1024 * 1024) return json(res, 413, { error: 'partner_feed_too_large' });
        chunks.push(chunk);
      }
      let body;
      try { body = JSON.parse(Buffer.concat(chunks).toString('utf8')); }
      catch { return json(res, 400, { error: 'invalid_json' }); }
      const result = await partnerCatalog.ingest(partnerAdminMatch[1], body);
      return json(res, 200, result);
    } catch (error) {
      const message = String(error.message || error);
      return json(res, 400, { error: message });
    }
  }

  const adminMatch = url.pathname.match(/^\/v1\/admin\/assets\/([a-zA-Z0-9_-]{3,80})(?:\/(source))?$/);
  if (adminMatch) {
    if (!isAdmin(req)) return json(res, 401, { error: 'admin_auth_required' });
    const id = adminMatch[1];
    if (req.method === 'POST' && !adminMatch[2]) {
      if (process.env.PERSISTENT_STORAGE_CONFIRMED !== 'true') return json(res, 503, { error: 'media_ingest_paused_until_durable_storage_is_configured' });
      const chunks = [];
      let size = 0;
      for await (const chunk of req) { size += chunk.length; if (size > 128 * 1024) return json(res, 413, { error: 'metadata_too_large' }); chunks.push(chunk); }
      let body;
      try { body = JSON.parse(Buffer.concat(chunks).toString('utf8')); } catch { return json(res, 400, { error: 'invalid_json' }); }
      let rightsSubmission; try { rightsSubmission = await rightsRegistry.assertApproved(String(body.rightsSubmissionId || '')); } catch (error) { return json(res, 400, { error: String(error.message || error) }); }
      if (rightsSubmission.title !== String(body.title || '').trim() || rightsSubmission.kind !== body.kind) return json(res, 400, { error: 'asset_must_match_approved_submission' });
      if (!Number.isInteger(Number(body.tmdbId)) || Number(body.tmdbId) <= 0) return json(res, 400, { error: 'valid_tmdb_id_required' });
      if (body.kind === 'episode' && (!Number.isInteger(Number(body.seasonNumber)) || Number(body.seasonNumber) < 1 || !Number.isInteger(Number(body.episodeNumber)) || Number(body.episodeNumber) < 1)) return json(res, 400, { error: 'season_and_episode_required' });
      if (typeof body.title !== 'string' || !body.title.trim() || !['movie', 'episode'].includes(body.kind)) return json(res, 400, { error: 'title_and_kind_required' });
      if (String(body.rightsReference || '').length > 2000 || body.title.length > 300) return json(res, 400, { error: 'metadata_field_too_long' });
      await mkdir(assetDir(id), { recursive: true });
      const metadata = { id, tmdbId: Number(body.tmdbId), seasonNumber: body.kind === 'episode' ? Number(body.seasonNumber) : null, episodeNumber: body.kind === 'episode' ? Number(body.episodeNumber) : null, title: body.title.trim(), kind: body.kind, synopsis: String(body.synopsis || '').slice(0, 4000), posterUrl: String(body.posterUrl || '').slice(0, 2000), audioLanguages: Array.isArray(body.audioLanguages) ? body.audioLanguages.slice(0, 20) : [], subtitleLanguages: Array.isArray(body.subtitleLanguages) ? body.subtitleLanguages.slice(0, 20) : [], rightsReference: 'submission:' + rightsSubmission.id, rightsSubmissionId: rightsSubmission.id, rightsConfirmedAt: rightsSubmission.reviewedAt, businessModels: rightsSubmission.businessModels, territories: rightsSubmission.territories, status: 'awaiting_upload', createdAt: new Date().toISOString() };
      await mkdir(assetDir(id), { recursive: true });
      await writeFile(metadataPath(id), JSON.stringify(metadata, null, 2), { flag: 'w' });
      await rightsRegistry.linkAsset(rightsSubmission.id, id);
      return json(res, 201, { asset: { id, status: metadata.status }, next: 'PUT /v1/admin/assets/' + id + '/source' });
    }
    if (req.method === 'PUT' && adminMatch[2] === 'source') {
      if (process.env.PERSISTENT_STORAGE_CONFIRMED !== 'true') return json(res, 503, { error: 'media_ingest_paused_until_durable_storage_is_configured' });
      let metadata;
      try { metadata = await readJson(metadataPath(id)); } catch { return json(res, 404, { error: 'asset_not_registered' }); }
      if (!['awaiting_upload', 'failed'].includes(metadata.status)) return json(res, 409, { error: 'asset_not_uploadable', status: metadata.status });
      const tempFile = path.join(TMP_DIR, randomUUID() + '.upload');
      let bytes = 0;
      const limiter = async function* (source) {
        for await (const chunk of source) {
          bytes += chunk.length;
          if (bytes > MAX_UPLOAD_BYTES) throw new Error('upload_limit_exceeded');
          yield chunk;
        }
      };
      try {
        await pipeline(limiter(req), createWriteStream(tempFile, { flags: 'wx' }));
        if (bytes < 1024) throw new Error('upload_too_small');
        const probe = await new Promise((resolve, reject) => {
          const child = spawn(FFPROBE, ['-v', 'error', '-show_entries', 'format=duration:stream=index,codec_type,codec_name,channels,channel_layout:stream_tags=language,title:stream_disposition=default', '-of', 'json', tempFile]);
          let out = '', err = '';
          child.stdout.on('data', c => out += c.toString());
          child.stderr.on('data', c => err += c.toString());
          child.on('error', reject);
          child.on('close', code => code === 0 ? resolve(JSON.parse(out)) : reject(new Error(err || 'ffprobe_failed')));
        });
        if (!Array.isArray(probe.streams) || !probe.streams.some(s => s.codec_type === 'video')) throw new Error('video_stream_required');
        const outputDir = path.join(assetDir(id), 'hls');
        await rm(outputDir, { recursive: true, force: true });
        await mkdir(outputDir, { recursive: true });
        const audioTracks = inspectAudioTracks(probe.streams);
        await run(FFMPEG, buildHlsPackaging(tempFile, outputDir, probe.streams));
        const hlsIntegrity = await validateHlsOutput(outputDir);
        metadata.status = 'ready';
        metadata.durationSeconds = Number(probe.format?.duration || 0);
        metadata.audioTracks = audioTracks;
        metadata.audioLanguages = [...new Set(audioTracks.map(track => track.language).filter(Boolean))];
        metadata.sourceBytes = bytes;
        metadata.hlsIntegrity = hlsIntegrity;
        metadata.readyAt = new Date().toISOString();
        await writeFile(metadataPath(id), JSON.stringify(metadata, null, 2));
        return json(res, 201, { asset: { id, status: 'ready', durationSeconds: metadata.durationSeconds }, playback: '/v1/play/' + id + '/master.m3u8' });
      } catch (error) {
        metadata.status = 'failed';
        metadata.processingError = String(error.message || error).slice(0, 1000);
        await writeFile(metadataPath(id), JSON.stringify(metadata, null, 2)).catch(() => {});
        return json(res, 422, { error: 'media_processing_failed', detail: metadata.processingError });
      } finally {
        await rm(tempFile, { force: true }).catch(() => {});
      }
    }
    return json(res, 405, { error: 'method_not_allowed' });
  }

  if (req.method === 'GET' && url.pathname.startsWith('/v1/demo/')) {
    const relative = url.pathname.slice('/v1/demo/'.length);
    if (!relative || relative.includes('\\') || relative.includes('..') || relative.startsWith('/')) {
      return json(res, 400, { error: 'invalid_demo_path' });
    }
    const root = path.resolve(DEMO_DIR);
    const file = path.resolve(root, relative);
    if (!file.startsWith(root + path.sep)) return json(res, 400, { error: 'invalid_demo_path' });
    if (relative === 'master.m3u8') {
      let manifest;
      try { manifest = await readFile(file, 'utf8'); }
      catch { return json(res, 503, { error: 'demo_not_ready' }); }
      res.writeHead(200, {
        'content-type': 'application/vnd.apple.mpegurl',
        'cache-control': 'no-store',
        'access-control-allow-origin': '*',
      });
      return res.end(manifest);
    }
    if (!/^segment_\d+\.ts$/.test(relative)) return json(res, 404, { error: 'demo_file_not_found' });
    try { return await sendFile(res, file, 'video/mp2t'); }
    catch { return json(res, 404, { error: 'demo_file_not_found' }); }
  }



  if (req.method === 'POST' && url.pathname === '/v1/stream/analyze') {
    let body = '';
    for await (const chunk of req) {
      body += chunk.toString('utf8');
      if (body.length > 2_100_000) return json(res, 413, { error: 'request_too_large' });
    }
    try {
      const input = JSON.parse(body || '{}');
      const result = analyzeStreamManifest(input.manifest, input.contentType || '');
      return json(res, 200, result, { 'cache-control': 'no-store' });
    } catch (error) {
      const message = String(error.message || error);
      const status = message === 'manifest_required' || message === 'unsupported_manifest_format' ? 400 :
        message === 'manifest_too_large' ? 413 : 400;
      return json(res, status, { error: message });
    }
  }

  if (req.method === 'GET' && url.pathname === '/v1/open-library/search') {
    const query = url.searchParams.get('q') || '';
    try {
      const result = await searchOpenArchive(query, { limit: Number(url.searchParams.get('limit') || 8) });
      return json(res, 200, result, { 'cache-control': 'public, max-age=300' });
    } catch (error) {
      return json(res, 502, { error: String(error.message || error), provider: 'internet_archive' });
    }
  }

  const streamBetterAudioMatch = url.pathname.match(/^\/v1\/public\/(movie\/(\d+)|tv\/(\d+)\/(\d+)\/(\d+))\/audio-sources$/);
  if (req.method === 'GET' && streamBetterAudioMatch) {
    // StreamBetter embeds remain usable without API credentials. Direct audio
    // variants are optional; absence of a key is an empty result, not a player
    // failure or a reason to block the other configured providers.
    if (!process.env.STREAMBETTER_API_KEY) {
      return json(res, 200, { configured: false, items: [] }, { 'cache-control': 'no-store' });
    }
    const isMovie = streamBetterAudioMatch[2] !== undefined;
    const tmdbId = Number(isMovie ? streamBetterAudioMatch[2] : streamBetterAudioMatch[3]);
    const season = isMovie ? null : Number(streamBetterAudioMatch[4]);
    const episode = isMovie ? null : Number(streamBetterAudioMatch[5]);
    try {
      const result = await discoverStreamBetterAudioSources({
        tmdbId,
        type: isMovie ? 'movie' : 'tv',
        season,
        episode,
      });
      return json(res, 200, { items: result.items }, { 'cache-control': 'no-store' });
    } catch (error) {
      return json(res, 502, { error: String(error.message || error) }, { 'cache-control': 'no-store' });
    }
  }

  const partnerSourcesMatch = url.pathname.match(/^\/v1\/public\/(movie\/(\d+)|tv\/(\d+)\/(\d+)\/(\d+))\/sources(?:\/([a-zA-Z0-9_-]{3,100})\/master\.(?:m3u8|mp4|mpd|webm))?$/);
  if (req.method === 'GET' && partnerSourcesMatch) {
    const isMovie = partnerSourcesMatch[2] !== undefined;
    const tmdbId = Number(isMovie ? partnerSourcesMatch[2] : partnerSourcesMatch[3]);
    const seasonNumber = isMovie ? null : Number(partnerSourcesMatch[4]);
    const episodeNumber = isMovie ? null : Number(partnerSourcesMatch[5]);
    const candidateId = partnerSourcesMatch[6] || null;
    const input = {
      tmdbId, kind: isMovie ? 'movie' : 'episode',
      seasonNumber, episodeNumber, territory: 'BR',
    };
    try {
      const sources = await partnerCatalog.discoverPlayableSources(input);
      if (!candidateId) {
        return json(res, 200, { items: sources }, {
          'cache-control': 'no-store',
          'access-control-allow-origin': '*',
        });
      }
      const selected = sources.find(item => item.id === candidateId);
      if (!selected) return json(res, 404, { error: 'authorized_partner_source_unavailable' });
      const candidate = (await partnerCatalog.resolvePlaybackCandidates(input))
        .find(item => item.id === candidateId);
      if (!candidate) return json(res, 404, { error: 'authorized_partner_source_not_found' });
      res.writeHead(302, {
        location: candidate.playbackUrl,
        'cache-control': 'no-store',
        'access-control-allow-origin': '*',
        'x-telaviva-source': candidate.provider,
        'x-telaviva-format': candidate.format,
      });
      return res.end();
    } catch (error) {
      return json(res, 502, { error: String(error.message || error) });
    }
  }

  const publicMatch = url.pathname.match(/^\/v1\/public\/(movie\/(\d+)|tv\/(\d+)\/(\d+)\/(\d+))\/(.+)$/);
  if (req.method === 'GET' && publicMatch) {
    const isMovie = publicMatch[2] !== undefined;
    const tmdbId = Number(isMovie ? publicMatch[2] : publicMatch[3]);
    const seasonNumber = isMovie ? null : Number(publicMatch[4]);
    const episodeNumber = isMovie ? null : Number(publicMatch[5]);
    const relative = publicMatch[6];
    if (relative.includes('..') || relative.includes('\\') || relative.startsWith('/')) return json(res, 400, { error: 'invalid_media_path' });
    if (relative === 'master.m3u8') {
      const candidates = await partnerCatalog.resolvePlaybackCandidates({
        tmdbId,
        kind: isMovie ? 'movie' : 'episode',
        seasonNumber,
        episodeNumber,
        territory: 'BR',
      });
      const discovered = await partnerCatalog.discoverPlayableSource({
        tmdbId, kind: isMovie ? 'movie' : 'episode', seasonNumber, episodeNumber, territory: 'BR',
      });
      if (discovered) {
        res.writeHead(302, {
          location: discovered.playbackUrl,
          'cache-control': 'no-store',
          'access-control-allow-origin': '*',
          'x-telaviva-source': discovered.provider,
          'x-telaviva-format': discovered.format,
        });
        return res.end();
      }
    }
    let matched = null;
    for (const name of await (await import('node:fs/promises')).readdir(MEDIA_DIR)) {
      if (!safeId(name)) continue;
      try {
        const item = await readJson(metadataPath(name));
        if (item.status === 'ready' && await rightsRegistry.isPublishable(item.rightsSubmissionId, 'PUBLIC_FREE') && item.tmdbId === tmdbId &&
            (isMovie ? item.kind === 'movie' : item.kind === 'episode' && item.seasonNumber === seasonNumber && item.episodeNumber === episodeNumber)) {
          matched = item;
          break;
        }
      } catch {}
    }
    if (!matched) return json(res, 404, { error: 'authorized_title_not_available' });
    const root = path.resolve(assetDir(matched.id), 'hls');
    const file = path.resolve(root, relative);
    if (!file.startsWith(root + path.sep)) return json(res, 400, { error: 'invalid_media_path' });
    if (relative.endsWith('.m3u8')) {
      let manifest;
      try { manifest = await readFile(file, 'utf8'); } catch { return json(res, 404, { error: 'media_file_not_found' }); }
      const prefix = publicPrefix(matched);
      const rewritten = rewriteHlsManifest(manifest, uri => PUBLIC_BASE_URL + prefix + uri);
      res.writeHead(200, { 'content-type': 'application/vnd.apple.mpegurl', 'cache-control': 'public, max-age=60', 'access-control-allow-origin': '*' });
      return res.end(rewritten);
    }
    const types = { '.ts': 'video/mp2t', '.m4s': 'video/iso.segment', '.mp4': 'video/mp4', '.aac': 'audio/aac', '.vtt': 'text/vtt; charset=utf-8' };
    return sendFile(res, file, types[path.extname(file)] || 'application/octet-stream');
  }

  const playMatch = url.pathname.match(/^\/v1\/play\/([a-zA-Z0-9_-]{3,80})\/(.+)$/);
  if (req.method === 'GET' && playMatch) {
    const id = playMatch[1], relative = playMatch[2];
    const expires = url.searchParams.get('expires'), signature = url.searchParams.get('sig');
    if (!validSignature(id, expires, signature)) return json(res, 403, { error: 'playback_token_invalid_or_expired' });
    if (relative.includes('..') || relative.includes('\\') || relative.startsWith('/')) return json(res, 400, { error: 'invalid_media_path' });
    let metadata;
    try { metadata = await readJson(metadataPath(id)); } catch { return json(res, 404, { error: 'asset_not_found' }); }
    if (metadata.status !== 'ready') return json(res, 404, { error: 'asset_not_ready' });
    const file = path.resolve(assetDir(id), 'hls', relative);
    if (!file.startsWith(path.resolve(assetDir(id), 'hls') + path.sep)) return json(res, 400, { error: 'invalid_media_path' });
    if (relative.endsWith('.m3u8')) {
      let manifest;
      try { manifest = await readFile(file, 'utf8'); } catch { return json(res, 404, { error: 'media_file_not_found' }); }
      const rewritten = rewriteHlsManifest(manifest, uri => playbackUrl(id, uri, expires, signature));
      res.writeHead(200, { 'content-type': 'application/vnd.apple.mpegurl', 'cache-control': 'private, no-store', 'access-control-allow-origin': '*' });
      return res.end(rewritten);
    }
    const types = { '.ts': 'video/mp2t', '.m4s': 'video/iso.segment', '.mp4': 'video/mp4', '.aac': 'audio/aac' };
    return sendFile(res, file, types[path.extname(file)] || 'application/octet-stream');
  }
  return json(res, 404, { error: 'not_found' });
}

let partnerSyncRunning = false;
const syncPartnerFeeds = async () => {
  if (partnerSyncRunning) return;
  partnerSyncRunning = true;
  try {
    // Use the same resolved configuration as the admin panel. This includes
    // encrypted-at-rest-by-filesystem settings saved through /admin as well
    // as environment variables supplied by the hosting platform.
    const providers = await partnerCatalog.status();
    for (const provider of providers) {
      if (!provider.feedConfigured) continue;
      try {
        const result = await partnerCatalog.sync(provider.provider);
        process.stdout.write(provider.provider + ' catalog sync: ' + result.imported + ' imported, ' + result.rejected + ' rejected\\n');
      } catch (error) {
        process.stderr.write(provider.provider + ' catalog sync failed: ' + String(error.message || error) + '\\n');
      }
    }
  } catch (error) {
    process.stderr.write('partner catalog status failed: ' + String(error.message || error) + '\\n');
  } finally {
    partnerSyncRunning = false;
  }
};
setTimeout(syncPartnerFeeds, 5000);
setInterval(syncPartnerFeeds, Math.max(15, Number(process.env.PARTNER_SYNC_INTERVAL_MINUTES || 60)) * 60 * 1000).unref();

const server = createServer((req, res) => {
  handle(req, res).catch(error => {
    process.stderr.write(String(error.stack || error) + '\n');
    if (!res.headersSent) json(res, 500, { error: 'internal_error' });
    else res.destroy();
  });
});
server.listen(PORT, '0.0.0.0', () => {
  process.stdout.write('TelaViva media source listening on ' + PORT + '\n');
});
