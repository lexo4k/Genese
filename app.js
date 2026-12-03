"use strict";
const catalog=[
{id:"bigbuck",title:"Big Buck Bunny",type:"filmes",label:"Curta-metragem",year:"2008",duration:"9min 56s",description:"Animação de comédia da Blender Foundation, liberada sob licença Creative Commons Attribution 3.0.",videoId:"YE7VzlLtp-4",provider:"Blender Foundation",license:"CC BY 3.0",credit:"© 2008 Blender Foundation / www.bigbuckbunny.org",source:"https://www.youtube.com/watch?v=YE7VzlLtp-4",colors:["#285c48","#9dbb72"],keywords:"animação comédia coelho gratuito livre"},
{id:"sintel",title:"Sintel",type:"filmes",label:"Curta-metragem",year:"2010",duration:"14min 48s",description:"Uma aventura de fantasia produzida pela Blender Foundation e publicada como filme aberto. Reprodução pelo canal oficial Blender.",videoId:"eRsGyueVLvQ",provider:"Blender Foundation",license:"Creative Commons Attribution",credit:"© Blender Foundation / Sintel",source:"https://www.youtube.com/watch?v=eRsGyueVLvQ",colors:["#40365f","#9a8cbf"],keywords:"fantasia aventura animação dragão"},
{id:"tears",title:"Tears of Steel",type:"filmes",label:"Curta-metragem",year:"2012",duration:"12min 14s",description:"Ficção científica com atores e efeitos visuais, produzida pela Blender Foundation e publicada sob licença Creative Commons.",videoId:"R6MlUcmOul8",provider:"Blender Foundation",license:"CC BY 3.0",credit:"© Blender Foundation / mango.blender.org",source:"https://www.youtube.com/watch?v=R6MlUcmOul8",colors:["#243b55","#b66c50"],keywords:"ficção científica robôs efeitos visuais"},
{id:"caminandes2",title:"Caminandes 2: Gran Dillama",type:"series",label:"Caminandes · Episódio 2",year:"2013",duration:"2min 26s",description:"Segundo episódio da série de curtas Caminandes, com Koro em mais uma aventura. Filme aberto da Blender Foundation.",videoId:"Z4C82eyhwgU",provider:"Blender Foundation",license:"CC BY-SA 3.0",credit:"© Blender Foundation / Caminandes",source:"https://www.youtube.com/watch?v=Z4C82eyhwgU",colors:["#6d4a2f","#d6a45c"],keywords:"caminandes série animação família lhama episódio 2"},
{id:"caminandes3",title:"Caminandes 3: Llamigos",type:"series",label:"Caminandes · Episódio 3",year:"2016",duration:"2min 30s",description:"Terceiro episódio da série de animação Caminandes, com Koro e um novo companheiro. Filme aberto da Blender Foundation.",videoId:"SkVqJ1SGeL0",provider:"Blender Foundation",license:"CC BY 3.0",credit:"© Blender Foundation / Caminandes",source:"https://www.youtube.com/watch?v=SkVqJ1SGeL0",colors:["#28534d","#93b7a1"],keywords:"caminandes série animação família lhama pinguim episódio 3"}
];
const providerCatalog=[
{id:"cazetv",title:"CazéTV",type:"esportes",label:"Esportes · canal oficial",year:"Brasil",duration:"Canal oficial",description:"Acesse os vídeos e as transmissões publicadas pelo canal oficial. A disponibilidade de cada evento depende da programação e dos direitos de transmissão.",source:"https://www.youtube.com/@CazeTV",externalOnly:true,provider:"CazéTV",colors:["#552d37","#b66c50"],keywords:"esporte futebol transmissões oficiais"},
{id:"fifaplus",title:"FIFA+",type:"esportes",label:"Futebol · plataforma oficial",year:"Global",duration:"Catálogo variável",description:"Plataforma oficial da FIFA com partidas, reprises e documentários conforme a disponibilidade regional.",source:"https://www.plus.fifa.com/",externalOnly:true,provider:"FIFA",colors:["#183d57","#3984a5"],keywords:"futebol partidas documentários"},
{id:"pluto-live",title:"Pluto TV",type:"ao-vivo",label:"Canais ao vivo",year:"Brasil",duration:"Gratuito",description:"Abra a programação oficial de canais ao vivo e conteúdos sob demanda da Pluto TV no Brasil.",source:"https://pluto.tv/br",externalOnly:true,provider:"Pluto TV",colors:["#273c70","#6d74bd"],keywords:"canais ao vivo filmes séries gratuito"},
{id:"plex-live",title:"Plex Live TV",type:"ao-vivo",label:"TV ao vivo",year:"Global",duration:"Catálogo variável",description:"Acesse a área oficial de televisão ao vivo do Plex. A disponibilidade dos canais varia por país.",source:"https://watch.plex.tv/live-tv",externalOnly:true,provider:"Plex",colors:["#3b3157","#a28cbd"],keywords:"canais televisão ao vivo"},
{id:"youtube-live",title:"YouTube ao vivo",type:"ao-vivo",label:"Transmissões oficiais",year:"Global",duration:"Programação variável",description:"Encontre transmissões ao vivo publicadas por canais oficiais. O TelaViva não retransmite nem hospeda esses sinais.",source:"https://www.youtube.com/live",externalOnly:true,provider:"YouTube",colors:["#5c2525","#b64e4e"],keywords:"transmissão ao vivo canais oficiais"}
];
const labels={inicio:"Explore o TelaViva",filmes:"Filmes",series:"Séries",esportes:"Esportes","ao-vivo":"Ao vivo",favoritos:"Minha lista",disponiveis:"Disponíveis para assistir"};
const $=s=>document.querySelector(s), read=(k,d)=>{try{return JSON.parse(localStorage.getItem(k))??d}catch{return d}},save=(k,v)=>{try{localStorage.setItem(k,JSON.stringify(v))}catch{}};
const profiles=read("tv-profiles",["Principal"]),activeProfile=read("tv-active-profile","Principal");const state={view:"inicio",query:"",selected:null,remoteItems:[],discoverItems:[],favorites:new Set(read("tv-favorites:"+activeProfile,read("tv-favorites",[]))),channels:read("tv-live-channels",[]),vodItems:read("tv-vod-items",[]),localVideos:[],progress:read("tv-progress:"+activeProfile,read("tv-progress",{})),profiles,profile:activeProfile};let toastTimer;
function notify(s){const t=$("#toast");t.textContent=s;t.classList.add("show");clearTimeout(toastTimer);toastTimer=setTimeout(()=>t.classList.remove("show"),2200)}
function findItem(id){return catalog.find(x=>x.id===id)||state.vodItems.find(x=>x.id===id)||state.localVideos.find(x=>x.id===id)||state.channels.find(x=>x.id===id)||state.discoverItems.find(x=>x.id===id)||state.remoteItems.find(x=>x.id===id)||providerCatalog.find(x=>x.id===id)}
function hasPlayback(x){return !!(x&&(x.videoId||x.peertubeUuid||x.localMediaId||x.hlsUrl||x.mediaUrl))}
const OPEN_INSTANCE="https://video.blender.org";
const OPEN_LICENCES="1,2,3,7,8";
let searchTimer=0,searchRequest=0;
function mapOpenVideo(v){
 const licenceId=Number(v.licence?.id);
 if(![1,2,3,7,8].includes(licenceId)||v.isLive||v.nsfw)return null;
 const short=v.shortUUID||v.uuid;
 const thumb=v.thumbnailPath?(v.thumbnailPath.startsWith("http")?v.thumbnailPath:OPEN_INSTANCE+v.thumbnailPath):"";
 const mins=Math.floor((v.duration||0)/60),secs=String((v.duration||0)%60).padStart(2,"0");
 const licence=v.licence?.label||"Licença livre declarada pelo publicador";
 return {id:"pt-"+v.uuid,title:v.name||"Vídeo sem título",type:"filmes",label:"Filme aberto · "+(v.category?.label||"Vídeo"),year:v.publishedAt?new Date(v.publishedAt).getFullYear():"",duration:mins?mins+"min "+secs+"s":"Duração variável",description:(v.description||v.truncatedDescription||"Conteúdo publicado na instância oficial PeerTube da Blender Foundation.").replace(/<[^>]*>/g," ").slice(0,420),peertubeUuid:v.uuid,source:OPEN_INSTANCE+"/videos/watch/"+short,thumbnailUrl:thumb,provider:"Blender Foundation PeerTube",license:licence,credit:"Licença informada pelo publicador: "+licence,colors:["#263b50","#657d91"],keywords:[v.name,v.description,v.category?.label].filter(Boolean).join(" ").toLowerCase()};
}
async function loadOpenCatalog(query=""){
 const request=++searchRequest;
 const params=new URLSearchParams({count:"30",nsfw:"false",nsfwFlagsExcluded:"3",licenceOneOf:OPEN_LICENCES});
 const endpoint=query?"/api/v1/search/videos":"/api/v1/videos";
 if(query)params.set("search",query);else params.set("sort","-trending");
 try{
  const response=await fetch(OPEN_INSTANCE+endpoint+"?"+params.toString(),{headers:{Accept:"application/json"}});
  if(!response.ok)throw new Error("Catálogo indisponível");
  const payload=await response.json();
  if(request!==searchRequest)return;
  const videos=(payload.data||[]).map(mapOpenVideo).filter(Boolean);
  const byId=new Map([...state.discoverItems,...state.remoteItems].map(x=>[x.id,x]));
  videos.forEach(x=>byId.set(x.id,x));
  state.remoteItems=[...byId.values()];
  if(!query)state.discoverItems=videos;
  render();
  $("#search-status").textContent=query?"Busca em fontes abertas autorizadas: "+videos.length+" resultado(s).":"Catálogo aberto atualizado: "+videos.length+" títulos encontrados.";
 }catch(error){
  if(request!==searchRequest)return;
  $("#search-status").textContent=query?"Busca online indisponível agora. Os títulos já carregados continuam pesquisáveis.":"Não foi possível atualizar o catálogo online. Tente novamente mais tarde.";
 }
}
function filtered(){let list=[...catalog,...state.vodItems,...state.localVideos,...state.channels,...state.discoverItems,...state.remoteItems,...(state.view==="esportes"||state.view==="ao-vivo"?providerCatalog.filter(x=>x.type===state.view):[])].filter(x=>(state.view==="inicio"||state.view==="favoritos"||state.view==="disponiveis"||x.type===state.view)&&(state.view!=="favoritos"||state.favorites.has(x.id))&&(state.view!=="disponiveis"||!!(x.videoId||x.peertubeUuid||x.localMediaId||x.hlsUrl||x.mediaUrl))&&(!state.query||[x.title,x.description,x.keywords,x.provider||""].join(" ").toLowerCase().includes(state.query)));const order=$("#sort-order")?.value||"recommended";if(order==="az")list.sort((a,b)=>a.title.localeCompare(b.title,"pt-BR"));if(order==="za")list.sort((a,b)=>b.title.localeCompare(a.title,"pt-BR"));return list}
function makeCard(x){const el=document.createElement("article");el.className="content-card";const poster=document.createElement("button");poster.className="poster";poster.style.setProperty("--c1",x.colors[0]);poster.style.setProperty("--c2",x.colors[1]);if(x.thumbnailUrl)poster.style.backgroundImage="linear-gradient(0deg,#080a10e8,transparent 72%),url("+x.thumbnailUrl+")";else if(x.videoId)poster.style.backgroundImage="linear-gradient(0deg,#080a10e8,transparent 72%),url(https://img.youtube.com/vi/"+encodeURIComponent(x.videoId)+"/hqdefault.jpg)";const title=document.createElement("strong");title.textContent=x.title;const meta=document.createElement("span");meta.textContent=(hasPlayback(x)?"● DISPONÍVEL":x.externalOnly?"↗ SERVIÇO OFICIAL":"PRÉVIA · "+x.label.toUpperCase())+" · "+x.year;poster.append(title,meta);poster.addEventListener("click",()=>details(x.id));const body=document.createElement("div");body.className="card-body";const row=document.createElement("div");row.className="card-top";const tag=document.createElement("span");tag.className="tag";tag.textContent=x.label+" · "+x.duration;const fav=document.createElement("button");fav.className="save";fav.textContent=state.favorites.has(x.id)?"♥":"＋";fav.setAttribute("aria-label","Alternar "+x.title+" na lista");fav.addEventListener("click",()=>toggle(x.id));row.append(tag,fav);const desc=document.createElement("p");desc.textContent=x.description;const more=document.createElement("button");more.className="text-action";more.textContent="Ver detalhes →";more.addEventListener("click",()=>details(x.id));body.append(row,desc,more);if(x.vodItem){const remove=document.createElement("button");remove.className="text-action";remove.textContent="Remover da biblioteca";remove.addEventListener("click",()=>{state.vodItems=state.vodItems.filter(v=>v.id!==x.id);save("tv-vod-items",state.vodItems);state.favorites.delete(x.id);delete state.progress[x.id];save("tv-favorites:"+state.profile,[...state.favorites]);save("tv-progress:"+state.profile,state.progress);render();notify("Título removido da biblioteca")});body.append(remove)}if(x.localMediaId){const remove=document.createElement("button");remove.className="text-action";remove.textContent="Excluir vídeo deste aparelho";remove.addEventListener("click",async()=>{try{await deleteLocalVideo(x.localMediaId);state.localVideos=state.localVideos.filter(v=>v.id!==x.id);state.favorites.delete(x.id);delete state.progress[x.id];save("tv-favorites:"+state.profile,[...state.favorites]);save("tv-progress:"+state.profile,state.progress);render();notify("Vídeo removido da biblioteca")}catch(error){notify("Não foi possível excluir o arquivo local")}});body.append(remove)}if(x.id.startsWith("live-")){const remove=document.createElement("button");remove.className="text-action";remove.textContent="Remover canal";remove.addEventListener("click",()=>{state.channels=state.channels.filter(ch=>ch.id!==x.id);save("tv-live-channels",state.channels);render();notify("Canal removido")});body.append(remove)}el.append(poster,body);const p=state.progress[x.id];if(p?.duration){const bar=document.createElement("div");bar.className="progress-track";const fill=document.createElement("span");fill.style.width=Math.min(100,p.current/p.duration*100)+"%";bar.append(fill);el.append(bar)}return el}
function render(){const list=filtered();$("#live-tools").hidden=state.view!=="ao-vivo";$("#section-title").textContent=labels[state.view];$("#result-count").textContent=list.length+" títulos";$("#cards").replaceChildren();if(list.length)list.forEach(x=>$("#cards").append(makeCard(x)));else{const e=document.createElement("p");e.className="empty";e.textContent=state.view==="favoritos"?"Sua lista está vazia. Adicione títulos pelo botão +.":"Nenhum título encontrado.";$("#cards").append(e)}document.querySelectorAll("[data-view]").forEach(b=>b.classList.toggle("active",b.dataset.view===state.view));document.querySelectorAll("[data-filter]").forEach(b=>b.classList.toggle("active",b.dataset.filter===(state.view==="inicio"?"todos":state.view)));renderContinue()}
function renderDiscover(){const root=$("#discover-rail");if(!root)return;root.replaceChildren();state.discoverItems.forEach(x=>root.append(makeCard(x)));$("#discover-section").hidden=!state.discoverItems.length}
function renderContinue(){const list=[...catalog,...state.vodItems,...state.localVideos,...state.channels,...state.discoverItems,...state.remoteItems].filter(x=>state.progress[x.id]?.current>0&&state.progress[x.id].current<state.progress[x.id].duration);$("#continue-section").hidden=!list.length;$("#continue-rail").replaceChildren();list.forEach(x=>$("#continue-rail").append(makeCard(x)))}
function setView(v){state.view=labels[v]?v:"inicio";render();$("#catalogo").scrollIntoView({behavior:"smooth"})}
function toggle(id){state.favorites.has(id)?state.favorites.delete(id):state.favorites.add(id);save("tv-favorites:"+state.profile,[...state.favorites]);render();if(state.selected===id)$("#modal-favorite").textContent=state.favorites.has(id)?"♥ Na minha lista":"＋ Minha lista";notify(state.favorites.has(id)?"Adicionado à Minha lista":"Removido da Minha lista")}
function details(id){const x=findItem(id);if(!x)return;state.selected=id;$("#modal-availability").hidden=true;$("#modal-availability").removeAttribute("href");$("#modal-play").disabled=false;$("#modal-title").textContent=x.title;$("#modal-description").textContent=x.description;$("#modal-type").textContent=x.label+" · "+x.year+" · "+x.duration;$("#modal-art").style.background=x.thumbnailUrl?"linear-gradient(0deg,#080a1070,#080a1070),url("+x.thumbnailUrl+") center/cover":x.videoId?"linear-gradient(0deg,#080a1070,#080a1070),url(https://img.youtube.com/vi/"+encodeURIComponent(x.videoId)+"/hqdefault.jpg) center/cover":"linear-gradient(135deg,"+x.colors.join(",")+")";if(x.localMediaId){$("#modal-note").textContent="Arquivo pessoal armazenado somente neste aparelho. A reprodução é local e não exige conexão com serviço externo."}else $("#modal-note").textContent=hasPlayback(x)?"Disponível no player oficial. "+(x.license?"Licença declarada: "+x.license+". ":"")+(x.credit||"Fonte: Blender Video")+" Confirme os termos e créditos na página original.":x.externalOnly?"Serviço externo oficial. A disponibilidade e a reprodução são controladas pelo próprio provedor.":x.metadataOnly?"Informações e imagens do catálogo. Este título ainda não tem reprodução conectada no TelaViva.":"Prévia demonstrativa. Abra a fonte oficial para verificar a programação e a disponibilidade.";const sourceLink=$("#modal-source");if(sourceLink){sourceLink.href=x.source||"https://video.blender.org";sourceLink.hidden=!!x.localMediaId||!(x.source);sourceLink.textContent="Ver página original e licença ↗";}$("#modal-play").textContent=hasPlayback(x)?"▶ Reproduzir":x.externalOnly?"↗ Abrir serviço oficial":x.metadataOnly?"Reprodução não conectada":"↗ Abrir fonte oficial";$("#modal-play").disabled=!!x.metadataOnly||!!x.externalOnly;$("#modal-favorite").textContent=state.favorites.has(id)?"♥ Na minha lista":"＋ Minha lista";$("#details-modal").hidden=false;if(x.metadataOnly&&x.tmdbId){$("#modal-note").textContent+=" Consultando disponibilidade legal…";fetch("/api/availability?id="+encodeURIComponent(x.tmdbId)+"&type="+encodeURIComponent(x.mediaType)).then(r=>r.json()).then(data=>{if(state.selected!==id)return;if(!data.configured){$("#modal-note").textContent="Metadados fornecidos pelo TMDB. Para verificar onde assistir, o TelaViva precisa do token de parceiro JustWatch.";return}const path=data.fullPath||(data.offers||[]).find(o=>o.full_path)?.full_path;if(path&&path.startsWith("/")){const link=$("#modal-availability");link.href="https://www.justwatch.com"+path;link.hidden=false;$("#modal-note").textContent="Disponibilidade consultada no JustWatch. A reprodução acontece no serviço indicado."}else $("#modal-note").textContent="JustWatch consultado. Nenhuma oferta válida foi retornada para este título no Brasil."}).catch(()=>{$("#modal-note").textContent="Não foi possível consultar a disponibilidade agora."})}}
function closeDetails(){$("#details-modal").hidden=true}
let lastProgressWrite=0;
function savePlaybackProgress(force=true){const video=$("#video-player");if(!video||!state.selected||!Number.isFinite(video.duration)||!video.duration)return;state.progress[state.selected]={current:video.currentTime,duration:video.duration};const now=Date.now();if(force||now-lastProgressWrite>=5000){save("tv-progress:"+state.profile,state.progress);lastProgressWrite=now;renderContinue()}}
let activeHls=null,activeObjectUrl=null,subtitleObjectUrl=null,playbackSession=0;
function clearPlayer(){
 playbackSession++;
 if(activeObjectUrl){URL.revokeObjectURL(activeObjectUrl);activeObjectUrl=null}
 if(subtitleObjectUrl){URL.revokeObjectURL(subtitleObjectUrl);subtitleObjectUrl=null}
 const videoTrack=$("#video-player");videoTrack.querySelectorAll("track").forEach(track=>track.remove());
 if(activeHls){activeHls.destroy();activeHls=null}
 const video=$("#video-player");video.pause();video.removeAttribute("src");video.load();video.hidden=false;$("#player-media").replaceChildren(video);
}
function attachDirectMedia(url,type){
 const video=$("#video-player");video.hidden=false;
 if(type==="hls" && !video.canPlayType("application/vnd.apple.mpegurl")){
  const loadHls=()=>{if(!window.Hls){$("#player-message").textContent="O mecanismo HLS não carregou. Verifique a conexão e tente novamente.";return}
   if(!window.Hls.isSupported()){$("#player-message").textContent="Este navegador não oferece suporte a HLS.";return}
   activeHls=new window.Hls({enableWorker:true,lowLatencyMode:true});activeHls.loadSource(url);activeHls.attachMedia(video);
   activeHls.on(window.Hls.Events.ERROR,(_,data)=>{if(data.fatal){$("#player-message").textContent="Falha na transmissão HLS: "+data.type;activeHls.destroy();activeHls=null}});
  };
  if(window.Hls)loadHls();else{const script=document.createElement("script");script.src="https://cdn.jsdelivr.net/npm/hls.js@1.5.20/dist/hls.min.js";script.onload=loadHls;script.onerror=()=>{$("#player-message").textContent="Não foi possível carregar o suporte HLS."};document.head.append(script)}
 }else{video.src=url}
 video.addEventListener("loadedmetadata",()=>{const saved=state.progress[state.selected];if(saved?.current>0&&saved.current<video.duration)video.currentTime=saved.current;video.play().catch(()=>{$("#player-message").textContent="Toque em reproduzir para iniciar o vídeo."})},{once:true});
 video.addEventListener("error",()=>{$("#player-message").textContent="A fonte de vídeo não respondeu ou não é compatível."},{once:true});
}
async function play(){
 const x=findItem(state.selected);if(!x)return;
 if(x.metadataOnly){notify("Este título não tem reprodução conectada.");return}
 $("#player-title").textContent=x.title;clearPlayer();const session=playbackSession;const media=$("#player-media");
 $("#player-message").textContent="Abrindo reprodução…";$("#player-fallback").hidden=true;$("#player-fallback").removeAttribute("href");
 $("#details-modal").hidden=true;$("#player-modal").hidden=false;
 if(x.localMediaId){try{const record=await getLocalVideo(x.localMediaId);if(session!==playbackSession)return;if(!record?.file)throw new Error("Arquivo ausente");activeObjectUrl=URL.createObjectURL(record.file);$("#player-message").textContent="Vídeo local · armazenado neste aparelho.";attachDirectMedia(activeObjectUrl,"file");return}catch(error){$("#player-message").textContent="Não foi possível abrir este arquivo. Ele pode ter sido removido ou o armazenamento pode estar indisponível.";return}}
 if(x.hlsUrl||x.mediaUrl){
  const url=x.hlsUrl||x.mediaUrl;const type=x.hlsUrl?"hls":"file";
  $("#player-message").textContent=type==="hls"?"Transmissão HLS autorizada.":"Reprodução direta autorizada.";
  attachDirectMedia(url,type);$("#player-fallback").href=url;$("#player-fallback").textContent="Abrir fonte de vídeo ↗";$("#player-fallback").hidden=false;return;
 }
 const frame=document.createElement("iframe");frame.title="Player oficial: "+x.title;
 if(x.peertubeUuid){frame.src="https://video.blender.org/videos/embed/"+encodeURIComponent(x.peertubeUuid)+"?autoplay=1&warningTitle=0";$("#player-message").textContent="Player oficial Blender Video. "+(x.license||"");$("#player-fallback").href=x.source||"https://video.blender.org"}
 else if(x.videoId){frame.src="https://www.youtube-nocookie.com/embed/"+encodeURIComponent(x.videoId)+"?autoplay=1&rel=0&playsinline=1";$("#player-message").textContent="Player oficial do YouTube. "+(x.credit||"");$("#player-fallback").href="https://www.youtube.com/watch?v="+encodeURIComponent(x.videoId)}
 else{if(x.source)window.open(x.source,"_blank","noopener,noreferrer");else notify("Fonte oficial não configurada.");$("#player-modal").hidden=true;return}
 frame.allow="autoplay; encrypted-media; picture-in-picture; fullscreen";frame.allowFullscreen=true;frame.referrerPolicy="strict-origin-when-cross-origin";frame.style.cssText="width:100%;aspect-ratio:16/9;min-height:220px;border:0;background:#000";media.append(frame);
 $("#player-fallback").textContent="Abrir fonte oficial ↗";$("#player-fallback").hidden=false;
}
function closePlayer(){savePlaybackProgress();clearPlayer();$("#player-modal").hidden=true}
document.addEventListener("click",e=>{const n=e.target.closest("[data-view]");if(n)setView(n.dataset.view);const f=e.target.closest("[data-filter]");if(f)setView(f.dataset.filter==="todos"?"inicio":f.dataset.filter);if(e.target.closest("[data-close]"))closeDetails();if(e.target.closest("[data-player-close]"))closePlayer();if(e.target.closest("[data-profile-close]"))$("#profile-modal").hidden=true});
$("#search").addEventListener("input",e=>{state.query=e.target.value.trim().toLowerCase();render();$("#search-status").textContent="Pesquisando catálogo local e fontes abertas…";clearTimeout(searchTimer);if(state.query.length>=2)searchTimer=setTimeout(()=>loadOpenCatalog(state.query),350);else{searchRequest++;$("#search-status").textContent="Busca local: "+filtered().length+" resultado(s).";}});


