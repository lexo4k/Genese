import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

const isEmbedSupported = true;

final _registered = <String>{};
final _mediaRegistered = <String>{};

Widget buildEmbed(String url) => _buildFrame(url, media: false);

/// Browser-native video surface with HLS.js track and quality selection.
/// The URL is passed as data, never interpolated into executable JavaScript.
Widget buildMediaPlayer(String url) => _buildFrame(url, media: true);

Widget _buildFrame(String url, {required bool media}) {
  final viewType = 'telaviva-${media ? 'media' : 'embed'}-${url.hashCode}';
  final registry = media ? _mediaRegistered : _registered;

  if (registry.add(viewType)) {
    ui_web.platformViewRegistry.registerViewFactory(viewType, (int _) {
      final frame = web.document.createElement('iframe') as web.HTMLIFrameElement
        ..width = '100%'
        ..height = '100%'
        ..allowFullscreen = true
        ..allow = 'autoplay; fullscreen; encrypted-media; picture-in-picture'
        ..setAttribute('referrerpolicy', 'strict-origin-when-cross-origin')
        ..setAttribute('loading', 'lazy');

      if (media) {
        frame.setAttribute('sandbox',
            'allow-scripts allow-same-origin allow-presentation');
        frame.setAttribute('srcdoc', _playerDocument(url));
      } else {
        frame
          ..src = url
          ..setAttribute('sandbox',
              'allow-scripts allow-same-origin allow-forms allow-presentation');
      }

      frame.style
        ..border = 'none'
        ..width = '100%'
        ..height = '100%';
      return frame;
    });
  }

  return HtmlElementView(viewType: viewType);
}

