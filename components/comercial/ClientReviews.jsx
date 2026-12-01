"use client";
import {useEffect,useState,useCallback} from 'react';
import {rpc} from '../../lib/supabase';
import s from '../../app/admin/crescimento/suite.module.css';
export default function ClientReviews({token}){
 const [items,I]=useState(null),[msg,M]=useState(''),[busy,B]=useState(false);
 const load=useCallback(async()=>{try{const r=await rpc('cliente_suite_avaliacoes',{p_token:token});if(r?.ok)I(r.itens)}catch{M('Avaliações indisponíveis.')}},[token]);
 useEffect(()=>{if(token)load()},[token,load]);
 async function vote(id,nota){if(!window.confirm('Confirmar avaliação de '+nota+' estrela(s)?'))return;B(true);try{const r=await rpc('cliente_suite_avaliar',{p_token:token,p_id:id,p_nota:nota});if(!r?.ok)throw Error(r?.erro);await load();M('Obrigada pela avaliação!')}catch{M('Não foi possível registrar a avaliação.')}finally{B(false)}}
 if(!items?.length)return null;
 return <section className={s.panel}><h2>Avalie seu atendimento</h2><p>Sua avaliação é privada e ajuda o salão a melhorar.</p>{items.map(x=><article className={s.line} key={x.id}><div><b>{x.servico_nome}</b><small>{new Date(x.inicio).toLocaleDateString('pt-BR')}</small></div>{x.nota?<span>{x.nota}/5 ★</span>:<div className={s.actions}>{[1,2,3,4,5].map(n=><button type="button" className={s.btn} key={n} disabled={busy} onClick={()=>vote(x.id,n)} aria-label={n+' estrelas'}>{n} ★</button>)}</div>}</article>)}{msg&&<p role="status">{msg}</p>}</section>
}