const MEDIA_DB="telaviva-media-v1";
let mediaDbPromise;
function openMediaDb(){
 if(!("indexedDB" in window))return Promise.reject(new Error("Armazenamento local não suportado"));
 if(!mediaDbPromise)mediaDbPromise=new Promise((resolve,reject)=>{const req=indexedDB.open(MEDIA_DB,1);req.onupgradeneeded=()=>{if(!req.result.objectStoreNames.contains("videos"))req.result.createObjectStore("videos",{keyPath:"id"})};req.onsuccess=()=>resolve(req.result);req.onerror=()=>reject(req.error)});
 return mediaDbPromise;
}
async function storeLocalVideo(file){
 const db=await openMediaDb(),id="local-"+Date.now().toString(36)+"-"+Math.random().toString(36).slice(2,8);
 await new Promise((resolve,reject)=>{const tx=db.transaction("videos","readwrite");tx.objectStore("videos").put({id,file,title:file.name.replace(/\.[^.]+$/,""),name:file.name,size:file.size,type:file.type,addedAt:Date.now()});tx.oncomplete=resolve;tx.onerror=()=>reject(tx.error);tx.onabort=()=>reject(tx.error)});
 return {id,title:file.name.replace(/\.[^.]+$/,""),type:"filmes",label:"Vídeo pessoal",year:new Date().getFullYear(),duration:"Arquivo local",description:"Arquivo de vídeo guardado neste aparelho. Não foi enviado para nenhum servidor.",localMediaId:id,provider:"Biblioteca pessoal",colors:["#253d55","#5d7894"],keywords:"vídeo pessoal arquivo local"};
}
async function getLocalVideo(id){
 const db=await openMediaDb();
 return new Promise((resolve,reject)=>{const req=db.transaction("videos","readonly").objectStore("videos").get(id);req.onsuccess=()=>resolve(req.result);req.onerror=()=>reject(req.error)});
}
async function deleteLocalVideo(id){
 const db=await openMediaDb();
 return new Promise((resolve,reject)=>{const tx=db.transaction("videos","readwrite");tx.objectStore("videos").delete(id);tx.oncomplete=resolve;tx.onerror=()=>reject(tx.error)});
}
async function loadLocalVideos(){
 try{const db=await openMediaDb();if(navigator.storage?.persist)await navigator.storage.persist();const rows=await new Promise((resolve,reject)=>{const req=db.transaction("videos","readonly").objectStore("videos").getAll();req.onsuccess=()=>resolve(req.result||[]);req.onerror=()=>reject(req.error)});state.localVideos=rows.map(r=>({id:r.id,title:r.title||r.name,type:"filmes",label:"Vídeo pessoal",year:new Date(r.addedAt).getFullYear(),duration:"Arquivo local",description:"Arquivo de vídeo guardado neste aparelho. Não foi enviado para nenhum servidor.",localMediaId:r.id,provider:"Biblioteca pessoal",colors:["#253d55","#5d7894"],keywords:"vídeo pessoal arquivo local"}));render()}catch(error){$("#local-video-status").textContent="O armazenamento local não está disponível neste navegador."}
}
$("#local-video-files").addEventListener("change",async e=>{
 const files=[...(e.target.files||[])];if(!files.length)return;
 const status=$("#local-video-status");let added=0,failed=0;status.textContent="Verificando espaço e salvando "+files.length+" arquivo(s)…";
 let available=Infinity;try{const estimate=await navigator.storage?.estimate?.();if(estimate?.quota&&Number.isFinite(estimate.usage))available=Math.max(0,estimate.quota-estimate.usage)}catch{}
 for(const file of files){if(!file.type.startsWith("video/")&&!/\.(mkv|mp4|webm|mov|m4v)$/i.test(file.name)){failed++;continue}if(file.size>available){failed++;continue}try{state.localVideos.push(await storeLocalVideo(file));added++;available-=file.size}catch(error){failed++}}
 status.textContent=added+" vídeo(s) adicionado(s); "+failed+" não puderam ser salvos. Verifique espaço e formato dos arquivos.";render();e.target.value="";
});


