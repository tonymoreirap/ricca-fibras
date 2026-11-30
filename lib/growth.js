import { rpc } from './supabase';
const sources=['instagram','facebook','whatsapp','google','tiktok','busca','direto','outros'];
const paths=['/','/planos','/criar','/contato','/privacidade','/termos'];
const clean=v=>String(v||'').toLowerCase().replace(/[^a-z0-9_-]/g,'').slice(0,60);
export function growthAtivo(){
 if(typeof window==='undefined'||!['tonsdellas.com.br','www.tonsdellas.com.br'].includes(location.hostname)||navigator.webdriver)return false;
 try {const q=new URLSearchParams(location.search);if(q.get('analytics')==='off'){localStorage.setItem('tons:analytics-off','1');localStorage.removeItem('tons:growth-return');sessionStorage.removeItem('tons:growth-id');sessionStorage.removeItem('tons:growth-attr')}if(q.get('analytics')==='on')localStorage.removeItem('tons:analytics-off');return localStorage.getItem('tons:analytics-off')!=='1'}catch{return false}
}
export function atribuir(){
 const q=new URLSearchParams(location.search);let source=clean(q.get('utm_source')),camp=clean(q.get('utm_campaign')),content=clean(q.get('utm_content'));
 if(!sources.includes(source))source='';
 const previous=JSON.parse(sessionStorage.getItem('tons:growth-attr')||'null');
 if(previous)return previous;
 let h='';try{h=new URL(document.referrer).hostname.toLowerCase()}catch{}
 const match=(d)=>h===d||h.endsWith('.'+d);
 if(!source)source=match('instagram.com')?'instagram':match('facebook.com')||match('fb.com')?'facebook':match('whatsapp.com')||match('wa.me')?'whatsapp':/(^|\.)google\.[a-z.]+$/.test(h)?'google':match('tiktok.com')?'tiktok':match('bing.com')||match('duckduckgo.com')||match('yahoo.com')?'busca':h&&!match('tonsdellas.com.br')?'outros':'direto';
 const a={source,camp:camp||'sem-campanha',content:content||'sem-conteudo'};sessionStorage.setItem('tons:growth-attr',JSON.stringify(a));return a;
}
export function origemLegado(){
 const a=atribuir();return ({instagram:'https://instagram.com',facebook:'https://facebook.com',whatsapp:'https://wa.me',google:'https://google.com',tiktok:'https://tiktok.com',busca:'https://bing.com',outros:'https://outros.invalid',direto:''})[a.source]||null;
}
export function growthSession(){
 if(!growthAtivo())return null;
 try{let id=sessionStorage.getItem('tons:growth-id');if(!id){id=crypto.randomUUID();sessionStorage.setItem('tons:growth-id',id)}return id}catch{return null}
}
const day=()=>new Intl.DateTimeFormat('en-CA',{timeZone:'America/Fortaleza',year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date());
let geoPromise;
async function geo(){if(!geoPromise)geoPromise=fetch('/api/growth-local',{cache:'no-store'}).then(r=>r.ok?r.json():{}).catch(()=>({}));return geoPromise}
function classification(){
 const d=day();try{
 let x=JSON.parse(localStorage.getItem('tons:growth-return')||'null');
 if(x?.dia===d)return x.retorno?'retorno':'novo';
 const days=x?.dia?(Date.parse(d)-Date.parse(x.dia))/86400000:Infinity;
 const retorno=days>0&&days<=30;
 localStorage.setItem('tons:growth-return',JSON.stringify({dia:d,retorno}));
 return retorno?'retorno':'novo';
 }catch{return null}
}
async function send(id,a,evento,pagina,g={}){
 await rpc('registrar_growth',{p_sessao:id,p_evento:evento,p_pagina:pagina,p_origem:a.source,p_campanha:a.camp,p_conteudo:a.content,p_geo:g});
}
export async function growth(evento,pagina=typeof location==='undefined'?'':location.pathname){
 if(!growthAtivo()||!paths.includes(pagina))return;
 try{const id=growthSession();if(!id)return;const a=atribuir();
 await send(id,a,evento,pagina);
 if(evento==='pagina'){
 const d=day(), key='tons:growth-class:'+d;
 if(!sessionStorage.getItem(key)){const classe=classification();if(classe){sessionStorage.setItem(key,'1');try{await send(id,a,classe,pagina)}catch{sessionStorage.removeItem(key)}}}
 const g=await geo();if(growthAtivo()&&g?.pais)await send(id,a,'pagina',pagina,g);
 }
 }catch{}
}
