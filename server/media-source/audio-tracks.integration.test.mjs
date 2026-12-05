import test from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { buildHlsPackaging, inspectAudioTracks } from './audio-tracks.mjs';

const run = (command, args) => {
  const result = spawnSync(command, args, { encoding: 'utf8' });
  if (result.status !== 0) {
    throw new Error(result.stderr || command + ' failed with status ' + result.status);
  }
  return result.stdout || '';
};

test('FFmpeg creates a selectable HLS master and defaults to the Brazilian Portuguese track', () => {
  const root = mkdtempSync(path.join(tmpdir(), 'telaviva-audio-'));
  try {
    const source = path.join(root, 'source.mkv');
    const output = path.join(root, 'hls');
    run('ffmpeg', [
      '-hide_banner', '-loglevel', 'error', '-y',
      '-f', 'lavfi', '-i', 'testsrc2=size=320x180:rate=24:duration=3',
      '-f', 'lavfi', '-i', 'sine=frequency=440:sample_rate=48000:duration=3',
      '-f', 'lavfi', '-i', 'sine=frequency=880:sample_rate=48000:duration=3',
      '-map', '0:v:0', '-map', '1:a:0', '-map', '2:a:0',
      '-metadata:s:a:0', 'language=eng', '-metadata:s:a:0', 'title=English',
      '-metadata:s:a:1', 'language=por', '-metadata:s:a:1', 'title=Dublado PT-BR',
      '-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p',
      '-c:a', 'aac', '-b:a', '64k', '-shortest', source,
    ]);
    const probeText = run('ffprobe', [
      '-v', 'error',
      '-show_entries', 'format=duration:stream=index,codec_type,codec_name,channels,channel_layout:stream_tags=language,title:stream_disposition=default',
      '-of', 'json', source,
    ]);
    const probe = JSON.parse(probeText);
    const tracks = inspectAudioTracks(probe.streams);
    assert.equal(tracks.length, 2);
    assert.equal(tracks[0].language, 'pt-BR');
    assert.equal(tracks[0].preferred, true);

    mkdirSync(output, { recursive: true });
    run('ffmpeg', buildHlsPackaging(source, output, probe.streams));
    const master = readFileSync(path.join(output, 'master.m3u8'), 'utf8');
    const audioRenditions = master.split(String.fromCharCode(10)).filter(line => line.startsWith('#EXT-X-MEDIA:TYPE=AUDIO'));
    assert.equal(audioRenditions.length, 2);
    assert.ok(master.includes('URI="stream_PT-BR.m3u8"'));
    assert.match(master, /LANGUAGE="pt-BR"/);
    assert.match(master, /DEFAULT=YES/);

    const referenced = [
      ...[...master.matchAll(/URI="([^"]+)"/g)].map(match => match[1]),
      ...master.split(String.fromCharCode(10)).filter(line => line && !line.startsWith('#')),
    ];
    assert.ok(referenced.length >= 3);
    for (const name of referenced) assert.ok(readdirSync(output).includes(name), 'missing HLS rendition: ' + name);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});
