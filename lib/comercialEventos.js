import { growth, growthAtivo, atribuir } from './growth';
import { rpc } from './supabase';
export async function eventoComercial(evento){
 if(!growthAtivo())return;
 if(evento!=='visitou')growth(evento);
 try{
 const a=atribuir(), day=new Intl.DateTimeFormat('en-CA',{timeZone:'America/Fortaleza',year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date());
 const key='tons:comercial:'+day+':'+evento;if(sessionStorage.getItem(key))return;
 await rpc('registrar_evento_comercial',{p_evento:evento,p_origem:a.source,p_campanha:a.camp});sessionStorage.setItem(key,'1');
 }catch{}
}
