"use client";
import InlinePicker from './InlinePicker';
import {useEffect,useState} from 'react';
import {rpc} from '../../lib/supabase';
import {growth} from '../../lib/growth';
import s from './perfil.module.css';
const UFS='AC AL AP AM BA CE DF ES GO MA MT MS MG PA PB PR PE PI RJ RN RS RO RR SC SP SE TO'.split(' ');
export const PERFIL_INICIAL={segmento:'',uf:'',cidade:'',porte:'',instagram:'',origem:'',sistema:'',dificuldade:''};
export function perfilValido(p){return ['nail','salao','lash','estetica','outros'].includes(p.segmento)&&UFS.includes(p.uf)&&p.cidade.trim().length>=2&&['1','2-3','4-5','6-10','11+'].includes(p.porte)}
export default function PerfilCadastro({perfil,aoMudar}){
 const p=perfil;const set=k=>e=>aoMudar({...p,[k]:e.target.value});
 return <section className={s.card} aria-label="Perfil do negócio"><h2>Sobre seu negócio</h2><p>Personalize sua experiência. Os dados complementares ajudam a oferecer suporte adequado.</p>
 <InlinePicker label="Segmento de atuação *" value={p.segmento} options={[['','Selecione'],['nail','Manicure e Nail Designer'],['salao','Salão de beleza e cabeleireiro'],['lash','Lash e Brow Designer'],['estetica','Estética'],['outros','Outros serviços de beleza']].map(([value,label])=>({value,label}))} onChange={value=>set('segmento')({target:{value}})}/>
 <div className={s.grid}><InlinePicker label="Estado *" value={p.uf} options={[{value:'',label:'UF'},...UFS.map(x=>({value:x,label:x}))]} onChange={value=>set('uf')({target:{value}})} searchable/><label>Cidade *<input value={p.cidade} onChange={set('cidade')} maxLength={80} autoComplete="address-level2" placeholder="Ex.: Fortaleza"/></label></div>
 <InlinePicker label="Quantidade de profissionais *" value={p.porte} options={[['','Selecione'],['1','Somente eu'],['2-3','2 a 3'],['4-5','4 a 5'],['6-10','6 a 10'],['11+','11 ou mais']].map(([value,label])=>({value,label}))} onChange={value=>set('porte')({target:{value}})}/>
 <label>Instagram profissional (opcional)<input value={p.instagram} onChange={set('instagram')} maxLength={60} placeholder="@seuestudio"/></label>
 <InlinePicker label="Como conheceu a plataforma? (opcional)" value={p.origem} options={[{value:'',label:'Prefiro não informar'},...['Instagram','Facebook','WhatsApp','Google','TikTok','Indicação','Outros'].map(x=>({value:x,label:x}))]} onChange={value=>set('origem')({target:{value}})}/>
 <details><summary>Mais sobre sua gestão (opcional)</summary><label>Sistema atual<input value={p.sistema} onChange={set('sistema')} maxLength={80} placeholder="Ex.: agenda manual"/></label><label>Principal dificuldade<textarea value={p.dificuldade} onChange={set('dificuldade')} maxLength={160} rows={2}/></label></details></section>
}
export function useStatusComercial(){const [status,setStatus]=useState(null);useEffect(()=>{let ativo=true;rpc('comercial_verificacao_status').then(r=>{if(ativo)setStatus(r?.ok?r:null)}).catch(()=>{if(ativo)setStatus(null)});return()=>{ativo=false}},[]);return status}
export function VerificarContato({destino,prova,aoProvar,disponivel}){
 const [id,setId]=useState(''),[codigo,setCodigo]=useState(''),[erro,setErro]=useState(''),[busy,setBusy]=useState(false),[ate,setAte]=useState(0),[agora,setAgora]=useState(0);
 const label='e-mail';
 useEffect(()=>{setId('');setCodigo('');setErro('');setAte(0);aoProvar('')},[destino]); // invalidate on contact change
 useEffect(()=>{if(!ate)return;setAgora(Date.now());const t=setInterval(()=>setAgora(Date.now()),1000);return()=>clearInterval(t)},[ate]);
 async function enviar(){setBusy(true);setErro('');try{const r=await rpc('comercial_enviar_codigo',{p_canal:'email',p_destino:destino});if(!r?.ok)throw new Error(r?.erro||'Envio indisponível.');setId(r.id);setCodigo('');aoProvar('');setAte(Date.now()+60000)}catch(e){setErro(e.message)}finally{setBusy(false)}}
 async function confirmar(){setBusy(true);setErro('');try{const r=await rpc('comercial_confirmar_codigo',{p_id:id,p_canal:'email',p_destino:destino,p_codigo:codigo});if(!r?.ok)throw new Error(r?.erro||'Código inválido.');aoProvar(r.id);growth('email_confirmado');setCodigo('')}catch(e){setErro(e.message)}finally{setBusy(false)}}
 if(!disponivel)return <p className={s.note}>Canal {label} ainda indisponível.</p>;
 return <div className={s.verify}><strong>{prova?'✓ ':''}Confirmar {label}</strong>{prova?<><p role="status">E-mail confirmado nesta sessão. Finalize o cadastro em até 15 minutos.</p><button type="button" className="botao-linha" onClick={()=>{aoProvar('');setId('');setCodigo('')}}>Verificar novamente</button></>:<><button type="button" className="botao-linha" disabled={busy||!destino||ate>agora} onClick={enviar}>{busy?'Aguarde…':ate>agora?`Reenviar em ${Math.ceil((ate-agora)/1000)}s`:id?'Reenviar código':'Enviar código de segurança'}</button>{id&&<><label>Código de 6 dígitos<input inputMode="numeric" autoComplete="one-time-code" value={codigo} maxLength={6} onChange={e=>setCodigo(e.target.value.replace(/\D/g,''))}/></label><button type="button" className="botao-ouro" disabled={busy||codigo.length!==6} onClick={confirmar}>Confirmar código</button></>}</>}{erro&&<p role="alert" className={s.error}>{erro}</p>}</div>
}
