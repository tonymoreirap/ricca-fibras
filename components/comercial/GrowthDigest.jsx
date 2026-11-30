"use client";
import {useEffect,useState} from 'react';
import {rpc} from '../../lib/supabase';
import s from './growth.module.css';
export default function GrowthDigest({token}){
 const [config,setConfig]=useState(null),[busy,setBusy]=useState(false),[msg,setMsg]=useState('');
 useEffect(()=>{let active=true;rpc('master_growth_resumo',{p_token:token}).then(r=>{if(active)setConfig(r)}).catch(()=>{if(active)setMsg('Configuração indisponível')});return()=>{active=false}},[token]);
 async function toggle(){if(!config?.ok)return;if(!config.ativo&&!window.confirm('Receber um resumo por semana no seu e-mail Master?'))return;setBusy(true);setMsg('');try{const r=await rpc('master_growth_resumo',{p_token:token,p_ativo:!config.ativo});if(!r?.ok)throw Error(r?.erro||'Não foi possível salvar');setConfig(r);setMsg(r.ativo?'Resumo semanal ativado.':'Resumo semanal desativado.')}catch(e){setMsg(e.message)}finally{setBusy(false)}}
 return <section className={s.panel}><h3>Relatório executivo por e-mail</h3><p className={s.muted}>Envio opcional toda segunda-feira, às 8h de Fortaleza, usando a fila de e-mails e o Resend existentes. Dados agregados, sem contatos de clientes.</p>{config?.ok&&<><p>Destino: {config.email||'E-mail Master não cadastrado'}</p><p>Resumo: {config.ativo?'Ativado':'Desativado'} · Resend: {config.resend?'Configurado':'Pendente'}</p>{config.ultimo_status&&<small>Último envio: {config.ultimo_status}</small>}<div className={s.actions}><button className={config.ativo?s.btn:s.primary} onClick={toggle} disabled={busy||(!config.ativo&&(!config.resend||!config.email))}>{busy?'Salvando…':config.ativo?'Desativar resumo semanal':'Ativar resumo semanal'}</button></div></>}{msg&&<p role="status" className={s.muted}>{msg}</p>}</section>
}
