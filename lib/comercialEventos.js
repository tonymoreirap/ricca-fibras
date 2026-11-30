import { growth, growthAtivo, atribuir } from './growth';
import { rpc } from './supabase';
const SOURCES=['instagram','facebook','whatsapp','google','tiktok','busca','direto','outros'];
const clean=v=>String(v||'').toLowerCase().replace(/[^a-z0-9_-]/g,'').slice(0,60);
export async function eventoComercial(evento){
  if(typeof window==='undefined'||!['tonsdellas.com.br','www.tonsdellas.com.br'].includes(location.hostname)||navigator.webdriver)return;
  if(!growthAtivo())return;
  if(evento!=='visitou')growth(evento);
  try{
    const q=new URLSearchParams(location.search);let source=clean(q.get('utm_source')),camp=clean(q.get('utm_campaign'));
    if(!SOURCES.includes(source))source='';
    if(source||camp)sessionStorage.setItem('tons:campanha',JSON.stringify({source:source||'outros',camp:camp||'sem-campanha'}));
    let a=JSON.parse(sessionStorage.getItem('tons:campanha')||'null');
    if(!a){let h='';try{h=new URL(document.referrer).hostname}catch{};const source=SOURCES.find(x=>x!=='direto'&&x!=='outros'&&h.includes(x))||(h&&!h.endsWith('tonsdellas.com.br')?'outros':'direto');a={source,camp:'sem-campanha'};sessionStorage.setItem('tons:campanha',JSON.stringify(a));}
    const day=new Intl.DateTimeFormat('en-CA',{timeZone:'America/Fortaleza',year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date());
    const key=`tons:comercial:${day}:${evento}`;if(sessionStorage.getItem(key))return;
    await rpc('registrar_evento_comercial',{p_evento:evento,p_origem:a.source,p_campanha:a.camp});sessionStorage.setItem(key,'1');
  }catch{/* analytics must never break the app */}
}
