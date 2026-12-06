import { readFile, stat } from 'node:fs/promises';
import path from 'node:path';

const references = playlist => {
  const result = [];
  for (const line of String(playlist).split(/\r?\n/)) {
    const value = line.trim();
    if (!value) continue;
    if (value.startsWith('#')) {
      for (const match of value.matchAll(/URI="([^"]+)"/g)) result.push(match[1]);
    } else {
      result.push(value);
    }
  }
  return result;
};

function safeRelative(value) {
  if (typeof value !== 'string' || !value || value.includes('\\') || value.startsWith('/') || /^[a-z][a-z0-9+.-]*:/i.test(value)) return false;
  const parts = value.split('/');
  return parts.every(part => part && part !== '.' && part !== '..');
}

export async function validateHlsOutput(outputDir) {
  const root = path.resolve(outputDir);
  const visited = new Set();
  let playlistCount = 0;
  let segmentCount = 0;

  async function inspect(relative, isMaster = false) {
    if (!safeRelative(relative)) throw new Error('hls_invalid_reference');
    const file = path.resolve(root, relative);
    if (!file.startsWith(root + path.sep)) throw new Error('hls_path_outside_output');
    if (visited.has(file)) return;
    visited.add(file);

    let info;
    try { info = await stat(file); } catch { throw new Error('hls_missing_file:' + relative); }
    if (!info.isFile() || info.size === 0) throw new Error('hls_empty_file:' + relative);

    if (!relative.endsWith('.m3u8')) {
      segmentCount++;
      return;
    }

    playlistCount++;
    const content = await readFile(file, 'utf8');
    if (!content.startsWith('#EXTM3U')) throw new Error('hls_invalid_playlist:' + relative);
    const refs = references(content);
    if (!refs.length) throw new Error('hls_playlist_without_media:' + relative);
    if (!isMaster && (!content.includes('#EXT-X-ENDLIST') || !refs.some(uri => !uri.endsWith('.m3u8')))) {
      throw new Error('hls_incomplete_media_playlist:' + relative);
    }
    for (const uri of refs) {
      const resolved = path.posix.normalize(path.posix.join(path.posix.dirname(relative), uri));
      if (!safeRelative(resolved)) throw new Error('hls_invalid_reference:' + uri);
      await inspect(resolved, false);
    }
  }

  await inspect('master.m3u8', true);
  if (playlistCount < 2 || segmentCount < 1) throw new Error('hls_output_has_no_playable_media');
  return { playlists: playlistCount, segments: segmentCount };
}
