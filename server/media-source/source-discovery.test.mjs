import test from 'node:test';
import assert from 'node:assert/strict';
import { discoverPlayableSource } from './source-discovery.mjs';

const source = (id, format = 'hls') => ({
  id, provider: 'licensed_partner', format,
  playbackUrl: 'https://cdn.partner.example/' + id + (format === 'hls' ? '.m3u8' : '.' + format),
  audioLanguages: [],
});

test('selects first healthy candidate in pre-ranked order', async () => {
  const calls = [];
  const selected = await discoverPlayableSource([source('down'), source('up')], {
    fetchImpl: async url => {
      calls.push(url);
      return new Response(null, { status: url.includes('down') ? 503 : 200, headers: { 'content-type': 'application/vnd.apple.mpegurl' } });
    },
  });
  assert.equal(selected.id, 'up');
  assert.equal(calls.length, 2);
});

test('falls back from failed HEAD to ranged GET', async () => {
  const selected = await discoverPlayableSource([source('fallback', 'mp4')], {
    fetchImpl: async (_url, init) => {
      if (init.method === 'HEAD') throw new Error('HEAD unsupported');
      assert.equal(init.headers.range, 'bytes=0-0');
      return new Response(null, { status: 206, headers: { 'content-type': 'video/mp4' } });
    },
  });
  assert.equal(selected.id, 'fallback');
});

test('rejects redirects and returns null when every source is unavailable', async () => {
  const selected = await discoverPlayableSource([source('redirect')], {
    fetchImpl: async () => { throw new Error('redirect blocked'); },
  });
  assert.equal(selected, null);
});

test('does not probe unsupported formats', async () => {
  let calls = 0;
  const selected = await discoverPlayableSource([{ ...source('bad'), format: 'unknown' }], {
    fetchImpl: async () => { calls++; return new Response(null, { status: 200 }); },
  });
  assert.equal(selected, null);
  assert.equal(calls, 0);
});
