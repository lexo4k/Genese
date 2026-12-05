import assert from 'node:assert/strict';
import { mkdtemp, rm } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { createRightsRegistry } from './rights-registry.mjs';

const valid = {
  title: 'Curta independente', kind: 'movie', creatorName: 'Produtora Exemplo',
  contactEmail: 'contato@example.com', rightsHolder: 'Produtora Exemplo',
  rightsBasis: 'owner', evidenceUrl: 'https://example.com/rights/film',
  territories: ['BR'], businessModels: ['AVOD', 'FVOD'], declarationAccepted: true,
};

test('submissions stay pending until an admin review and only approved rights can be used', async () => {
  const dir = await mkdtemp(path.join(os.tmpdir(), 'telaviva-rights-'));
  try {
    const registry = await createRightsRegistry(dir);
    const submission = await registry.submit(valid);
    assert.equal(submission.status, 'pending_review');
    await assert.rejects(registry.assertApproved(submission.id), /approved_rights_submission_required/);
    const approved = await registry.review(submission.id, 'approved', 'Documentos conferidos');
    assert.equal(approved.status, 'approved');
    assert.equal((await registry.assertApproved(submission.id)).id, submission.id);
    assert.equal(await registry.isPublishable(submission.id, 'AVOD'), true);
    assert.equal(await registry.isPublishable(submission.id, 'FVOD'), true);
    assert.equal(await registry.isPublishable(submission.id, 'PUBLIC_FREE'), true);
    assert.equal(await registry.isPublishable(submission.id, 'SVOD'), false);
  } finally { await rm(dir, { recursive: true, force: true }); }
});

test('rejects incomplete declaration, non-HTTPS evidence and missing Brazil rights', async () => {
  const dir = await mkdtemp(path.join(os.tmpdir(), 'telaviva-rights-'));
  try {
    const registry = await createRightsRegistry(dir);
    await assert.rejects(registry.submit({ ...valid, declarationAccepted: false }), /rights_declaration_required/);
    await assert.rejects(registry.submit({ ...valid, evidenceUrl: 'http://example.com/rights' }), /evidence_url_must_use_https/);
    await assert.rejects(registry.submit({ ...valid, territories: ['US'] }), /brazil_territory_required/);
  } finally { await rm(dir, { recursive: true, force: true }); }
});
