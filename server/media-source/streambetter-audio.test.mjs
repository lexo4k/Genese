import test from 'node:test';
import assert from 'node:assert/strict';
import { discoverStreamBetterAudioSources } from './streambetter-audio.mjs';

const future = new Date(Date.now() + 60_000).toISOString();

test('does not call StreamBetter when its server key is absent', async () => {
  let called = false;
  const result = await discoverStreamBetterAudioSources({
    tmdbId: 550, type: 'movie', apiKey: '',
    fetchImpl: async () => { called = true; throw new Error('must_not_call'); },
  });
  assert.equal(called, false);
  assert.deepEqual(result, { configured: false, items: [] });
});

test('requests the exact episode server-side and prefers the dubbed MP4', async () => {
  let request;
  const result = await discoverStreamBetterAudioSources({
    tmdbId: 1396, type: 'tv', season: 1, episode: 2, apiKey: 'sb_sk_test',
    fetchImpl: async (url, options) => {
      request = { url: String(url), options };
      return { ok: true, json: async () => ({ success: true, sources: [
        { kind: 'stream', format: 'mp4', audio: 'legendado', url: 'https://cdn.example/sub.mp4', expires_at: future },
        { kind: 'stream', format: 'mp4', audio: 'dublado', url: 'https://cdn.example/dub.mp4', expires_at: future },
        { kind: 'stream', format: 'mp4', audio: 'dublado', url: 'https://cdn.example/duplicate.mp4', expires_at: future },
        { kind: 'embed', format: 'mp4', audio: 'dublado', url: 'https://cdn.example/embed.mp4', expires_at: future },
        { kind: 'stream', format: 'm3u8', audio: 'dublado', url: 'https://cdn.example/hls.m3u8', expires_at: future },
      ] }) };
    },
  });
  assert.match(request.url, /tmdb_id=1396/);
  assert.match(request.url, /type=tv/);
  assert.match(request.url, /season=1/);
  assert.match(request.url, /episode=2/);
  assert.equal(request.options.headers.authorization, 'Bearer sb_sk_test');
  assert.deepEqual(result.items.map(item => item.audio), ['dublado', 'legendado']);
  assert.equal(result.items[0].url, 'https://cdn.example/dub.mp4');
});

test('rejects expired, insecure and malformed media URLs', async () => {
  const result = await discoverStreamBetterAudioSources({
    tmdbId: 550, type: 'movie', apiKey: 'sb_sk_test',
    fetchImpl: async () => ({ ok: true, json: async () => ({ success: true, sources: [
      { kind: 'stream', format: 'mp4', audio: 'dublado', url: 'https://cdn.example/old.mp4', expires_at: '2000-01-01T00:00:00Z' },
      { kind: 'stream', format: 'mp4', audio: 'dublado', url: 'http://cdn.example/plain.mp4', expires_at: future },
      { kind: 'stream', format: 'mp4', audio: 'dublado', url: 'not-a-url', expires_at: future },
    ] }) }),
  });
  assert.deepEqual(result.items, []);
});
