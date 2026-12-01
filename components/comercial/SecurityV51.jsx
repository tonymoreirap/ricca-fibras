"use client";
import {useCallback,useEffect,useState} from 'react';
import {rpc} from '../../lib/supabase';
import GrowthIcon from './GrowthIcon';
import MasterMfa from './MasterMfa';
import s from './growth.module.css';
const labels={sessao_criada:'Sessão administrativa iniciada',cobranca_criada:'Cobrança criada',cobranca_status:'Situação de cobrança alterada',mfa_ativada:'Autenticador ativado',mfa_confirmada:'Verificação em duas etapas confirmada'};
const fmt=v=>new Date(v).toLocaleString('pt-BR',{timeZone:'America/Fortaleza'});
export default function SecurityV51({token}){
 const [data,setData]=useState(null),[error,setError]=useState(''),[busy,setBusy]=useState(false);
 const load=useCallback(async()=>{setBusy(true);setError('');try{const r=await rpc('master_security_status',{p_token:token});if(!r?.ok)throw Error('Auditoria indisponível');setData(r)}catch{setError('Não foi possível consultar a auditoria.')}finally{setBusy(false)}},[token]);
 useEffect(()=>{if(token)load()},[load,token]);
 return <><MasterMfa token={token}/><section className={s.panel}><div className={s.panelHead}><span className={s.iconTile}><GrowthIcon name="shield"/></span><div><h3>Security & Payments · V5.2</h3><p className={s.muted}>Auditoria exclusiva do Master, sem senhas, tokens ou dados de cartão.</p></div></div>
 {error&&<p role="alert">{error}</p>}
 {data&&<><div className={s.metrics}>{[['Atividades em 7 dias',data.auditoria_7d],['Sessões administrativas',data.sessoes_admin_7d],['Cobranças criadas',data.cobrancas_7d]].map(([name,n])=><article className={s.metric} key={name}><span className={s.iconTile}><GrowthIcon name={name.includes('Cobranças')?'wallet':'shield'}/></span><span>{name}</span><strong>{Number(n).toLocaleString('pt-BR')}</strong></article>)}</div><h4>Atividades recentes</h4>{data.ultimos?.length?data.ultimos.map((e,i)=><div className={s.test} key={i}><div><b>{labels[e.evento]||e.evento}</b><small>{e.empresa||'Master'} · {fmt(e.criado)}</small></div><span>{e.detalhe?.perfil|| (e.detalhe?.depois ? e.detalhe.antes+' → '+e.detalhe.depois : e.detalhe?.meses ? e.detalhe.meses+' mês(es)' : '')}</span></div>):<p className={s.muted}>Nenhuma atividade registrada desde a ativação.</p>}</>}
 <button className={s.btn} onClick={load} disabled={busy}><GrowthIcon name="refresh" size={17}/>{busy?'Atualizando…':'Atualizar auditoria'}</button>
 <p className={s.muted}>Novas sessões: Master até 1 dia; administradores e profissionais até 7 dias. Sessões anteriores mantêm seu prazo original. A auditoria não é certificação de segurança nem confirmação financeira do Mercado Pago.</p>
 </section></>
}
