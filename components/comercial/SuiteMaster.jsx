"use client";
import {useEffect,useState} from 'react';
import {rpc} from '../../lib/supabase';
import GrowthIcon from './GrowthIcon';
import s from './growth.module.css';
export default function SuiteMaster({token,painel}){
 const [d,D]=useState(null),[error,E]=useState(false);
 async function load(){E(false);try{const r=await rpc('master_suite_status',{p_token:token});if(!r?.ok)throw Error();D(r)}catch{E(true)}}
 useEffect(()=>{if(token)load()},[token]);
 const br=n=>n==null?'—':Number(n).toLocaleString('pt-BR',{style:'currency',currency:'BRL'});
 return <section className={s.panel}><div className={s.panelHead}><span className={s.iconTile}><GrowthIcon name="chart"/></span><div><h3>Expansão e saúde operacional</h3><p className={s.muted}>Indicadores de uso, receita e monitoramento da fila financeira.</p></div></div><div className={s.metrics}>{[['Receita anualizada estimada',painel?.mrr==null?'—':br(Number(painel.mrr)*12)],['Receita recorrente mensal',br(painel?.mrr)],['Salões sem agendamentos criados em 30 dias',d?.saloes_sem_atividade_30d],['Salões na vitrine',d?.saloes_publicados],['Webhooks pendentes',d?.webhook_pendentes],['Webhooks com falha',d?.webhook_falhas]].map(([n,v])=><article className={s.metric} key={n}><span>{n}</span><strong>{v??'—'}</strong></article>)}</div><p className={s.muted}>Receita anualizada = receita mensal estimada × 12; não é previsão de recebimento. Falta de agendamentos não significa cancelamento.</p><h4>Salões publicados por estado</h4>{d?.geografia?.length?d.geografia.map(x=><p key={x.uf}>{x.uf} · {x.total}</p>):<p>Sem publicação geográfica registrada.</p>}{error&&<p role="alert">Consulta indisponível.</p>}<button className={s.btn} onClick={load}>Atualizar indicadores</button></section>
}
