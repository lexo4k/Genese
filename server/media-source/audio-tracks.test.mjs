import test from 'node:test';
import assert from 'node:assert/strict';
import { buildHlsPackaging, inspectAudioTracks, normalizeAudioLanguage, rewriteHlsManifest } from './audio-tracks.mjs';

test('normalizes Brazilian Portuguese without confusing generic Portuguese', () => {
  assert.equal(normalizeAudioLanguage('pt-BR'), 'pt-BR');
  assert.equal(normalizeAudioLanguage('por', 'Dublado PT-BR'), 'pt-BR');
  assert.equal(normalizeAudioLanguage('por'), 'pt');
});

test('prefers a verified Brazilian Portuguese track over default English', () => {
  const tracks = inspectAudioTracks([
    { index: 1, codec_type: 'audio', codec_name: 'aac', tags: { language: 'eng' }, disposition: { default: 1 } },
    { index: 2, codec_type: 'audio', codec_name: 'ac3', channels: 6, tags: { language: 'por', title: 'Dublado PT-BR' }, disposition: { default: 0 } },
    { index: 3, codec_type: 'audio', codec_name: 'aac', tags: { language: 'por' }, disposition: { default: 0 } },
  ]);
  assert.equal(tracks[0].language, 'pt-BR');
  assert.equal(tracks[0].preferred, true);
  assert.equal(tracks.filter(track => track.preferred).length, 1);
  assert.equal(tracks.length, 3);
});

test('builds an HLS master with selectable audio renditions and PT-BR default', () => {
  const args = buildHlsPackaging('/tmp/source.mkv', '/tmp/output', [
    { index: 0, codec_type: 'video' },
    { index: 1, codec_type: 'audio', tags: { language: 'eng' }, disposition: { default: 1 } },
    { index: 2, codec_type: 'audio', tags: { language: 'por', title: 'Português brasileiro' } },
  ]);
  const map = args[args.indexOf('-var_stream_map') + 1];
  assert.match(map, /v:0,agroup:audio/);
  assert.match(map, /a:1,agroup:audio,language:por,name:PT-BR,default:yes/);
  assert.match(map, /a:0,agroup:audio,language:eng/);
  assert.ok(args.includes('master.m3u8'));
  assert.ok(args.includes('/tmp/output/stream_%v.m3u8'));
});

test('keeps the simple single-playlist path for silent video', () => {
  const args = buildHlsPackaging('/tmp/source.mp4', '/tmp/output', [
    { index: 0, codec_type: 'video' },
  ]);
  assert.ok(args.includes('/tmp/output/master.m3u8'));
  assert.ok(!args.includes('-var_stream_map'));
});

test('rejects media without a video stream', () => {
  assert.throws(() => buildHlsPackaging('/tmp/source.mp3', '/tmp/output', [
    { index: 0, codec_type: 'audio' },
  ]), /video_stream_required/);
});

test('rewrites media playlist lines and URI attributes in HLS master tags', () => {
  const input = '#EXTM3U\\n#EXT-X-MEDIA:TYPE=AUDIO,URI="stream_1.m3u8"\\n#EXT-X-STREAM-INF:BANDWIDTH=900000\\nstream_0.m3u8\\n';
  const output = rewriteHlsManifest(input, uri => '/signed/' + uri + '?sig=abc');
  assert.match(output, /URI="\\/signed\\/stream_1\\.m3u8\\?sig=abc"/);
  assert.match(output, /\\/signed\\/stream_0\\.m3u8\\?sig=abc/);
});