String _playerDocument(String url) {
  final safeUrl = url
      .replaceAll('&', '&amp;')
      .replaceAll('"', '&quot;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');
  return '''
<!doctype html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
<script src="https://cdn.jsdelivr.net/npm/hls.js@1.5.15"></script>
<script src="https://cdn.dashjs.org/latest/dash.all.min.js"></script>
<style>
*{box-sizing:border-box}html,body{margin:0;width:100%;height:100%;background:#000;color:#fff;font:14px system-ui}
.player{position:relative;width:100%;height:100%;display:flex;flex-direction:column;background:#000}
video{width:100%;height:100%;min-height:0;object-fit:contain;background:#000;flex:1}
.controls{display:flex;gap:8px;align-items:center;flex-wrap:wrap;padding:8px 10px;background:#111}
select,button{max-width:100%;background:#202020;color:#fff;border:1px solid #444;border-radius:7px;padding:7px 9px;font-size:12px}
button{cursor:pointer}.status{font-size:11px;color:#aaa;margin-left:auto}
.error{position:absolute;inset:0;display:none;align-items:center;justify-content:center;text-align:center;padding:20px;background:#080808;color:#eee}
@media(max-width:520px){.controls{gap:5px;padding:6px}.status{width:100%;margin:0}}
</style>
</head>
<body>
<div class="player" id="player">
<video id="video" controls playsinline autoplay crossorigin="anonymous"></video>
<div class="controls">
<select id="quality" aria-label="Qualidade"><option value="-1">Qualidade automática</option></select>
<select id="audio" aria-label="Faixa de áudio"><option value="-1">Áudio padrão</option></select>
<select id="subs" aria-label="Legendas"><option value="-1">Sem legenda</option></select>
<button id="fullscreen" type="button">Tela cheia</button>
<span class="status" id="status">Preparando reprodução…</span>
</div>
<div class="error" id="error" role="alert"></div>
</div>
<script>
(function(){
 const source="$safeUrl";
 const video=document.getElementById('video');
 const quality=document.getElementById('quality');
 const audio=document.getElementById('audio');
 const subs=document.getElementById('subs');
 const status=document.getElementById('status');
 const error=document.getElementById('error');
 let hls=null,dash=null;
 const label=(x,fallback)=>x.name||x.lang||x.label||fallback;
 function showError(message){error.textContent=message;error.style.display='flex';status.textContent='Falha na reprodução';}
 function addOption(select,value,text){const o=document.createElement('option');o.value=String(value);o.textContent=text;select.appendChild(o);}
 function setupTracks(){
   if(!hls)return;
   quality.innerHTML='<option value="-1">Qualidade automática</option>';
   hls.levels.forEach((level,index)=>addOption(quality,index,level.height?level.height+'p'+(level.bitrate?' · '+Math.round(level.bitrate/1000)+' kbps':''):'Nível '+(index+1)));
   audio.innerHTML='<option value="-1">Áudio padrão</option>';
   hls.audioTracks.forEach((track,index)=>addOption(audio,index,label(track,'Áudio '+(index+1))));
   subs.innerHTML='<option value="-1">Sem legenda</option>';
   hls.subtitleTracks.forEach((track,index)=>addOption(subs,index,label(track,'Legenda '+(index+1))));
 }
 quality.addEventListener('change',()=>{if(hls)hls.currentLevel=Number(quality.value);});
 audio.addEventListener('change',()=>{if(hls&&Number(audio.value)>=0)hls.audioTrack=Number(audio.value);});
 subs.addEventListener('change',()=>{if(hls)hls.subtitleTrack=Number(subs.value);});
 document.getElementById('fullscreen').addEventListener('click',()=>{
   const p=document.getElementById('player');
   if(document.fullscreenElement)document.exitFullscreen?.();
   else (p.requestFullscreen||p.webkitRequestFullscreen)?.call(p);
 });
 video.addEventListener('playing',()=>{status.textContent='Reproduzindo';error.style.display='none';});
 video.addEventListener('waiting',()=>{status.textContent='Carregando…';});
 video.addEventListener('error',()=>{if(!hls&&!dash)showError('Este navegador não conseguiu abrir o arquivo de vídeo.');});
 const isHls=/\.m3u8($|\?)/i.test(source);
 const isDash=/\.mpd($|\?)/i.test(source);
 if(isHls && window.Hls && Hls.isSupported()){
   hls=new Hls({enableWorker:true,lowLatencyMode:true,backBufferLength:90,
     maxBufferLength:30,manifestLoadingMaxRetry:4,levelLoadingMaxRetry:4,
     fragLoadingMaxRetry:6});
   hls.attachMedia(video);
   hls.on(Hls.Events.MEDIA_ATTACHED,()=>hls.loadSource(source));
   hls.on(Hls.Events.MANIFEST_PARSED,()=>{setupTracks();status.textContent='Transmissão pronta';video.play().catch(()=>{});});
   hls.on(Hls.Events.ERROR,(_,data)=>{
     if(!data.fatal)return;
     if(data.type===Hls.ErrorTypes.NETWORK_ERROR)hls.startLoad();
     else if(data.type===Hls.ErrorTypes.MEDIA_ERROR)hls.recoverMediaError();
     else showError('A fonte HLS encerrou a transmissão ou recusou a reprodução.');
   });
 }else if(isDash && window.dashjs){
   dash=dashjs.MediaPlayer().create();
   dash.initialize(video,source,true);
   dash.updateSettings({streaming:{abr:{autoSwitchBitrate:{video:true}}}});
   dash.on(dashjs.MediaPlayer.events.STREAM_INITIALIZED,()=>{status.textContent='Transmissão pronta';});
   dash.on(dashjs.MediaPlayer.events.ERROR,()=>showError('Não foi possível iniciar a transmissão DASH.'));
 }else{
   video.src=source;
   video.addEventListener('loadedmetadata',()=>{status.textContent='Vídeo pronto';},{once:true});
   video.play().catch(()=>{status.textContent='Toque em reproduzir para iniciar';});
 }
})();
</script>
</body>
</html>
''';
}
