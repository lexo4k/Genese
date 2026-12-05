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

test('stores partner feed configuration privately and uses it for status and sync readiness', async () => {
  const dataDir = await mkdtemp(path.join(os.tmpdir(), 'telaviva-feed-config-'));
  const keys = ['SOFAST_CATALOG_FEED_URL','SOFAST_API_TOKEN','SOFAST_FEED_HOSTS','SOFAST_STREAM_HOSTS'];
  const previous = Object.fromEntries(keys.map(key => [key, process.env[key]]));
  for (const key of keys) delete process.env[key];
  try {
    const catalog = await createPartnerCatalog(dataDir);
    const saved = await catalog.configure('sofast', {
      feedUrl: 'https://feeds.sofast.example/catalog.json',
      apiToken: 'secret-feed-token',
      feedHosts: ['feeds.sofast.example'],
      streamHosts: ['cdn.sofast.example'],
    });
    assert.equal(saved.configured, true);
    const status = await catalog.status();
    assert.equal(status.find(item => item.provider === 'sofast').feedConfigured, true);
    assert.equal(status.find(item => item.provider === 'sofast').playbackConfigured, true);
    assert.equal(JSON.stringify(status).includes('secret-feed-token'), false);
    await assert.rejects(
      catalog.configure('o2play', {
        feedUrl: 'http://feeds.o2play.example/catalog.json',
        apiToken: 'secret',
        feedHosts: ['feeds.o2play.example'],
        streamHosts: ['cdn.o2play.example'],
      }),
      /feed_host_not_in_feed_allowlist|valid_feed_url_required/,
    );
  } finally {
    for (const key of keys) {
      if (previous[key] === undefined) delete process.env[key];
      else process.env[key] = previous[key];
    }
    await rm(dataDir, { recursive: true, force: true });
  }
});


test('supports additional named licensed streaming partners through the generic adapter', async () => {
  const dataDir = await mkdtemp(path.join(os.tmpdir(), 'telaviva-generic-partner-'));
  const catalog = await createPartnerCatalog(dataDir);
  try {
    await catalog.configure('pluto-tv', {
      feedUrl: 'https://feed.pluto.example/catalog.json',
      apiToken: 'partner-token',
      feedHosts: ['feed.pluto.example'],
      streamHosts: ['cdn.pluto.example'],
    });
    const imported = await catalog.ingest('pluto-tv', {
      items: [{
        id: 'pluto-title-001', tmdbId: 654, kind: 'movie', title: 'Licensed Pluto title',
        businessModel: 'AVOD', territories: ['BR'],
        playbackUrl: 'https://cdn.pluto.example/title/master.m3u8',
        rightsConfirmed: true, rightsReference: 'pluto-rights-001',
      }],
    });
    assert.equal(imported.imported, 1);
    assert.equal(imported.rejected, 0);
    assert.equal(
      await catalog.resolvePlayback({ tmdbId: 654, kind: 'movie', territory: 'BR' }),
      'https://cdn.pluto.example/title/master.m3u8',
    );
    const status = await catalog.status();
    assert.equal(status.find(item => item.provider === 'pluto-tv').feedConfigured, true);
    assert.equal(status.find(item => item.provider === 'pluto-tv').playableFreeTitles, 1);
    await assert.rejects(
      catalog.configure('../bad', {
        feedUrl: 'https://feed.pluto.example/catalog.json',
        apiToken: 'token', feedHosts: ['feed.pluto.example'], streamHosts: ['cdn.pluto.example'],
      }),
      /invalid_partner_id/,
    );
  } finally {
    await rm(dataDir, { recursive: true, force: true });
  }
});
