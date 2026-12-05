import assert from 'node:assert/strict';
import { mkdtemp, rm } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { createPartnerCatalog } from './partner-catalog.mjs';

test('imports only rights-declared Brazil HLS assets and exposes free models', async () => {
  const dataDir = await mkdtemp(path.join(os.tmpdir(), 'telaviva-partners-'));
  const previous = process.env.SOFAST_STREAM_HOSTS;
  process.env.SOFAST_STREAM_HOSTS = 'cdn.sofast.example';
  try {
    const catalog = await createPartnerCatalog(dataDir);
    const result = await catalog.ingest('sofast', {
      items: [
        {
          id: 'sofast-avod-001', tmdbId: 123, kind: 'movie', title: 'Free film',
          businessModel: 'AVOD', territories: ['BR'],
          playbackUrl: 'https://cdn.sofast.example/free/master.m3u8',
          rightsConfirmed: true, rightsReference: 'contract-001',
        },
        {
          id: 'sofast-mp4-005', tmdbId: 321, kind: 'movie', title: 'Licensed MP4 film',
          businessModel: 'AVOD', territories: ['BR'],
          fileUrl: 'https://cdn.sofast.example/files/feature.mp4?token=signed',
          rightsConfirmed: true, rightsReference: 'contract-005',
        },
        {
          id: 'sofast-svod-002', tmdbId: 456, kind: 'movie', title: 'Subscription film',
          businessModel: 'SVOD', territories: ['BR'],
          playbackUrl: 'https://cdn.sofast.example/sub/master.m3u8',
          rightsConfirmed: true, rightsReference: 'contract-002',
        },
        {
          id: 'sofast-not-br-003', tmdbId: 789, kind: 'movie', title: 'Other territory',
          businessModel: 'AVOD', territories: ['US'],
          playbackUrl: 'https://cdn.sofast.example/us/master.m3u8',
          rightsConfirmed: true, rightsReference: 'contract-003',
        },
        {
          id: 'sofast-untrusted-004', tmdbId: 999, kind: 'movie', title: 'Untrusted host',
          businessModel: 'AVOD', territories: ['BR'],
          playbackUrl: 'https://not-authorized.example/movie/master.m3u8',
          rightsConfirmed: true, rightsReference: 'contract-004',
        },
      ],
    });
    assert.equal(result.imported, 3);
    assert.equal(result.rejected, 2);
    assert.equal((await catalog.publicItems()).length, 3);
    assert.equal(
      await catalog.resolvePlayback({ tmdbId: 123, kind: 'movie', territory: 'BR' }),
      'https://cdn.sofast.example/free/master.m3u8',
    );
    assert.equal(
      await catalog.resolvePlayback({ tmdbId: 321, kind: 'movie', territory: 'BR' }),
      'https://cdn.sofast.example/files/feature.mp4?token=signed',
    );
    assert.equal(
      await catalog.resolvePlayback({ tmdbId: 456, kind: 'movie', territory: 'BR' }),
      null,
    );
    assert.equal(
      await catalog.resolvePlayback({ tmdbId: 789, kind: 'movie', territory: 'BR' }),
      null,
    );
    const status = await catalog.status();
    assert.deepEqual(status.find(item => item.provider === 'sofast'), {
      provider: 'sofast',
      feedConfigured: false,
      playbackConfigured: true,
      importedTitles: 3,
      playableFreeTitles: 2,
    });
    assert.equal(JSON.stringify(status).includes('contract-001'), false);
    assert.equal(JSON.stringify(status).includes('cdn.sofast.example'), false);
  } finally {
    if (previous === undefined) delete process.env.SOFAST_STREAM_HOSTS;
    else process.env.SOFAST_STREAM_HOSTS = previous;
    await rm(dataDir, { recursive: true, force: true });
  }
});

test('requires partner CDN allowlist before accepting feed items', async () => {
  const dataDir = await mkdtemp(path.join(os.tmpdir(), 'telaviva-partners-'));
  const previous = process.env.O2PLAY_STREAM_HOSTS;
  delete process.env.O2PLAY_STREAM_HOSTS;
  try {
    const catalog = await createPartnerCatalog(dataDir);
    await assert.rejects(
      catalog.ingest('o2play', { items: [{ tmdbId: 1 }] }),
      /o2play_stream_hosts_not_configured/,
    );
  } finally {
    if (previous !== undefined) process.env.O2PLAY_STREAM_HOSTS = previous;
    await rm(dataDir, { recursive: true, force: true });
  }
});
