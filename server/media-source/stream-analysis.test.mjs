import test from 'node:test';
import assert from 'node:assert/strict';
import { analyzeStreamManifest } from './stream-analysis.mjs';

test('inspects clear HLS manifests and extracts codecs and segment count', () => {
  const result = analyzeStreamManifest('#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=800000,CODECS="avc1.4d401f,mp4a.40.2"\nlow.m3u8\n#EXTINF:5,\na.ts\n#EXTINF:5,\nb.ts');
  assert.equal(result.format, 'HLS');
  assert.equal(result.protectedContent, false);
  assert.equal(result.segmentCount, 2);
  assert.deepEqual(result.codecs, ['avc1.4d401f', 'mp4a.40.2']);
});

test('detects Widevine signaling in DASH without extracting keys', () => {
  const result = analyzeStreamManifest('<MPD><Period><AdaptationSet><ContentProtection schemeIdUri="urn:uuid:edef8ba9-79d6-4ace-a3c8-27dcd51d21ed"/><Representation codecs="avc1.640028"/></AdaptationSet></Period></MPD>');
  assert.equal(result.format, 'DASH');
  assert.equal(result.protectedContent, true);
  assert.deepEqual(result.drmSystems, ['widevine']);
  assert.equal(result.playback, 'requires_authorized_decryption_or_license');
});

test('detects HLS AES-128 encryption separately from DRM systems', () => {
  const result = analyzeStreamManifest('#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI="key.bin"\n#EXTINF:4,\na.ts');
  assert.equal(result.encrypted, true);
  assert.deepEqual(result.drmSystems, []);
  assert.ok(result.warnings.includes('hls_aes128_encryption_detected'));
});

test('rejects empty, oversized, and unsupported inputs', () => {
  assert.throws(() => analyzeStreamManifest(''));
  assert.throws(() => analyzeStreamManifest('x'.repeat(2_000_001)), /manifest_too_large/);
  assert.throws(() => analyzeStreamManifest('not a manifest'), /unsupported_manifest_format/);
});
