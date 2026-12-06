import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, mkdir, writeFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { validateHlsOutput } from './hls-validation.mjs';

test('accepts a complete master, audio rendition and media segments', async () => {
  const root = await mkdtemp(path.join(tmpdir(), 'telaviva-hls-'));
  try {
    await mkdir(path.join(root, 'video'));
    await mkdir(path.join(root, 'audio'));
    await writeFile(path.join(root, 'master.m3u8'), '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=900000\nvideo/index.m3u8\n#EXT-X-MEDIA:TYPE=AUDIO,URI="audio/index.m3u8"\n');
    await writeFile(path.join(root, 'video/index.m3u8'), '#EXTM3U\n#EXTINF:6,\nsegment.ts\n#EXT-X-ENDLIST\n');
    await writeFile(path.join(root, 'audio/index.m3u8'), '#EXTM3U\n#EXTINF:6,\naudio.aac\n#EXT-X-ENDLIST\n');
    await writeFile(path.join(root, 'video/segment.ts'), 'video');
    await writeFile(path.join(root, 'audio/audio.aac'), 'audio');
    assert.deepEqual(await validateHlsOutput(root), { playlists: 3, segments: 2 });
  } finally {
    await rm(root, { recursive: true, force: true });
  }
});

test('rejects a master that references a missing rendition', async () => {
  const root = await mkdtemp(path.join(tmpdir(), 'telaviva-hls-'));
  try {
    await writeFile(path.join(root, 'master.m3u8'), '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=900000\nmissing.m3u8\n');
    await assert.rejects(validateHlsOutput(root), /hls_missing_file/);
  } finally {
    await rm(root, { recursive: true, force: true });
  }
});

test('rejects unsafe playlist paths', async () => {
  const root = await mkdtemp(path.join(tmpdir(), 'telaviva-hls-'));
  try {
    await writeFile(path.join(root, 'master.m3u8'), '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=900000\n..\\outside.m3u8\n');
    await assert.rejects(validateHlsOutput(root), /hls_invalid_reference/);
  } finally {
    await rm(root, { recursive: true, force: true });
  }
});
