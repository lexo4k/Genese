import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

const isEmbedSupported = true;

final _registered = <String>{};
final _mediaRegistered = <String>{};
final _mediaFrames = <String, web.HTMLIFrameElement>{};
final _mediaErrorCallbacks = <String, ValueChanged<String>>{};
bool _messageListenerRegistered = false;

Widget buildEmbed(
  String url, {
  ValueChanged<String>? onPlaybackError,
}) => _buildFrame(url, media: false);

/// Browser-native video surface with HLS.js track and quality selection.
/// Playback errors are sent back to Flutter so the next source can be tried.
Widget buildMediaPlayer(
  String url, {
  ValueChanged<String>? onPlaybackError,
}) {
  final viewType = 'telaviva-media-${url.hashCode}';
  if (onPlaybackError == null) {
    _mediaErrorCallbacks.remove(viewType);
  } else {
    _mediaErrorCallbacks[viewType] = onPlaybackError;
  }
  _registerMediaMessageListener();
  return _buildFrame(url, media: true);
}

void _registerMediaMessageListener() {
  if (_messageListenerRegistered) return;
  _messageListenerRegistered = true;
  web.window.addEventListener('message', ((web.Event event) {
    final message = event as web.MessageEvent;
    final data = message.data.toString();
    const prefix = 'TELAVIVA_PLAYBACK_ERROR:';
    if (!data.startsWith(prefix)) return;

    for (final entry in _mediaFrames.entries) {
      if (message.source == entry.value.contentWindow) {
        final detail = data.substring(prefix.length);
        _mediaErrorCallbacks[entry.key]?.call(
          detail.isEmpty ? 'Falha ao reproduzir esta fonte no navegador.' : detail,
        );
        return;
      }
    }
  }).toJS);
}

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
        ..setAttribute('loading', 'eager');

      if (media) {
        frame.setAttribute('sandbox',
            'allow-scripts allow-same-origin allow-forms allow-presentation');
        frame.setAttribute('srcdoc', _playerDocument(url));
        _mediaFrames[viewType] = frame;
      } else {
        // StreamBetter explicitly requires an unsandboxed iframe: its own
        // documentation warns that sandbox blocks the player scripts and
        // prevents playback. Keep the restrictive sandbox for other embeds.
        final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
        final requiresUnsandboxedFrame = host == 'streambetter.me' ||
            host.endsWith('.streambetter.me') ||
            host == 'bingeapi.st' ||
            host.endsWith('.bingeapi.st') ||
            host == 'embed.vidrift.net' ||
            host.endsWith('.embed.vidrift.net') ||
            host == 'embed.vidrift.in' ||
            host.endsWith('.embed.vidrift.in');
        frame.src = url;
        if (!requiresUnsandboxedFrame) {
          frame.setAttribute('sandbox',
              'allow-scripts allow-same-origin allow-forms allow-presentation');
        }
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
  final safeUrl = jsonEncode(url).replaceAll('<', r'\u003C');
  return '''
<!doctype html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline' https://cdn.jsdelivr.net https://cdn.dashjs.org; worker-src blob:; style-src 'unsafe-inline'; connect-src https: blob:; media-src https: blob:; img-src https: data: blob:; font-src data:; object-src 'none'; base-uri 'none'; form-action 'none'">
<script src="https://cdn.jsdelivr.net/npm/hls.js@1.5.15"></script>
<script src="https://cdn.dashjs.org/latest/dash.all.min.js"></script>
<style>
*{box-sizing:border-box}
html,body{margin:0;width:100%;height:100%;overflow:hidden;background:#050607;color:#f7f7f5;font:13px Inter,system-ui,-apple-system,sans-serif}
.player{position:relative;width:100%;height:100%;display:flex;flex-direction:column;background:radial-gradient(ellipse at 50% 42%,#151719 0%,#050607 72%);isolation:isolate}
video{width:100%;height:100%;min-height:0;object-fit:contain;background:#000;flex:1;accent-color:#d7b66b}
.controls{display:flex;gap:8px;align-items:center;flex-wrap:wrap;padding:11px 13px;background:linear-gradient(180deg,#151719 0%,#0b0c0e 100%);border-top:1px solid rgba(255,255,255,.1);box-shadow:0 -10px 30px rgba(0,0,0,.24)}
select,button{max-width:100%;min-height:42px;background:#202326;color:#f5f4f0;border:1px solid #34383b;border-radius:9px;padding:9px 13px;font:600 12px Inter,system-ui,sans-serif;letter-spacing:.01em;outline:none}
select:focus-visible,button:focus-visible{border-color:#f1d58f;box-shadow:0 0 0 3px rgba(215,182,107,.38);outline:2px solid #f1d58f;outline-offset:2px}
button{cursor:pointer;background:linear-gradient(180deg,#e5c982,#c7a65b);border-color:#d7b66b;color:#171512;font-weight:800}
button:hover{filter:brightness(1.07)}
.transport{display:flex;gap:6px;align-items:center}
.transport button{min-width:48px}
.player:fullscreen{width:100vw;height:100vh;background:#000}\n.player.is-fullscreen{position:fixed;inset:0;width:100vw;height:100vh;z-index:2147483647;background:#000}
.player:fullscreen video{flex:1;min-height:0}
.player:fullscreen .controls{padding:14px 20px;gap:12px}
@media(min-width:1100px) and (min-height:600px){.controls{gap:12px;padding:14px 20px}select,button{min-height:50px;padding:12px 17px;font-size:14px}.transport button{min-width:62px}.status{font-size:12px;padding:9px 13px}}
@media(orientation:landscape) and (min-width:800px){.player{background:#000}.controls{padding:12px 18px}}

.shield{display:inline-flex;align-items:center;gap:6px;padding:7px 10px;border:1px solid rgba(215,182,107,.28);border-radius:999px;background:rgba(215,182,107,.08);color:#d7c59b;font-size:10px;font-weight:600;letter-spacing:.02em}\n.status{display:inline-flex;align-items:center;gap:7px;margin-left:auto;padding:7px 10px;border:1px solid #303438;border-radius:999px;background:#171a1c;color:#b8b9b6;font-size:10px;font-weight:600;letter-spacing:.02em}
.status:before{content:"";width:6px;height:6px;border-radius:50%;background:#d7b66b;box-shadow:0 0 10px rgba(215,182,107,.45)}
.error{position:absolute;inset:0;z-index:3;display:none;align-items:center;justify-content:center;text-align:center;padding:24px;background:radial-gradient(ellipse at center,#17191b 0%,#050607 76%);color:#eee;font-size:14px;line-height:1.55}
@media(max-width:520px){.controls{gap:6px;padding:8px}.controls select,.controls button{flex:1 1 calc(50% - 6px);min-width:0}.status{width:100%;justify-content:center;margin:2px 0 0}.error{font-size:13px;padding:18px}}
</style>
</head>
<body>
<div class="player" id="player">
<video id="video" controls playsinline webkit-playsinline autoplay></video>
<div class="controls">
<div class="transport" aria-label="Controles de reprodução">
<button id="playPause" type="button" aria-label="Reproduzir ou pausar">Pausar</button>
<button id="back10" type="button" aria-label="Voltar 10 segundos">−10 s</button>
<button id="forward10" type="button" aria-label="Avançar 10 segundos">+10 s</button>
<button id="mute" type="button" aria-label="Ativar ou desativar som">Som</button>
</div>
<select id="quality" aria-label="Qualidade"><option value="-1">Qualidade automática</option></select>
<select id="audio" aria-label="Faixa de áudio"><option value="-1">Áudio padrão</option></select>
<select id="subs" aria-label="Legendas"><option value="-1">Sem legenda</option></select>
<select id="ratio" aria-label="Proporção da tela"><option value="auto">Proporção automática</option><option value="contain">Ajustar à tela</option><option value="cover">Preencher tela</option><option value="16:9">16:9</option><option value="4:3">4:3</option><option value="fill">Esticar imagem</option></select>
<button id="fullscreen" type="button">Tela cheia</button>
<span class="shield" title="Pop-ups e navegação externa bloqueados neste player">Shield ativo</span>\n<span class="status" id="status">Preparando reprodução…</span>
</div>
<div class="error" id="error" role="alert"></div>
</div>
<script>
(function(){
 const source=$safeUrl;
 const video=document.getElementById('video');
 const quality=document.getElementById('quality');
 const audio=document.getElementById('audio');
 const subs=document.getElementById('subs');
 const ratio=document.getElementById('ratio');
 const status=document.getElementById('status');
 const error=document.getElementById('error');
 let hls=null,dash=null,dashAudioTracks=[],networkFailures=0,mediaRecoveries=0;
 // A source can hang forever without firing a media error. Bound startup so
 // Flutter can move on to the next candidate instead of showing 0:00 forever.
 let startupTimer=setTimeout(()=>{
   if(video.readyState<2)showError('A fonte não entregou dados de vídeo dentro do tempo limite.');
 },25000);
 const markMediaReady=()=>{if(startupTimer){clearTimeout(startupTimer);startupTimer=null;}};
 const label=(x,fallback)=>x.name||x.lang||x.label||fallback;
 function audioLabel(track,index){
   const name=String(track.name||'').trim();
   const generic=/^(audio|track|stream)[ _-]*[0-9]*\$/i.test(name);
   if(name&&!generic)return name;
   const lang=String(track.lang||'').toLowerCase().replaceAll('_','-');
   const names={'pt-br':'Português (Brasil)','pt-pt':'Português (Portugal)','pt':'Português',
     'en':'English','en-us':'English (US)','en-gb':'English (UK)','es':'Español',
     'es-419':'Español (Latinoamérica)','fr':'Français','de':'Deutsch','it':'Italiano',
     'ja':'日本語','ko':'한국어','zh':'中文'};
   return names[lang]||track.label||('Áudio '+(index+1));
 }
 function showError(message){error.textContent=message;error.style.display='flex';status.textContent='Falha na reprodução';try{parent.postMessage('TELAVIVA_PLAYBACK_ERROR:'+message,'*');}catch(_){}}
 function addOption(select,value,text){const o=document.createElement('option');o.value=String(value);o.textContent=text;select.appendChild(o);}
 function audioPriority(track){
   const lang=String(track.lang||track.language||'').trim().toLowerCase().replaceAll('_','-');
   const name=String(track.name||track.label||'').trim().toLowerCase();
   const meta=(lang+' '+name).normalize('NFD').replace(/[\u0300-\u036f]/g,'');
   if(/pt-pt|ptpt|portugal|european portuguese/.test(meta))return 0;
   if(/pt-br|ptbr|por-br|porbr|brazilian|brasil|brazil|portugues do brasil/.test(meta))return 300;
   if(/(^|[\s_-])(pt|por|portuguese|portugues)([\s_-]|\$)/.test(meta))return 200;
   return 0;
 }
 function setupTracks(){
   if(!hls)return;
   quality.innerHTML='<option value="-1">Qualidade automática</option>';
   hls.levels.forEach((level,index)=>addOption(quality,index,level.height?level.height+'p'+(level.bitrate?' · '+Math.round(level.bitrate/1000)+' kbps':''):'Nível '+(index+1)));
   audio.innerHTML='<option value="-1">Áudio padrão</option>';
   hls.audioTracks.forEach((track,index)=>addOption(audio,index,audioLabel(track,index)));
   const preferred=hls.audioTracks.map((track,index)=>({index,score:audioPriority(track)}))
     .filter(item=>item.score>0).sort((a,b)=>b.score-a.score)[0];
   if(preferred){hls.audioTrack=preferred.index;audio.value=String(preferred.index);}
   subs.innerHTML='<option value="-1">Sem legenda</option>';
   hls.subtitleTracks.forEach((track,index)=>addOption(subs,index,label(track,'Legenda '+(index+1))));
 }
 quality.addEventListener('change',()=>{if(hls)hls.currentLevel=Number(quality.value);});
 audio.addEventListener('change',()=>{const index=Number(audio.value);if(hls&&index>=0)hls.audioTrack=index;else if(dash&&dashAudioTracks[index])dash.setCurrentTrack(dashAudioTracks[index]);});
 subs.addEventListener('change',()=>{if(hls)hls.subtitleTrack=Number(subs.value);});
 ratio.addEventListener('change',()=>{
   const mode=ratio.value;
   video.style.objectFit=(mode==='cover'||mode==='fill')?mode:'contain';
   video.style.aspectRatio=(mode==='16:9')?'16 / 9':(mode==='4:3'?'4 / 3':'');
   video.style.width='100%';
   video.style.height='100%';
   status.textContent=mode==='auto'?'Proporção automática':
     (mode==='contain'?'Imagem ajustada sem cortes':
     (mode==='cover'?'Tela preenchida · pode cortar as bordas':
     (mode==='fill'?'Imagem esticada':('Proporção '+mode))));
 });
 const player=document.getElementById('player');
 const playPause=document.getElementById('playPause');
 const mute=document.getElementById('mute');
 function syncPlayButton(){playPause.textContent=video.paused?'Reproduzir':'Pausar';}
 video.addEventListener('play',syncPlayButton);
 video.addEventListener('pause',syncPlayButton);
 playPause.addEventListener('click',()=>{if(video.paused)video.play().catch(()=>{});else video.pause();});
 document.getElementById('back10').addEventListener('click',()=>{video.currentTime=Math.max(0,(video.currentTime||0)-10);});
 document.getElementById('forward10').addEventListener('click',()=>{if(Number.isFinite(video.duration))video.currentTime=Math.min(video.duration,video.currentTime+10);else video.currentTime+=10;});
 mute.addEventListener('click',()=>{video.muted=!video.muted;mute.textContent=video.muted?'Sem som':'Som';});
 video.addEventListener('volumechange',()=>{mute.textContent=video.muted?'Sem som':'Som';});
 const fullscreenButton=document.getElementById('fullscreen');
 function enterFullscreen(){
   const request=player.requestFullscreen||player.webkitRequestFullscreen;
   if(request){
     try{
       const result=request.call(player);
       if(result&&typeof result.catch==='function'){
         result.catch(()=>{
           if(typeof video.webkitEnterFullscreen==='function')video.webkitEnterFullscreen();
           else player.classList.add('is-fullscreen');
         });
       }
       return;
     }catch(_){}
   }
   if(typeof video.webkitEnterFullscreen==='function')video.webkitEnterFullscreen();
   else player.classList.add('is-fullscreen');
 }
 function exitFullscreen(){
   if(document.fullscreenElement&&document.exitFullscreen){document.exitFullscreen().catch(()=>player.classList.remove('is-fullscreen'));}
   else if(typeof video.webkitExitFullscreen==='function'){video.webkitExitFullscreen();}
   else player.classList.remove('is-fullscreen');
 }
 fullscreenButton.addEventListener('click',()=>{
   if(document.fullscreenElement||player.classList.contains('is-fullscreen'))exitFullscreen();
   else enterFullscreen();
 });
 function syncFullscreenButton(){
   const active=!!document.fullscreenElement||player.classList.contains('is-fullscreen');
   fullscreenButton.textContent=active?'Sair da tela cheia':'Tela cheia';
 }
 document.addEventListener('fullscreenchange',syncFullscreenButton);
 video.addEventListener('webkitbeginfullscreen',syncFullscreenButton);
 video.addEventListener('webkitendfullscreen',syncFullscreenButton);
 // TV remotes commonly send media keys or arrows to the focused video surface.
 document.addEventListener('keydown',(event)=>{
   const target=event.target;
   const editing=target instanceof HTMLInputElement||target instanceof HTMLSelectElement||target instanceof HTMLTextAreaElement;
   if(editing)return;
   const key=event.key.toLowerCase();
   if(key===' '||key==='k'||key==='media play pause'){
     event.preventDefault();if(video.paused)video.play().catch(()=>{});else video.pause();
   }else if(key==='arrowleft'){
     event.preventDefault();video.currentTime=Math.max(0,(video.currentTime||0)-10);
   }else if(key==='arrowright'){
     event.preventDefault();video.currentTime=Number.isFinite(video.duration)?Math.min(video.duration,video.currentTime+10):video.currentTime+10;
   }else if(key==='arrowup'){
     event.preventDefault();video.volume=Math.min(1,video.volume+0.05);
   }else if(key==='arrowdown'){
     event.preventDefault();video.volume=Math.max(0,video.volume-0.05);
   }else if(key==='f'){
     event.preventDefault();if(document.fullscreenElement||player.classList.contains('is-fullscreen'))exitFullscreen();
     else enterFullscreen();
   }else if(key==='m'){
     event.preventDefault();video.muted=!video.muted;
   }
 });
 video.addEventListener('loadeddata',markMediaReady,{once:true});
 video.addEventListener('playing',()=>{markMediaReady();status.textContent='Reproduzindo';error.style.display='none';});
 video.addEventListener('waiting',()=>{status.textContent='Carregando…';});
 video.addEventListener('error',()=>{const code=video.error?.code;showError(code===4?'O navegador não suporta o formato ou o endereço do vídeo.':'O navegador não conseguiu carregar o vídeo.');});
 let sourcePath='';
 try{sourcePath=new URL(source,window.location.href).pathname.toLowerCase();}catch(_){showError('O endereço da transmissão é inválido.');return;}
 const isHls=sourcePath.endsWith('.m3u8');
 const isDash=sourcePath.endsWith('.mpd');
 if(isHls && window.Hls && Hls.isSupported()){
   hls=new Hls({enableWorker:true,lowLatencyMode:true,backBufferLength:90,
     maxBufferLength:30,manifestLoadingMaxRetry:4,levelLoadingMaxRetry:4,
     fragLoadingMaxRetry:6});
   hls.attachMedia(video);
   hls.on(Hls.Events.MEDIA_ATTACHED,()=>hls.loadSource(source));
   hls.on(Hls.Events.MANIFEST_PARSED,()=>{setupTracks();status.textContent='Transmissão pronta';video.play().catch(()=>{status.textContent='Toque em reproduzir para iniciar';});});
   hls.on(Hls.Events.ERROR,(_,data)=>{
     if(!data.fatal)return;
     if(data.type===Hls.ErrorTypes.NETWORK_ERROR && networkFailures++<2)hls.startLoad();
     else if(data.type===Hls.ErrorTypes.MEDIA_ERROR && mediaRecoveries++<1)hls.recoverMediaError();
     else showError('A fonte HLS falhou ao carregar ou decodificar a transmissão.');
   });
 }else if(isDash && window.dashjs){
   dash=dashjs.MediaPlayer().create();
   dash.initialize(video,source,true);
   dash.updateSettings({streaming:{abr:{autoSwitchBitrate:{video:true}}}});
   dash.on(dashjs.MediaPlayer.events.STREAM_INITIALIZED,()=>{
     dashAudioTracks=dash.getTracksFor('audio')||[];
     audio.innerHTML='<option value="-1">Áudio padrão</option>';
     dashAudioTracks.forEach((track,index)=>addOption(audio,index,audioLabel(track,index)));
     const preferred=dashAudioTracks.map((track,index)=>({index,score:audioPriority(track)}))
       .filter(item=>item.score>0).sort((a,b)=>b.score-a.score)[0];
     if(preferred){dash.setCurrentTrack(dashAudioTracks[preferred.index]);audio.value=String(preferred.index);}
     status.textContent='Transmissão pronta';
   });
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
