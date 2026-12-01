"use client";
import {useCallback,useEffect,useState} from 'react';
import {rpc} from '../../lib/supabase';
import GrowthIcon from './GrowthIcon';
import MasterMfa from './MasterMfa';
import FinancialWebhook from './FinancialWebhook';
import Governance from './Governance';
import {MASTER_MARKER} from '../../lib/masterSessionPolicy.mjs';
import s from './growth.module.css';
const labels={sessao_criada:'Sessão administrativa iniciada',cobranca_criada:'Cobrança criada',cobranca_status:'Situação de cobrança alterada',mfa_ativada:'Autenticador ativado',mfa_confirmada:'Verificação em duas etapas confirmada',mp_webhook_configurado:'Assinatura do webhook configurada'};
const fmt=v=>new Date(v).toLocaleString('pt-BR',{timeZone:'America/Fortaleza'});
export default function SecurityV51({token}){
 const [data,setData]=useState(null),[error,setError]=useState(''),[busy,setBusy]=useState(false);
 const load=useCallback(async()=>{setBusy(true);setError('');try{const r=await rpc('master_security_status',{p_token:token});if(!r?.ok)throw Error('Auditoria indisponível');setData(r)}catch{setError('Não foi possível consultar a auditoria.')}finally{setBusy(false)}},[token]);
 useEffect(()=>{if(token)load()},[load,token]);
 return <><section className={s.panel}><div className={s.panelHead}><span className={s.iconTile}><GrowthIcon name="shield"/></span><div><h3>Session Security · V5.3</h3><p className={s.muted}>Proteção do token Master no servidor e cookie exclusivo deste domínio.</p></div></div><p><b>{token===MASTER_MARKER&&data?.ok?'Sessão protegida confirmada':token===MASTER_MARKER?'Verificando sessão protegida…':'Sessão anterior · entre novamente'}</b></p><div className={s.metrics}>{[['HttpOnly','Token indisponível ao JavaScript'],['Secure','Envio exclusivo por HTTPS'],['SameSite Strict','Operações restritas à mesma origem'],['24 horas','Limite da sessão Master']].map(([n,d])=><article className={s.metric} key={n}><span className={s.iconTile}><GrowthIcon name={n==='24 horas'?'clock':'shield'}/></span><strong style={{fontSize:'19px'}}>{n}</strong><small>{d}</small></article>)}</div><p className={s.muted}>O autenticador permanece ativo. A proteção do token é específica do Master nesta entrega; outras sessões continuam no modelo anterior.</p></section><MasterMfa token={token}/><FinancialWebhook token={token}/><Governance token={token}/><section className={s.panel}><div className={s.panelHead}><span className={s.iconTile}><GrowthIcon name="shield"/></span><div><h3>Security & Payments · V5.4</h3><p className={s.muted}>Auditoria exclusiva do Master, sem senhas, tokens ou dados de cartão.</p></div></div>
 {error&&<p role="alert">{error}</p>}
 {data&&<><div className={s.metrics}>{[['Atividades em 7 dias',data.auditoria_7d],['Sessões administrativas',data.sessoes_admin_7d],['Cobranças criadas',data.cobrancas_7d]].map(([name,n])=><article className={s.metric} key={name}><span className={s.iconTile}><GrowthIcon name={name.includes('Cobranças')?'wallet':'shield'}/></span><span>{name}</span><strong>{Number(n).toLocaleString('pt-BR')}</strong></article>)}</div><h4>Atividades recentes</h4>{data.ultimos?.length?data.ultimos.map((e,i)=><div className={s.test} key={i}><div><b>{labels[e.evento]||e.evento}</b><small>{e.empresa||'Master'} · {fmt(e.criado)}</small></div><span>{e.detalhe?.perfil|| (e.detalhe?.depois ? e.detalhe.antes+' → '+e.detalhe.depois : e.detalhe?.meses ? e.detalhe.meses+' mês(es)' : '')}</span></div>):<p className={s.muted}>Nenhuma atividade registrada desde a ativação.</p>}</>}
 <button className={s.btn} onClick={load} disabled={busy}><GrowthIcon name="refresh" size={17}/>{busy?'Atualizando…':'Atualizar auditoria'}</button>
 <p className={s.muted}>Novas sessões: Master até 1 dia; administradores e profissionais até 7 dias. Sessões anteriores mantêm seu prazo original. A auditoria não é certificação de segurança nem confirmação financeira do Mercado Pago.</p>
 </section></>
}
