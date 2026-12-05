const LANGUAGE_ALIASES = new Map([
  ['pt-br', 'pt-BR'], ['pt_br', 'pt-BR'], ['ptbr', 'pt-BR'], ['por-br', 'pt-BR'],
  ['pt-pt', 'pt-PT'], ['pt_pt', 'pt-PT'], ['ptpt', 'pt-PT'],
  ['pt', 'pt'], ['por', 'pt'], ['eng', 'en'], ['en-us', 'en-US'],
  ['en-gb', 'en-GB'], ['spa', 'es'], ['es-419', 'es-419'], ['fra', 'fr'],
  ['fre', 'fr'], ['deu', 'de'], ['ger', 'de'], ['ita', 'it'], ['jpn', 'ja'],
  ['jap', 'ja'], ['kor', 'ko'], ['zho', 'zh'], ['chi', 'zh'],
]);

export function normalizeAudioLanguage(rawLanguage, title = '') {
  const raw = String(rawLanguage || '').trim().replaceAll('_', '-').toLowerCase();
  const titleText = String(title || '').toLowerCase();
  if (/(pt[-_ ]?br|brasileir[oa]|portugu[eê]s do brasil)/i.test(titleText)) return 'pt-BR';
  if (LANGUAGE_ALIASES.has(raw)) return LANGUAGE_ALIASES.get(raw);
  if (/^[a-z]{2}-[a-z]{2}$/.test(raw)) {
    const [language, region] = raw.split('-');
    return language + '-' + region.toUpperCase();
  }
  if (/^[a-z]{2,3}$/.test(raw)) return raw;
  return 'und';
}

const languageLabel = language => ({
  'pt-BR': 'Português (Brasil)', 'pt-PT': 'Português (Portugal)', pt: 'Português',
  en: 'English', 'en-US': 'English (US)', 'en-GB': 'English (UK)',
  es: 'Español', 'es-419': 'Español (Latinoamérica)', fr: 'Français',
  de: 'Deutsch', it: 'Italiano', ja: '日本語', ko: '한국어', zh: '中文', und: 'Idioma não identificado',
}[language] || language.toUpperCase());

const languageRank = (track, position) => {
  if (track.language === 'pt-BR') return 0;
  if (track.language === 'pt') return 1;
  if (track.language === 'pt-PT') return 2;
  if (track.isDefault) return 3;
  return 4 + position;
};

export function inspectAudioTracks(streams = []) {
  return (Array.isArray(streams) ? streams : [])
    .filter(stream => stream?.codec_type === 'audio' && Number.isInteger(Number(stream.index)))
    .map((stream, position) => {
      const tags = stream.tags || {};
      const language = normalizeAudioLanguage(tags.language, tags.title);
      return {
        index: Number(stream.index),
        language,
        label: languageLabel(language),
        codec: String(stream.codec_name || 'unknown'),
        channels: Number(stream.channels || 0),
        channelLayout: String(stream.channel_layout || ''),
        isDefault: Number(stream.disposition?.default || 0) === 1,
        _rank: languageRank({ language, isDefault: Number(stream.disposition?.default || 0) === 1 }, position),
      };
    })
    .sort((a, b) => a._rank - b._rank || a.index - b.index)
    .map(({ _rank, ...track }, index) => ({ ...track, preferred: index === 0 }));
}

export function buildHlsPackaging(inputFile, outputDir, streams = []) {
  const hasVideo = (Array.isArray(streams) ? streams : []).some(stream => stream?.codec_type === 'video');
  if (!hasVideo) throw new Error('video_stream_required');
  const audio = inspectAudioTracks(streams);
  const common = [
    '-hide_banner', '-y', '-i', inputFile,
    '-map', '0:v:0',
    '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '22',
    '-f', 'hls', '-hls_time', '6', '-hls_playlist_type', 'vod',
  ];
  if (!audio.length) {
    return [...common, '-hls_segment_filename', outputDir + '/segment_%05d.ts', outputDir + '/master.m3u8'];
  }

  const names = new Set();
  const audioMap = [];
  for (const track of audio) {
    common.push('-map', '0:' + track.index);
    const baseName = track.language === 'und' ? 'AUDIO_' + track.index : track.language.toUpperCase();
    let name = baseName.replace(/[^A-Z0-9_-]/g, '_');
    if (names.has(name)) name += '_' + track.index;
    names.add(name);
    const language = track.language.startsWith('pt') ? 'por'
      : ({ en: 'eng', es: 'spa', fr: 'fra', de: 'deu', it: 'ita', ja: 'jpn', ko: 'kor', zh: 'zho' }[track.language] || 'und');
    audioMap.push('a:' + audioMap.length + ',agroup:audio,language:' + language + ',name:' + name + (track.preferred ? ',default:yes' : ''));
  }
  const variantMap = ['v:0,agroup:audio,name:video', ...audioMap].join(' ');
  return [
    ...common,
    '-c:a', 'aac', '-b:a', '128k', '-ac', '2',
    '-master_pl_name', 'master.m3u8',
    '-var_stream_map', variantMap,
    '-hls_segment_filename', outputDir + '/segment_%v_%05d.ts',
    outputDir + '/stream_%v.m3u8',
  ];
}

export function rewriteHlsManifest(manifest, resolveUri) {
  return String(manifest).split(/\\r?\\n/).map(line => {
    const trimmed = line.trim();
    if (!trimmed) return line;
    if (trimmed.startsWith('#')) {
      return line.replace(/URI="([^"]+)"/g, (_match, uri) => 'URI="' + resolveUri(uri) + '"');
    }
    return line.replace(trimmed, resolveUri(trimmed));
  }).join('\\n');
}
