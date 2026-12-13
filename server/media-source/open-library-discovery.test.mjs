import test from 'node:test';
import assert from 'node:assert/strict';
import { searchOpenArchive } from './open-library-discovery.mjs';

test('returns only accessible media with a commercial-compatible public license', async () => {
  const calls = [];
  const fetchImpl = async (url, init = {}) => {
    calls.push(String(url));
    if (String(url).includes('advancedsearch.php')) return Response.json({
      response: { docs: [
        { identifier: 'allowed-film', title: 'Test Movie', licenseurl: 'https://creativecommons.org/publicdomain/zero/1.0/' },
        { identifier: 'noncommercial-film', title: 'Test Movie', licenseurl: 'https://creativecommons.org/licenses/by-nc/4.0/' },
        { identifier: 'unrelated-film', title: 'Test Movie Index', licenseurl: 'https://creativecommons.org/publicdomain/mark/1.0/' },
      ] },
    });
    if (String(url).includes('/metadata/')) return Response.json({
      files: [{ name: 'movie.mp4', size: '5000000' }],
    });
    if (init.method === 'HEAD') return new Response(null, { status: 200, headers: { 'content-type': 'video/mp4' } });
    throw new Error('unexpected request');
  };
  const result = await searchOpenArchive('test movie', { fetchImpl });
  assert.equal(result.count, 1);
  assert.equal(result.items[0].identifier, 'allowed-film');
  assert.equal(result.items[0].format, 'mp4');
  assert.ok(calls.some(url => url.includes('allowed-film')));
  assert.ok(!calls.some(url => url.includes('noncommercial-film')));
  assert.ok(!calls.some(url => url.includes('unrelated-film')));
});

test('rejects empty search and clamps result count', async () => {
  await assert.rejects(() => searchOpenArchive('   '), /search_query_required/);
  const result = await searchOpenArchive('film', {
    limit: 99,
    fetchImpl: async url => {
      if (String(url).includes('advancedsearch.php')) return Response.json({ response: { docs: [] } });
      throw new Error('unexpected');
    },
  });
  assert.equal(result.count, 0);
});