function addVodItem(title,url,kind,format,cover){
 const cleanTitle=title.trim(),cleanUrl=url.trim(),cleanCover=cover.trim();
 if(!cleanTitle||!validStreamUrl(cleanUrl))return false;
 if(cleanCover&&!validStreamUrl(cleanCover))return false;
 const id="vod-"+Date.now().toString(36)+"-"+Math.random().toString(36).slice(2,7);
 const item={id,title:cleanTitle,type:kind,label:kind==="series"?"Série adicionada":"Filme adicionado",year:"Biblioteca",duration:format==="hls"?"Vídeo HLS":"Vídeo sob demanda",description:"Título adicionado à biblioteca pessoal do TelaViva. A reprodução usa a fonte HTTPS informada por você.",...(format==="hls"?{hlsUrl:cleanUrl}:{mediaUrl:cleanUrl}),...(cleanCover?{thumbnailUrl:cleanCover}:{}),provider:"Biblioteca TelaViva",colors:["#243b55","#6a8299"],keywords:"biblioteca pessoal vídeo",vodItem:true};
 state.vodItems.push(item);save("tv-vod-items",state.vodItems);return true;
}
$("#vod-form").addEventListener("submit",e=>{
 e.preventDefault();
 const title=$("#vod-title").value,url=$("#vod-url").value,kind=$("#vod-kind").value,format=$("#vod-format").value,cover=$("#vod-cover").value;
 if(!validStreamUrl(url)){ $("#vod-status").textContent="Informe uma URL HTTPS válida para o vídeo.";return}
 if(cover&&!validStreamUrl(cover)){ $("#vod-status").textContent="A imagem de capa precisa usar HTTPS.";return}
 if(!addVodItem(title,url,kind,format,cover)){ $("#vod-status").textContent="Não foi possível adicionar este título.";return}
 $("#vod-form").reset();$("#vod-status").textContent="Título adicionado. Ele já aparece na biblioteca e pode ser reproduzido no TelaViva.";render();
});

