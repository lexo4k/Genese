import assert from 'node:assert/strict';
import { mkdtemp, rm } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { createPartnerCatalog } from './partner-catalog.mjs';

test('imports only rights-declared Brazil HLS assets and exposes free models', async () => {
  const dataDir = await mkdtemp(path.join(os.tmpdir(), 'telaviva-partners-'));
  const previous = process.env.SOFA_DGTL_STREAM_HOSTS;
  process.env.SOFA_DGTL_STREAM_HOSTS = 'cdn.sofa_dgtl.example';
  try {
    const catalog = await createPartnerCatalog(dataDir);
    const result = await catalog.ingest('sofa_dgtl', {
      items: [
        {
          id: 'sofa_dgtl-avod-001', tmdbId: 123, kind: 'movie', title: 'Free film',
          businessModel: 'AVOD', territories: ['BR'],
          playbackUrl: 'https://cdn.sofa_dgtl.example/free/master.m3u8',
          rightsConfirmed: true, rightsReference: 'contract-001',
        },
        {
          id: 'sofa_dgtl-mp4-005', tmdbId: 321, kind: 'movie', title: 'Licensed MP4 film',
          businessModel: 'AVOD', territories: ['BR'],
          fileUrl: 'https://cdn.sofa_dgtl.example/files/feature.mp4?token=signed',
          rightsConfirmed: true, rightsReference: 'contract-005',
        },
        {
          id: 'sofa_dgtl-svod-002', tmdbId: 456, kind: 'movie', title: 'Subscription film',
          businessModel: 'SVOD', territories: ['BR'],
          playbackUrl: 'https://cdn.sofa_dgtl.example/sub/master.m3u8',
          rightsConfirmed: true, rightsReference: 'contract-002',
        },
        {
          id: 'sofa_dgtl-not-br-003', tmdbId: 789, kind: 'movie', title: 'Other territory',
          businessModel: 'AVOD', territories: ['US'],
          playbackUrl: 'https://cdn.sofa_dgtl.example/us/master.m3u8',
          rightsConfirmed: true, rightsReference: 'contract-003',
        },
        {
          id: 'sofa_dgtl-untrusted-004', tmdbId: 999, kind: 'movie', title: 'Untrusted host',
          businessModel: 'AVOD', territories: ['BR'],
          playbackUrl: 'https://not-authorized.example/movie/master.m3u8',
          rightsConfirmed: true, rightsReference: 'contract-004',
        },
      ],
    });
    assert.equal(result.imported, 3);
    assert.equal(result.rejected, 2);
    assert.equal((await catalog.publicItems()).filter(item => item.provider === 'sofa_dgtl').length, 3);
    assert.equal(
      await catalog.resolvePlayback({ tmdbId: 123, kind: 'movie', territory: 'BR' }),
      'https://cdn.sofa_dgtl.example/free/master.m3u8',
    );
    assert.equal(
      await catalog.resolvePlayback({ tmdbId: 321, kind: 'movie', territory: 'BR' }),
      'https://cdn.sofa_dgtl.example/files/feature.mp4?token=signed',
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
    const sofaStatus = status.find(item => item.provider === 'sofa_dgtl');
    assert.equal(sofaStatus.feedConfigured, false);
    assert.equal(sofaStatus.playbackConfigured, true);
    assert.equal(sofaStatus.importedTitles, 3);
    assert.equal(sofaStatus.playableFreeTitles, 2);
    assert.equal(sofaStatus.sourceType, 'partner_feed');
    assert.equal(sofaStatus.feedRequired, true);
    assert.equal(JSON.stringify(status).includes('contract-001'), false);
    assert.equal(JSON.stringify(status).includes('cdn.sofa_dgtl.example'), false);
  } finally {
    if (previous === undefined) delete process.env.SOFA_DGTL_STREAM_HOSTS;
    else process.env.SOFA_DGTL_STREAM_HOSTS = previous;
    await rm(dataDir, { recursive: true, force: true });
  }
});

test('requires partner CDN allowlist before accepting feed items', async () => {
  const dataDir = await mkdtemp(path.join(os.tmpdir(), 'telaviva-partners-'));
  const previous = process.env.ENCRIPTA_STREAM_HOSTS;
  delete process.env.ENCRIPTA_STREAM_HOSTS;
  try {
    const catalog = await createPartnerCatalog(dataDir);
    await assert.rejects(
      catalog.ingest('encripta', { items: [{ tmdbId: 1 }] }),
      /encripta_stream_hosts_not_configured/,
    );
  } finally {
    if (previous !== undefined) process.env.ENCRIPTA_STREAM_HOSTS = previous;
    await rm(dataDir, { recursive: true, force: true });
  }
});

test('stores partner feed configuration privately and uses it for status and sync readiness', async () => {
  const dataDir = await mkdtemp(path.join(os.tmpdir(), 'telaviva-feed-config-'));
  const keys = ['SOFA_DGTL_CATALOG_FEED_URL','SOFA_DGTL_API_TOKEN','SOFA_DGTL_FEED_HOSTS','SOFA_DGTL_STREAM_HOSTS'];
  const previous = Object.fromEntries(keys.map(key => [key, process.env[key]]));
  for (const key of keys) delete process.env[key];
  try {
    const catalog = await createPartnerCatalog(dataDir);
    const saved = await catalog.configure('sofa_dgtl', {
      feedUrl: 'https://feeds.sofa_dgtl.example/catalog.json',
      apiToken: 'secret-feed-token',
      feedHosts: ['feeds.sofa_dgtl.example'],
      streamHosts: ['cdn.sofa_dgtl.example'],
    });
    assert.equal(saved.configured, true);
    const status = await catalog.status();
    assert.equal(status.find(item => item.provider === 'sofa_dgtl').feedConfigured, true);
    assert.equal(status.find(item => item.provider === 'sofa_dgtl').playbackConfigured, true);
    assert.equal(JSON.stringify(status).includes('secret-feed-token'), false);
    await assert.rejects(
      catalog.configure('encripta', {
        feedUrl: 'http://feeds.encripta.example/catalog.json',
        apiToken: 'secret',
        feedHosts: ['feeds.encripta.example'],
        streamHosts: ['cdn.encripta.example'],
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


test('keeps rights-cleared partner playback available without HEAD preflight', async () => {
  const dataDir = await mkdtemp(path.join(os.tmpdir(), 'telaviva-discovery-'));
  const previous = process.env.SOFA_DGTL_STREAM_HOSTS;
  process.env.SOFA_DGTL_STREAM_HOSTS = 'cdn.sofa_dgtl.example';
  try {
    const catalog = await createPartnerCatalog(dataDir);
    await catalog.ingest('sofa_dgtl', { items: [
      { id: 'discovery-up', tmdbId: 777, kind: 'movie', title: 'Discovery film', businessModel: 'AVOD', territories: ['BR'], playbackUrl: 'https://cdn.sofa_dgtl.example/up/master.m3u8', audioLanguages: ['pt-BR'], rightsConfirmed: true, rightsReference: 'rights-777-b' },
      { id: 'discovery-down', tmdbId: 777, kind: 'movie', title: 'Discovery film', businessModel: 'AVOD', territories: ['BR'], playbackUrl: 'https://cdn.sofa_dgtl.example/down/master.m3u8', audioLanguages: ['pt-BR'], rightsConfirmed: true, rightsReference: 'rights-777-a' },
    ] });
    let preflightCalled = false;
    const selected = await catalog.discoverPlayableSource({ tmdbId: 777, kind: 'movie', territory: 'BR' }, {
      fetchImpl: async () => { preflightCalled = true; throw new Error('must not preflight'); },
    });
    assert.ok(['discovery-up', 'discovery-down'].includes(selected.id));
    assert.match(selected.playbackUrl, /^https:\/\/cdn\.sofa_dgtl\.example\//);
    assert.equal(preflightCalled, false);
  } finally {
    if (previous === undefined) delete process.env.SOFA_DGTL_STREAM_HOSTS;
    else process.env.SOFA_DGTL_STREAM_HOSTS = previous;
    await rm(dataDir, { recursive: true, force: true });
  }
});

test('lists every rights-cleared partner source without fragile network probes', async () => {
  const dataDir = await mkdtemp(path.join(os.tmpdir(), 'telaviva-multi-source-'));
  const previous = {
    SOFA_DGTL_STREAM_HOSTS: process.env.SOFA_DGTL_STREAM_HOSTS,
    ENCRIPTA_STREAM_HOSTS: process.env.ENCRIPTA_STREAM_HOSTS,
  };
  process.env.SOFA_DGTL_STREAM_HOSTS = 'cdn.sofa_dgtl.example';
  process.env.ENCRIPTA_STREAM_HOSTS = 'cdn.encripta.example';
  try {
    const catalog = await createPartnerCatalog(dataDir);
    await catalog.ingest('sofa_dgtl', { items: [{
      id: 'multi-sofa', tmdbId: 779, kind: 'movie', title: 'Multi-source film',
      businessModel: 'AVOD', territories: ['BR'],
      playbackUrl: 'https://cdn.sofa_dgtl.example/movie/master.m3u8',
      quality: 'CAMRip',
      rightsConfirmed: true, rightsReference: 'rights-sofa',
    }] });
    await catalog.ingest('encripta', { items: [{
      id: 'multi-encripta', tmdbId: 779, kind: 'movie', title: 'Multi-source film',
      businessModel: 'FVOD', territories: ['BR'],
      playbackUrl: 'https://cdn.encripta.example/movie/master.m3u8',
      rightsConfirmed: true, rightsReference: 'rights-encripta',
    }] });
    const sources = await catalog.discoverPlayableSources(
      { tmdbId: 779, kind: 'movie', territory: 'BR' },
      { fetchImpl: async () => new Response(null, {
        status: 200,
        headers: { 'content-type': 'application/vnd.apple.mpegurl' },
      }) },
    );
    assert.deepEqual(sources.map(item => item.provider).sort(), ['encripta', 'sofa_dgtl']);
    assert.equal(sources.find(item => item.provider === 'sofa_dgtl').quality, 'CAMRip');
    assert.equal(JSON.stringify(sources).includes('playbackUrl'), false);
    assert.equal(JSON.stringify(sources).includes('cdn.'), false);
  } finally {
    for (const [key, value] of Object.entries(previous)) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
    await rm(dataDir, { recursive: true, force: true });
  }
});

test('partner source discovery does not hide valid signed-redirect playback URLs', async () => {
  const dataDir = await mkdtemp(path.join(os.tmpdir(), 'telaviva-discovery-'));
  const previous = process.env.SOFA_DGTL_STREAM_HOSTS;
  process.env.SOFA_DGTL_STREAM_HOSTS = 'cdn.sofa_dgtl.example';
  try {
    const catalog = await createPartnerCatalog(dataDir);
    await catalog.ingest('sofa_dgtl', { items: [
      { id: 'discovery-redirect', tmdbId: 778, kind: 'movie', title: 'Redirect film', businessModel: 'AVOD', territories: ['BR'], playbackUrl: 'https://cdn.sofa_dgtl.example/redirect/master.m3u8', rightsConfirmed: true, rightsReference: 'rights-778' },
    ] });
    const selected = await catalog.discoverPlayableSource({ tmdbId: 778, kind: 'movie', territory: 'BR' }, {
      fetchImpl: async () => { throw new Error('preflight must not run'); },
    });
    assert.equal(selected.id, 'discovery-redirect');
    assert.equal(selected.playbackUrl, 'https://cdn.sofa_dgtl.example/redirect/master.m3u8');
  } finally {
    if (previous === undefined) delete process.env.SOFA_DGTL_STREAM_HOSTS;
    else process.env.SOFA_DGTL_STREAM_HOSTS = previous;
    await rm(dataDir, { recursive: true, force: true });
  }
});


test('exports and imports one versioned manifest for the complete partner catalogue', async () => {
  const dataDir = await mkdtemp(path.join(os.tmpdir(), 'telaviva-manifest-'));
  const previous = process.env.SOFA_DGTL_STREAM_HOSTS;
  process.env.SOFA_DGTL_STREAM_HOSTS = 'cdn.sofa_dgtl.example';
  try {
    const catalog = await createPartnerCatalog(dataDir);
    const imported = await catalog.importManifest({ schemaVersion: 1, items: [{
      provider: 'sofa_dgtl', id: 'manifest-film-001', tmdbId: 88001,
      kind: 'movie', title: 'Manifest licensed film', businessModel: 'AVOD',
      territories: ['BR'], playbackUrl: 'https://cdn.sofa_dgtl.example/film/master.m3u8',
      rightsConfirmed: true, rightsReference: 'rights-manifest-001',
    }] });
    assert.equal(imported.received, 1);
    assert.equal(imported.imported, 1);
    assert.equal(imported.rejected, 0);
    const manifest = await catalog.manifest();
    assert.equal(manifest.schemaVersion, 1);
    assert.equal(manifest.items.length, 1);
    assert.equal(manifest.items[0].tmdbId, 88001);
    assert.equal((await catalog.publicItems()).filter(item => item.provider === 'sofa_dgtl').length, 1);
    await assert.rejects(catalog.importManifest({ schemaVersion: 2, items: [] }), /catalog_manifest_schema_v1/);
  } finally {
    if (previous === undefined) delete process.env.SOFA_DGTL_STREAM_HOSTS;
    else process.env.SOFA_DGTL_STREAM_HOSTS = previous;
    await rm(dataDir, { recursive: true, force: true });
  }
});


test('does not report retired third-party embed pages as configured distributor integrations', async () => {
  const dataDir = await mkdtemp(path.join(os.tmpdir(), 'telaviva-source-status-'));
  try {
    const catalog = await createPartnerCatalog(dataDir);
    const status = await catalog.status();
    const providerIds = status.map(item => item.provider);
    assert.equal(providerIds.includes('myembed'), false);
    assert.equal(providerIds.includes('bingeapi'), false);
    assert.equal(providerIds.includes('streambetter'), false);
    assert.ok(status.every(item => item.sourceType === 'partner_feed'));
    assert.ok(status.every(item => item.feedRequired === true));
  } finally {
    await rm(dataDir, { recursive: true, force: true });
  }
});
