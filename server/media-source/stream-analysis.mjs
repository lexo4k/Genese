const DRM_SYSTEMS = [
  { id: 'widevine', pattern: /edef8ba9-79d6-4ace-a3c8-27dcd51d21ed|widevine/i },
  { id: 'playready', pattern: /9a04f079-9840-4286-ab92-e65be0885f95|playready/i },
  { id: 'fairplay', pattern: /com\\.apple\\.streamingkeydelivery|skd:\/\/|fairplay/i },
  { id: 'clearkey', pattern: /e2719d58-a985-b3c9-781a-b030af78d30e|clearkey/i },
];

function detectSystems(text) {
  return DRM_SYSTEMS.filter(system => system.pattern.test(text)).map(system => system.id);
}

/**
 * Inspects a caller-supplied HLS or DASH manifest. It never fetches license
 * servers, extracts keys, decrypts media, or follows manifest URLs.
 */
export function analyzeStreamManifest(manifest, contentType = '') {
  if (typeof manifest !== 'string' || !manifest.trim()) throw new Error('manifest_required');
  if (manifest.length > 2_000_000) throw new Error('manifest_too_large');
  const source = manifest.trim();
  const isHls = source.startsWith('#EXTM3U') || /mpegurl/i.test(contentType);
  const isDash = /<MPD(?:\\s|>)/i.test(source) || /dash\\+xml/i.test(contentType);
  if (!isHls && !isDash) throw new Error('unsupported_manifest_format');

  const systems = detectSystems(source);
  const codecs = new Set();
  const languages = new Set();
  const warnings = [];
  let encrypted = false;
  let segmentCount = 0;
  let variantCount = 0;
  let subtitleCount = 0;

  if (isHls) {
    for (const match of source.matchAll(/CODECS="([^"]+)"/gi)) {
      for (const codec of match[1].split(',')) codecs.add(codec.trim());
    }
    segmentCount = (source.match(/^#EXTINF:/gm) || []).length;
    variantCount = (source.match(/^#EXT-X-STREAM-INF:/gm) || []).length;
    subtitleCount = (source.match(/^#EXT-X-MEDIA:.*TYPE=SUBTITLES/gm) || []).length;
    for (const match of source.matchAll(/^#EXT-X-MEDIA:.*?LANGUAGE="([^"]+)"/gm)) languages.add(match[1]);
    const keyTags = [...source.matchAll(/^#EXT-X-KEY:(.*)$/gm)].map(match => match[1]);
    encrypted = keyTags.some(tag => !/METHOD=NONE/i.test(tag));
    if (keyTags.some(tag => /METHOD=SAMPLE-AES/i.test(tag))) warnings.push('hls_sample_aes_encryption');
    if (keyTags.some(tag => /METHOD=AES-128/i.test(tag)) && systems.length === 0) warnings.push('hls_aes128_encryption_detected');
    if (systems.length) warnings.push('drm_system_signaling_detected');
  } else {
    for (const match of source.matchAll(/codecs="([^"]+)"/gi)) {
      for (const codec of match[1].split(',')) codecs.add(codec.trim());
    }
    for (const match of source.matchAll(/lang="([^"]+)"/gi)) languages.add(match[1]);
    segmentCount = (source.match(/<SegmentURL\\b/g) || []).length;
    variantCount = (source.match(/<Representation\\b/g) || []).length;
    subtitleCount = (source.match(/contentType="text"|mimeType="text\\/vtt"|application\\/ttml\\+xml/gi) || []).length;
    encrypted = /<ContentProtection\\b/i.test(source);
    if (encrypted) warnings.push('dash_content_protection_detected');
    if (systems.length) warnings.push('drm_system_signaling_detected');
  }

  const protectedContent = encrypted || systems.length > 0;
  return {
    format: isHls ? 'HLS' : 'DASH',
    protectedContent,
    encrypted,
    drmSystems: systems,
    codecs: [...codecs].slice(0, 30),
    audioOrSubtitleLanguages: [...languages].slice(0, 30),
    segmentCount,
    variantCount,
    subtitleCount,
    playback: protectedContent ? 'requires_authorized_decryption_or_license' : 'no_drm_signaling_detected',
    warnings,
    limitations: [
      'Manifest inspection only; media segments are not decrypted.',
      'No license server is contacted and no keys are extracted.',
      'Absence of DRM signaling in a manifest is not proof that the media is unencrypted.',
    ],
  };
}
