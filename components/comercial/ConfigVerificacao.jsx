"use client";
import {useEffect,useState} from 'react';
import {rpc} from '../../lib/supabase';
import s from './perfil.module.css';
export default function ConfigVerificacao({token}){
 const [status,setStatus]=useState(null),[msg,setMsg]=useState(''),[busy,setBusy]=useState(false);
 useEffect(()=>{if(token)rpc('master_comercial_verificacao',{p_token:token}).then(setStatus).catch(()=>setStatus(null))},[token]);
 async function salvar(p){setBusy(true);setMsg('');try{const r=await rpc('master_comercial_verificacao',{p_token:token,p});if(!r?.ok)throw new Error(r?.erro||'Não foi possível salvar.');setStatus(r);setMsg('Configuração salva.')}catch(e){setMsg(e.message)}finally{setBusy(false)}}
 if(!status?.ok)return <p>Configuração de verificação indisponível até a instalação do SQL V3.</p>;
 return <section className={s.card}><h2>Segurança do cadastro gratuito</h2><p>Resend: {status.email?'configurado':'pendente'} · E-mail obrigatório: {status.obrigatorio?'sim':'não'}</p><p>Somente o e-mail recebe código. O WhatsApp é informado no cadastro, sem envio de mensagens automáticas e sem comprovação de titularidade. Para homologar, abra /criar no domínio oficial e confirme um código recebido em seu próprio e-mail, sem concluir o cadastro.</p><button className="botao-ouro" type="button" disabled={busy||(!status.obrigatorio&&!status.email)} onClick={()=>{if(window.confirm(status.obrigatorio?'Desativar a exigência de confirmação do e-mail?':'Exigir confirmação por e-mail em todos os novos cadastros?'))salvar({obrigatorio:!status.obrigatorio})}}>{status.obrigatorio?'Desativar exigência':'Ativar confirmação obrigatória por e-mail'}</button>{msg&&<p role="status">{msg}</p>}</section>
}