function validStreamUrl(value){
 try{const u=new URL(value);return u.protocol==="https:" && !u.username && !u.password}catch{return false}
}
function addLiveChannel(name,url){
 const cleanName=name.trim(),cleanUrl=url.trim();
 if(!cleanName||!validStreamUrl(cleanUrl))return false;
 const id="live-"+Date.now().toString(36)+"-"+Math.random().toString(36).slice(2,7);
 state.channels.push({id,title:cleanName,type:"ao-vivo",label:"Canal ao vivo",year:"Ao vivo",duration:"Transmissão HLS",description:"Canal adicionado à biblioteca do TelaViva.",hlsUrl:cleanUrl,provider:"Biblioteca TelaViva",colors:["#173d50","#287e83"],keywords:"ao vivo transmissão"});
 save("tv-live-channels",state.channels);return true;
}
$("#channel-form").addEventListener("submit",e=>{
 e.preventDefault();const name=$("#channel-name").value,url=$("#channel-url").value;
 if(!validStreamUrl(url)){ $("#channel-status").textContent="Informe uma URL HTTPS válida da transmissão.";return}
 if(!addLiveChannel(name,url)){ $("#channel-status").textContent="Não foi possível cadastrar o canal.";return}
 $("#channel-form").reset();$("#channel-status").textContent="Canal adicionado à biblioteca do TelaViva.";render();
});
$("#playlist-file").addEventListener("change",async e=>{
 const file=e.target.files?.[0];if(!file)return;
 try{
  const content=await file.text();const lines=content.split(/\r?\n/);let pending="";
  let added=0,skipped=0;
  for(const raw of lines){const line=raw.trim();if(!line)continue;
   if(line.startsWith("#EXTINF:")){pending=(line.split(",").slice(1).join(",").trim()||"Canal sem nome");continue}
   if(line.startsWith("#"))continue;
   if(validStreamUrl(line)){if(addLiveChannel(pending||"Canal ao vivo",line))added++;else skipped++}else skipped++;
   pending="";
  }
  $("#channel-status").textContent=added+" canal(is) importado(s); "+skipped+" linha(s) ignorada(s).";
  render();
 }catch(error){$("#channel-status").textContent="Não foi possível ler a playlist M3U."}
 e.target.value="";
});

