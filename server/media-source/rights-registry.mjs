import { mkdir, readFile, rename, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { randomUUID } from 'node:crypto';

const SAFE_ID = /^[a-f0-9-]{36}$/i;
const MODELS = new Set(['AVOD', 'FVOD', 'SVOD', 'TVOD']);

export async function createRightsRegistry(dataDir) {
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
