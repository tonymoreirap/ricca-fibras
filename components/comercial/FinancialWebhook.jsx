"use client";
import {useState,useEffect,useCallback} from 'react';
import {rpc} from '../../lib/supabase';
import GrowthIcon from './GrowthIcon';
import s from './growth.module.css';
const endpoint='https://tonsdellas.com.br/api/mercadopago/webhook';
const fmt=v=>Number(v||0).toLocaleString('pt-BR');
export default function FinancialWebhook({token}){
 const [d,setD]=useState(null),[msg,setMsg]=useState(''),[busy,setBusy]=useState(false),[editing,setEditing]=useState(false),[senha,setSenha]=useState(''),[secret,setSecret]=useState('');
 const load=useCallback(async()=>{try{const r=await rpc('master_mp_webhook_status',{p_token:token});if(!r?.ok)throw Error();setD(r)}catch{setMsg('Não foi possível consultar o webhook.')}},[token]);
 useEffect(()=>{if(token)load()},[token,load]);
 async function save(e){e.preventDefault();setBusy(true);setMsg('');try{const r=await rpc('master_mp_webhook_config',{p_token:token,p_senha:senha,p_segredo:secret});if(!r?.ok)throw Error(r?.erro||'Não foi possível salvar.');setD(r);setEditing(false);setMsg('Assinatura secreta armazenada. Teste o envio no Mercado Pago.')}catch(e){setMsg(e.message)}finally{setSenha('');setSecret('');setBusy(false)}}
 const copy=()=>navigator.clipboard.writeText(endpoint).then(()=>setMsg('URL copiada.')).catch(()=>setMsg('Selecione e copie a URL manualmente.'));
 return <section className={s.panel}><div className={s.panelHead}><span className={s.iconTile}><GrowthIcon name="wallet"/></span><div><h3>Financial Security · V5.4</h3><p className={s.muted}>Notificações assinadas, confirmação pela API e fila privada.</p></div></div>
 <p><b>{!d?'Consultando configuração…':d.configurado?(d.ultimo?'Assinatura configurada · notificações recebidas':'Assinatura configurada · aguardando primeira notificação'):'Aguardando configuração no Mercado Pago'}</b></p>
 {d&&<><div className={s.metrics}>{[['Recebidas em 7 dias',d.recebidos,'activity'],['Processadas em 7 dias',d.processados,'check'],['Pendentes',d.pendentes,'clock'],['Falhas em 7 dias',d.falhas,'alert'],['Ignoradas em 7 dias',d.ignorados,'shield']].map(([n,v,i])=><article key={n} className={s.metric}><span className={s.iconTile}><GrowthIcon name={i}/></span><span>{n}</span><strong>{fmt(v)}</strong></article>)}</div><p className={s.muted}>Fila: {d.worker?'habilitada':'indisponível'} · última notificação: {d.ultimo?new Date(d.ultimo).toLocaleString('pt-BR',{timeZone:'America/Fortaleza'}):'nenhuma'}. Processadas não significa cobranças pagas.</p></>}
 <h4>Configuração do Mercado Pago</h4><p className={s.muted}>Em Suas integrações → Webhooks, selecione a aplicação de produção, evento Pagamentos, cadastre esta URL e copie a assinatura secreta gerada. Não use o Access Token.</p>
 <label>URL de notificações<input readOnly value={endpoint} onFocus={e=>e.target.select()}/></label><button className={s.btn} onClick={copy}><GrowthIcon name="copy" size={16}/> Copiar URL</button>
 {d&&!editing&&<button className={s.primary} onClick={()=>setEditing(true)}>{d.configurado?'Substituir assinatura secreta':'Configurar assinatura secreta'}</button>}
 {editing&&<form onSubmit={save}><label>Senha atual do Master<input type="password" autoComplete="current-password" value={senha} onChange={e=>setSenha(e.target.value)} required/></label><label>Assinatura secreta do webhook<input type="password" autoComplete="off" maxLength={256} value={secret} onChange={e=>setSecret(e.target.value)} required/></label><button className={s.primary} disabled={busy||!senha||!secret}>{busy?'Salvando…':'Salvar assinatura'}</button><button type="button" className={s.btn} disabled={busy} onClick={()=>{setEditing(false);setSenha('');setSecret('')}}>Cancelar</button></form>}
 <p className={s.muted}>A assinatura não é exibida após salvar. A conciliação de 20 minutos continua ativa como contingência; a fila verifica notificações a cada minuto. O pagamento continua sendo validado pelo servidor.</p>
 <button className={s.btn} onClick={load}><GrowthIcon name="refresh" size={16}/> Atualizar situação</button>{msg&&<p role="status">{msg}</p>}</section>
}