$("#subtitle-file").addEventListener("change",async e=>{
 const file=e.target.files?.[0];if(!file)return;
 const video=$("#video-player"),status=$("#player-message");
 if($("#player-modal").hidden||video.hidden){status.textContent="Abra um vídeo no player antes de carregar legendas.";e.target.value="";return}
 try{
  if(file.size>2*1024*1024)throw new Error("A legenda ultrapassa o limite de 2 MB.");
  let content=(await file.text()).replace(/^\uFEFF/,"");
  if(/\.srt$/i.test(file.name)){content=content.replace(/(\d{2}:\d{2}:\d{2}),(\d{3})/g,"$1.$2");content="WEBVTT\n\n"+content}
  else if(!content.trimStart().startsWith("WEBVTT"))content="WEBVTT\n\n"+content;
  if(subtitleObjectUrl)URL.revokeObjectURL(subtitleObjectUrl);
  subtitleObjectUrl=URL.createObjectURL(new Blob([content],{type:"text/vtt"}));
  video.querySelectorAll("track").forEach(track=>track.remove());
  const track=document.createElement("track");track.kind="subtitles";track.label="Legendas";track.srclang="pt";track.src=subtitleObjectUrl;track.default=true;video.append(track);
  track.addEventListener("load",()=>{track.track.mode="showing"},{once:true});
  status.textContent="Legenda carregada: "+file.name;
 }catch(error){status.textContent=error.message||"Não foi possível carregar a legenda."}
 e.target.value="";
});

