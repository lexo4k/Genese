import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;
import 'package:telaviva/core/widgets/embed/embed_sandbox_policy.dart';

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
        // Only providers with explicit documentation forbidding sandbox
        // run unsandboxed. Unknown and all other external pages stay isolated.
        final requiresUnsandboxedFrame =
            providerRequiresUnsandboxedIframe(url);
        final uri = Uri.tryParse(url);
        final host = uri?.host.toLowerCase() ?? '';
        final isYouTube = (host == 'youtube.com' ||
                host.endsWith('.youtube.com') ||
                host == 'youtube-nocookie.com' ||
                host.endsWith('.youtube-nocookie.com')) &&
            (uri?.path.startsWith('/embed/') ?? false);
        if (isYouTube) {
          frame.setAttribute('sandbox',
              'allow-scripts allow-same-origin allow-forms allow-presentation');
          frame.setAttribute('srcdoc', _youtubeDocument(url));
        } else if (_isStreamBetterMediaPage(url)) {
          frame.setAttribute('srcdoc', _streamBetterEmbedDocument(url));
        } else {
          frame.src = url;
          if (!requiresUnsandboxedFrame) {
            frame.setAttribute('sandbox',
                'allow-scripts allow-same-origin allow-forms allow-presentation');
          }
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

String _youtubeDocument(String url) {
  final safeUrl = jsonEncode(url).replaceAll('<', r'\u003C');
  return '''
<!doctype html>
<html lang="pt-BR"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
<style>
*{box-sizing:border-box}html,body,#player{margin:0;width:100%;height:100%;overflow:hidden;background:#000}
#player{position:relative;color:#fff;font:14px system-ui,sans-serif}#stage{position:absolute;inset:0;background:#000}
iframe{position:absolute;inset:0;width:100%;height:100%;border:0;pointer-events:none}
#brand{position:absolute;top:14px;left:14px;padding:7px 11px;border-radius:20px;background:#0009;font-size:10px;font-weight:800;letter-spacing:2px;pointer-events:none}
#center{position:absolute;left:50%;top:50%;transform:translate(-50%,-50%);width:76px;height:76px;border-radius:50%;border:1px solid #ffffff66;background:#0008;color:#fff;font-size:30px}
#bar{position:absolute;left:12px;right:12px;bottom:12px;display:flex;align-items:center;justify-content:space-between;padding:10px 12px;border-radius:12px;background:#08090bdc}
button{color:#fff;background:#1b1b1bcc;border:1px solid #ffffff30;border-radius:9px;padding:10px 14px;font-weight:700}
#player.hidden #brand,#player.hidden #center,#player.hidden #bar{opacity:0;pointer-events:none;transition:opacity .2s}#player.hidden{cursor:none}
</style></head><body>
<div id="player"><div id="stage"><iframe id="stream" allow="autoplay; encrypted-media; picture-in-picture; fullscreen" allowfullscreen></iframe></div>
<div id="brand">TELAVIVA · AO VIVO</div><button id="center" aria-label="Reproduzir ou pausar">▶</button>
<div id="bar"><span>Transmissão ao vivo</span><button id="full">Tela cheia</button></div></div>
<script>
(function(){
 const source=new URL($safeUrl,window.location.href);
 source.searchParams.set('enablejsapi','1');source.searchParams.set('controls','0');
 source.searchParams.set('playsinline','1');source.searchParams.set('autoplay','0');
 source.searchParams.set('origin',window.location.origin);
 const frame=document.getElementById('stream'),player=document.getElementById('player'),center=document.getElementById('center');
 frame.src=source.toString();let playing=false,timer=null;
 function command(name){frame.contentWindow.postMessage(JSON.stringify({event:'command',func:name,args:[]}), '*');}
 function show(){player.classList.remove('hidden');if(timer)clearTimeout(timer);if(playing)timer=setTimeout(()=>player.classList.add('hidden'),4000);}
 function toggle(){if(player.classList.contains('hidden'))show();else{if(timer)clearTimeout(timer);player.classList.add('hidden');}}
 function sync(){center.textContent=playing?'Ⅱ':'▶';center.setAttribute('aria-label',playing?'Pausar':'Reproduzir');}
 function togglePlay(){playing=!playing;command(playing?'playVideo':'pauseVideo');sync();show();}
 document.getElementById('stage').addEventListener('click',toggle);
 center.addEventListener('click',e=>{e.stopPropagation();togglePlay();});
 document.getElementById('full').addEventListener('click',e=>{e.stopPropagation();if(document.fullscreenElement)document.exitFullscreen();else player.requestFullscreen?.();show();});
 document.addEventListener('keydown',e=>{if(e.key===' '||e.key==='k'){e.preventDefault();togglePlay();}});
 show();
})();
</script></body></html>
''';
}

String _playerDocument(String url) {
  final safeUrl = jsonEncode(url).replaceAll('<', r'\u003C');
  return '''
<!doctype html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
<script src="https://cdn.jsdelivr.net/npm/hls.js@1.5.15"></script>
<script src="https://cdn.dashjs.org/latest/dash.all.min.js"></script>
<style>
*{box-sizing:border-box}
html,body{margin:0;width:100%;height:100%;overflow:hidden;background:#000;color:#f7f7f5;font:13px Inter,system-ui,-apple-system,sans-serif}
.player{position:relative;width:100%;height:100%;display:flex;flex-direction:column;background:#050607;isolation:isolate}
.stage{position:relative;flex:1;min-height:0;display:flex;align-items:center;justify-content:center;background:radial-gradient(ellipse at 50% 45%,#17191b 0%,#000 72%)}
video{width:100%;height:100%;min-height:0;object-fit:contain;background:#000;flex:1;accent-color:#ed1c2e}
.brand{position:absolute;top:15px;left:17px;z-index:2;display:flex;align-items:center;gap:9px;padding:8px 12px;border:1px solid rgba(255,255,255,.12);border-radius:12px;background:rgba(8,9,10,.62);backdrop-filter:blur(14px);font-size:11px;font-weight:800;letter-spacing:.16em;color:#f6f4ee;text-transform:uppercase;pointer-events:none}
.brand-mark{width:8px;height:8px;border-radius:3px;background:#ed1c2e;box-shadow:0 0 14px rgba(237,28,46,.65)}
.center-play{position:absolute;left:50%;top:50%;transform:translate(-50%,-50%);z-index:2;width:84px;height:84px;min-height:84px;border:0;border-radius:50%;display:grid;place-items:center;background:linear-gradient(145deg,#ff354b,#c80f27);color:#fff;box-shadow:0 0 0 8px rgba(237,28,46,.16),0 14px 48px rgba(0,0,0,.62);font-size:30px;padding:0;transition:transform .18s,filter .18s}
.center-play:hover{transform:translate(-50%,-50%) scale(1.08);filter:brightness(1.12);color:#fff}
.player.is-playing .center-play{opacity:0;pointer-events:none;transform:translate(-50%,-50%) scale(.94);transition:opacity .22s,transform .22s}
.player.is-paused .center-play{opacity:1;pointer-events:auto;transform:translate(-50%,-50%) scale(1)}
.player.controls-hidden .controls,.player.controls-hidden .brand,.player.controls-hidden .status,.player.controls-hidden .center-play{opacity:0;pointer-events:none;transition:opacity .22s}
.player.controls-hidden{cursor:none}
.player.controls-hidden .stage{cursor:none}
.player.controls-hidden .error{opacity:1;pointer-events:auto}
.player.is-paused .stage:after{content:"";position:absolute;inset:0;pointer-events:none;background:linear-gradient(180deg,rgba(0,0,0,.12),transparent 30%,rgba(0,0,0,.16))}
.controls{display:grid;grid-template-columns:minmax(190px,1.15fr) repeat(4,minmax(100px,.72fr)) auto;gap:12px;align-items:end;padding:14px 20px 16px;background:linear-gradient(180deg,rgba(17,18,21,.98),#08090b);border-top:1px solid rgba(255,255,255,.1);box-shadow:0 -16px 40px rgba(0,0,0,.34)}
.timeline{grid-column:1/-1;display:flex;align-items:center;gap:13px;width:100%;padding:0 3px 8px;color:#c8c9cc;font-size:11px;font-variant-numeric:tabular-nums}
.timeline input{flex:1;min-width:50px;height:6px;accent-color:#ff3047;cursor:pointer;transition:height .15s}.timeline input:hover{height:6px}
select,button{max-width:100%;min-height:48px;background:#202329;color:#fff;border:1px solid #555b65;border-radius:12px;padding:10px 14px;font:700 13px Inter,system-ui,sans-serif;letter-spacing:.01em;outline:none;box-shadow:0 3px 12px rgba(0,0,0,.28)}
select{width:100%;cursor:pointer;appearance:auto;background-color:#17191d}
select:focus-visible,button:focus-visible{border-color:#ff5361;box-shadow:0 0 0 3px rgba(237,28,46,.3);outline:2px solid #ff5361;outline-offset:2px}
button{cursor:pointer;background:#191b20;border-color:#393b40;color:#f4f4f4;font-weight:700}
button:hover{filter:brightness(1.18);border-color:#ff4055}#fullscreen{background:linear-gradient(145deg,#f52b42,#b90d24);border-color:#ff5264;color:#fff;box-shadow:0 4px 18px rgba(237,28,46,.28)}
.transport{display:flex;gap:7px;align-items:center;align-self:end}
.transport button{min-width:42px;padding:9px 10px}.transport button:first-child{min-width:92px;background:linear-gradient(180deg,#ef2639,#c91427);border-color:#ed1c2e;color:#fff}.transport button:first-child:hover{filter:brightness(1.1)}
.control-group{display:flex;flex-direction:column;gap:7px;min-width:0}
.control-group label{font-size:9px;line-height:1;text-transform:uppercase;letter-spacing:.14em;color:#a2a4aa;font-weight:800;padding-left:3px}
.status{position:absolute;top:16px;right:18px;z-index:2;justify-self:end;margin:0}
.player:fullscreen{width:100vw;height:100vh;background:#000}
.player.is-fullscreen{position:fixed;inset:0;width:100vw;height:100vh;z-index:2147483647;background:#000}
.player:fullscreen video{flex:1;min-height:0}
.player:fullscreen .controls{padding:14px 20px;gap:12px}
@media(min-width:1100px) and (min-height:600px){.controls{gap:14px;padding:16px 26px 18px}.control-group select{min-height:46px;padding:11px 13px;font-size:13px}.transport button{min-width:48px;min-height:46px}.transport button:first-child{min-width:104px}.status{font-size:10px;padding:7px 12px}}
@media(orientation:landscape) and (min-width:901px){.player{background:#000}.controls{padding:12px 18px}}
.status{display:inline-flex;align-items:center;gap:7px;padding:7px 10px;border:1px solid rgba(255,255,255,.12);border-radius:999px;background:rgba(12,14,16,.76);backdrop-filter:blur(12px);color:#e1e1e1;font-size:10px;font-weight:600;letter-spacing:.02em}
.status:before{content:"";width:6px;height:6px;border-radius:50%;background:#ed1c2e;box-shadow:0 0 10px rgba(237,28,46,.55)}
.error{position:absolute;inset:0;z-index:3;display:none;align-items:center;justify-content:center;text-align:center;padding:24px;background:radial-gradient(ellipse at center,#17191b 0%,#050607 76%);color:#eee;font-size:14px;line-height:1.55}
@media(max-width:900px){.controls{grid-template-columns:repeat(2,minmax(0,1fr));gap:10px;padding:12px}.timeline{grid-column:1/-1}.transport{grid-column:1/-1;justify-content:flex-start}.transport button{flex:0 1 auto;min-width:48px}.transport button:first-child{flex:1}.control-group{min-width:0}.control-group select{width:100%;min-height:43px;font-size:11px;padding:8px 9px}.status{top:10px;right:10px;font-size:9px;padding:6px 8px}.brand{top:10px;left:10px;font-size:9px;padding:7px 10px}.center-play{width:64px;height:64px;min-height:64px;font-size:21px}.error{font-size:13px;padding:18px}} @media(max-width:380px){.controls{gap:8px;padding:10px}.transport{gap:5px}.transport button{min-width:42px;padding:8px 7px;font-size:11px}.transport button:first-child{min-width:76px}.control-group select{font-size:10px}}
</style>
</head>
<body>
<div class="player" id="player">
<div class="stage">
<video id="video" playsinline webkit-playsinline autoplay></video>
<div class="brand"><span class="brand-mark"></span>TelaViva</div>
<button id="centerPlay" class="center-play" type="button" aria-label="Reproduzir vídeo">▶</button>
</div>
<div class="controls">
<div class="timeline" aria-label="Linha do tempo">
<span id="currentTime">00:00</span>
<input id="seek" type="range" min="0" max="1000" value="0" step="1" aria-label="Posição do vídeo">
<span id="duration">00:00</span>
</div>
<div class="transport" aria-label="Controles de reprodução">
<button id="playPause" type="button" aria-label="Reproduzir ou pausar">▶ / Ⅱ</button>
<button id="back10" type="button" aria-label="Voltar 10 segundos">↶ 10</button>
<button id="forward10" type="button" aria-label="Avançar 10 segundos">10 ↷</button>
<button id="mute" type="button" aria-label="Ativar ou desativar som">Som</button>
</div>
<div class="control-group"><label for="quality">Qualidade</label><select id="quality" aria-label="Qualidade"><option value="-1">Automática</option></select></div>
<div class="control-group"><label for="audio">Áudio</label><select id="audio" aria-label="Faixa de áudio"><option value="-1">Padrão</option></select></div>
<div class="control-group"><label for="subs">Legendas</label><select id="subs" aria-label="Legendas"><option value="-1">Desativadas</option></select></div>
<div class="control-group"><label for="ratio">Tela</label><select id="ratio" aria-label="Proporção da tela"><option value="auto">Automática</option><option value="contain">Ajustar à tela</option><option value="cover">Preencher tela</option><option value="16:9">16:9</option><option value="4:3">4:3</option><option value="fill">Esticar imagem</option></select></div>
<button id="fullscreen" type="button">⛶ Tela cheia</button>
<span class="status" id="status">Preparando reprodução…</span>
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
 const seek=document.getElementById('seek');
 const currentTimeLabel=document.getElementById('currentTime');
 const durationLabel=document.getElementById('duration');
 function formatTime(value){
   if(!Number.isFinite(value)||value<0)return '00:00';
   const seconds=Math.floor(value),hours=Math.floor(seconds/3600);
   const minutes=Math.floor((seconds%3600)/60),rest=seconds%60;
   return hours>0?hours+':'+String(minutes).padStart(2,'0')+':'+String(rest).padStart(2,'0'):
     String(minutes).padStart(2,'0')+':'+String(rest).padStart(2,'0');
 }
 function syncTimeline(){
   const duration=video.duration||0,current=video.currentTime||0;
   currentTimeLabel.textContent=formatTime(current);
   durationLabel.textContent=formatTime(duration);
   if(!seek.matches(':active'))seek.value=String(duration>0?Math.round(current/duration*1000):0);
 }
 video.addEventListener('timeupdate',syncTimeline);
 video.addEventListener('durationchange',syncTimeline);
 video.addEventListener('loadedmetadata',syncTimeline);
 seek.addEventListener('input',()=>{
   if(Number.isFinite(video.duration)&&video.duration>0){
     currentTimeLabel.textContent=formatTime(video.duration*(Number(seek.value)/1000));
   }
 });
 seek.addEventListener('change',()=>{
   if(Number.isFinite(video.duration)&&video.duration>0){
     video.currentTime=video.duration*(Number(seek.value)/1000);
   }
 });
 let hls=null,dash=null,dashAudioTracks=[],networkFailures=0,mediaRecoveries=0,startupRecoveries=0,userSelectedAudio=false;
 // A source can hang forever without firing a media error. Bound startup so
 // Flutter can move on to the next candidate instead of showing 0:00 forever.
 let startupTimer=null;
 const markMediaReady=()=>{if(startupTimer){clearTimeout(startupTimer);startupTimer=null;}};
 const recoverStartup=()=>{
   if(startupRecoveries>=1)return false;
   startupRecoveries++;
   status.textContent='Reconectando à transmissão…';
   try{
     if(hls){hls.startLoad(-1);}
     else if(dash){dash.reset();dash.initialize(video,source,true);}
     else{video.pause();video.src=source;video.load();video.play().catch(()=>{status.textContent='Toque em reproduzir para iniciar';});}
     armStartupTimer(15000);
     return true;
   }catch(_){return false;}
 };
 const armStartupTimer=(delay=25000)=>{
   if(startupTimer)clearTimeout(startupTimer);
   startupTimer=setTimeout(()=>{
     if(video.readyState>=2)return;
     if(!recoverStartup())showError('A fonte não entregou dados de vídeo após a tentativa de reconexão.');
   },delay);
 };
 armStartupTimer();
 const label=(x,fallback)=>x.name||x.lang||x.label||fallback;
 function audioLabel(track,index){
   const name=String(track.name||'').trim();
   const generic=/^(audio|track|stream)[ _-]*[0-9]*$/i.test(name);
   if(name&&!generic)return name;
   const lang=String(track.lang||'').toLowerCase().replaceAll('_','-');
   const names={'pt-br':'Português (Brasil)','pt-pt':'Português (Portugal)','pt':'Português',
     'en':'English','en-us':'English (US)','en-gb':'English (UK)','es':'Español',
     'es-419':'Español (Latinoamérica)','fr':'Français','de':'Deutsch','it':'Italiano',
     'ja':'日本語','ko':'한국어','zh':'中文'};
   return names[lang]||track.label||('Áudio '+(index+1));
 }
 function showError(message){if(startupTimer){clearTimeout(startupTimer);startupTimer=null;}error.textContent=message;error.style.display='flex';status.textContent='Falha na reprodução';try{parent.postMessage('TELAVIVA_PLAYBACK_ERROR:'+message,'*');}catch(_){}}
 function addOption(select,value,text){const o=document.createElement('option');o.value=String(value);o.textContent=text;select.appendChild(o);}
 function audioPriority(track){
   const lang=String(track.lang||track.language||'').trim().toLowerCase().replaceAll('_','-');
   const name=String(track.name||track.label||'').trim().toLowerCase();
   const meta=(lang+' '+name).normalize('NFD').replace(/[\u0300-\u036f]/g,'');
   if(/pt-pt|ptpt|portugal|european portuguese/.test(meta))return 0;
   if(/pt-br|ptbr|por-br|porbr|brazilian|brasil|brazil|portugues do brasil/.test(meta))return 300;
   if(/(^|[\\s_-])(pt|por|portuguese|portugues)([\\s_-]|$)/.test(meta))return 200;
   return 0;
 }
 function subtitlePriority(track){
   const lang=String(track.lang||track.language||'').trim().toLowerCase().replaceAll('_','-');
   const name=String(track.name||track.label||'').trim().toLowerCase();
   const meta=(lang+' '+name).normalize('NFD').replace(/[\\u0300-\\u036f]/g,'');
   if(/pt-pt|ptpt|portugal|european portuguese/.test(meta))return 0;
   if(/pt-br|ptbr|por-br|porbr|brazilian|brasil|brazil|portugues do brasil/.test(meta))return 300;
   if(/(^|[\\s_-])(pt|por|portuguese|portugues)([\\s_-]|$)/.test(meta))return 200;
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
   if(preferred&&!userSelectedAudio){hls.audioTrack=preferred.index;audio.value=String(preferred.index);}
   subs.innerHTML='<option value="-1">Sem legenda</option>';
   hls.subtitleTracks.forEach((track,index)=>addOption(subs,index,label(track,'Legenda '+(index+1))));
   // When Portuguese audio is unavailable, prefer Portuguese subtitles.
   const preferredSubtitle=hls.subtitleTracks.map((track,index)=>({index,score:subtitlePriority(track)}))
     .filter(item=>item.score>0).sort((a,b)=>b.score-a.score)[0];
   if(!preferred&&!userSelectedAudio&&preferredSubtitle){
     hls.subtitleDisplay=true;
     hls.subtitleTrack=preferredSubtitle.index;
     subs.value=String(preferredSubtitle.index);
   }
 }
 quality.addEventListener('change',()=>{if(hls)hls.currentLevel=Number(quality.value);});
 audio.addEventListener('change',()=>{const index=Number(audio.value);userSelectedAudio=index>=0;try{if(hls&&index>=0&&index<hls.audioTracks.length)hls.audioTrack=index;else if(dash&&index>=0&&dashAudioTracks[index])dash.setCurrentTrack(dashAudioTracks[index]);}catch(_){status.textContent='Esta faixa de áudio não está disponível nesta transmissão.';}});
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
 const centerPlay=document.getElementById('centerPlay');
 const playPause=document.getElementById('playPause');
 const stage=document.querySelector('.stage');
 let controlsTimer=null;
 function showControls(){
   player.classList.remove('controls-hidden');
   if(controlsTimer)clearTimeout(controlsTimer);
   if(!video.paused){
     controlsTimer=setTimeout(()=>player.classList.add('controls-hidden'),4000);
   }
 }
 function toggleControls(){
   if(player.classList.contains('controls-hidden'))showControls();
   else{
     if(controlsTimer)clearTimeout(controlsTimer);
     player.classList.add('controls-hidden');
   }
 }
 stage.addEventListener('click',(event)=>{
   if(event.target===centerPlay)return;
   toggleControls();
 });
 centerPlay.addEventListener('click',(event)=>{
   event.stopPropagation();
   if(video.paused)video.play().catch(()=>{status.textContent='Toque novamente para reproduzir';});
   else video.pause();
   showControls();
 });
 video.addEventListener('playing',showControls);
 video.addEventListener('pause',()=>{if(controlsTimer)clearTimeout(controlsTimer);player.classList.remove('controls-hidden');});
 function syncPlaybackState(){
   const paused=video.paused;
   player.classList.toggle('is-paused',paused);
   player.classList.toggle('is-playing',!paused);
   centerPlay.textContent=paused?'▶':'Ⅱ';
   centerPlay.setAttribute('aria-label',paused?'Reproduzir vídeo':'Pausar vídeo');
 }

 video.addEventListener('play',syncPlaybackState);
 video.addEventListener('pause',syncPlaybackState);
 syncPlaybackState();
 const mute=document.getElementById('mute');
 function syncPlayButton(){playPause.textContent=video.paused?'▶':'Ⅱ';playPause.setAttribute('aria-label',video.paused?'Reproduzir':'Pausar');}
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
 video.addEventListener('error',()=>{const code=video.error?.code;if(!recoverStartup())showError(code===4?'O navegador não suporta o formato ou o endereço do vídeo.':'O navegador não conseguiu carregar o vídeo.');});
 let sourcePath='';
 try{sourcePath=new URL(source,window.location.href).pathname.toLowerCase();}catch(_){showError('O endereço da transmissão é inválido.');return;}
 // TelaViva's first-party master.m3u8 endpoint currently resolves to a
 // rights-filtered progressive MP4. Do not feed that redirect to Hls.js as
 // if the response body were an HLS playlist: Hls.js then rejects the MP4.
 const parsedSource=new URL(source,window.location.href);
 const isFirstPartyProgressive=/^\\/v1\\/public\\/(movie|tv)\\/.+\\/master\\.m3u8$/.test(parsedSource.pathname);
 const isHls=sourcePath.endsWith('.m3u8')&&!isFirstPartyProgressive;
 const isDash=sourcePath.endsWith('.mpd');
 if(isHls && window.Hls && Hls.isSupported()){
   hls=new Hls({enableWorker:true,lowLatencyMode:true,backBufferLength:90,
     maxBufferLength:30,manifestLoadingMaxRetry:4,levelLoadingMaxRetry:4,
     fragLoadingMaxRetry:6});
   hls.attachMedia(video);
   hls.on(Hls.Events.MEDIA_ATTACHED,()=>hls.loadSource(source));
   hls.on(Hls.Events.MANIFEST_PARSED,()=>{setupTracks();status.textContent='Transmissão pronta';video.play().catch(()=>{status.textContent='Toque em reproduzir para iniciar';});});
   hls.on(Hls.Events.AUDIO_TRACKS_UPDATED,setupTracks);
   hls.on(Hls.Events.ERROR,(_,data)=>{
     if(!data.fatal)return;
     if(data.type===Hls.ErrorTypes.NETWORK_ERROR && networkFailures++<3){status.textContent='Conexão instável; tentando reconectar…';hls.startLoad(-1);}
     else if(data.type===Hls.ErrorTypes.MEDIA_ERROR && mediaRecoveries++<2){status.textContent='Recuperando o decodificador de vídeo…';hls.recoverMediaError();}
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

bool _isStreamBetterMediaPage(String value) {
  final uri = Uri.tryParse(value);
  final host = uri?.host.toLowerCase() ?? '';
  return (host == 'streambetter.me' || host.endsWith('.streambetter.me') || host == 'streambetter.homes' || host.endsWith('.streambetter.homes')) &&
      (['/filme/', '/serie/', '/canal/', '/jogo/', '/evento/'].any((prefix) => uri?.path.startsWith(prefix) == true));
}

String _streamBetterEmbedDocument(String url) {
  final safeUrl = jsonEncode(url).replaceAll('<', r'\u003C');
  return '''
<!doctype html><html lang="pt-BR"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
<style>html,body,iframe{margin:0;width:100%;height:100%;border:0;background:#000;overflow:hidden}</style>
</head><body><iframe id="provider" allow="autoplay; encrypted-media; picture-in-picture; fullscreen" allowfullscreen referrerpolicy="strict-origin-when-cross-origin"></iframe>
<script>
(function(){
 const frame=document.getElementById('provider');
 const original=new URL(${safeUrl});
 const candidates=[original.href];
 const trailing=new URL(original.href);
 if(!trailing.pathname.endsWith('/'))trailing.pathname+='/';
 if(trailing.href!==original.href)candidates.push(trailing.href);
 const parts=original.pathname.split('/').filter(Boolean);
 if(parts.length===2&&parts[0]==='filme'&&Number.isInteger(Number(parts[1]))){
   const mirror=new URL(original.href);mirror.pathname='/v/'+parts[1];candidates.push(mirror.href);
   mirror.pathname+='/';candidates.push(mirror.href);
 }
 if(parts.length===4&&parts[0]==='serie'&&parts.slice(1).every(x=>Number.isInteger(Number(x)))){
   const mirror=new URL(original.href);mirror.pathname='/s/'+parts.slice(1).join('/');candidates.push(mirror.href);
   mirror.pathname+='/';candidates.push(mirror.href);
 }
 (async()=>{
   const controller=new AbortController();const deadline=setTimeout(()=>controller.abort(),1800);
   for(const candidate of [...new Set(candidates)]){
     try{const response=await fetch(candidate,{method:'HEAD',mode:'cors',cache:'no-store',signal:controller.signal});if(response.ok){frame.src=candidate;clearTimeout(deadline);return;}}
     catch(_){break;}
   }
   clearTimeout(deadline);frame.src=original.href;
 })();
})();
</script></body></html>''';
}