$("#sort-order").addEventListener("change",render);$("#hero-details").addEventListener("click",()=>details("bigbuck"));$("#hero-list").addEventListener("click",()=>toggle("bigbuck"));$("#modal-play").addEventListener("click",play);$("#modal-favorite").addEventListener("click",()=>toggle(state.selected));$("#player-fullscreen").addEventListener("click",()=>{const target=$("#player-media");if(target.requestFullscreen)target.requestFullscreen().catch(()=>notify("Tela cheia não disponível neste navegador."));else notify("Tela cheia não disponível neste navegador.")});
function renderProfiles(){$("#profiles").replaceChildren();state.profiles.forEach(name=>{const b=document.createElement("button");b.className="profile-choice";if(name===state.profile)b.setAttribute("aria-current","true");const avatar=document.createElement("span");avatar.textContent=name[0].toUpperCase();const label=document.createElement("strong");label.textContent=name;b.append(avatar,label);b.addEventListener("click",()=>{state.profile=name;save("tv-active-profile",name);state.favorites=new Set(read("tv-favorites:"+name,[]));state.progress=read("tv-progress:"+name,{});$("#profile-name").textContent=name;$("#profile-avatar").textContent=name[0].toUpperCase();$("#profile-modal").hidden=true;render();notify("Perfil "+name+" selecionado neste dispositivo")});$("#profiles").append(b)})}
$("#profile-button").addEventListener("click",()=>{renderProfiles();$("#profile-modal").hidden=false});$("#new-profile").addEventListener("submit",e=>{e.preventDefault();const name=$("#new-profile-name").value.trim();if(!name||state.profiles.some(x=>x.toLowerCase()===name.toLowerCase()))return notify("Escolha um nome diferente.");state.profiles.push(name);save("tv-profiles",state.profiles);$("#new-profile-name").value="";renderProfiles();notify("Perfil criado neste dispositivo")});
document.addEventListener("keydown",e=>{if(e.key==="Escape"){closeDetails();closePlayer();$("#profile-modal").hidden=true}});
loadLocalVideos();$("#profile-name").textContent=state.profile;$("#profile-avatar").textContent=state.profile[0].toUpperCase();loadOpenCatalog();const video=$("#video-player");video.addEventListener("timeupdate",()=>savePlaybackProgress(false));
if("serviceWorker"in navigator&&location.protocol==="https:")addEventListener("load",()=>navigator.serviceWorker.register("./service-worker.js").catch(()=>{}));render();
