"use client";
import InlinePicker from '../../components/comercial/InlinePicker';
import {useEffect,useState} from 'react';
import {Cabecalho,Rodape} from '../../components/site/Moldura';
import {rpc} from '../../lib/supabase';
import GrowthIcon from '../../components/comercial/GrowthIcon';
import s from '../admin/crescimento/suite.module.css';
const cats={unhas:'Unhas',cilios:'Cílios',cabelos:'Cabelos',estetica:'Estética',maquiagem:'Maquiagem',outros:'Outros'};
const norm=v=>String(v||'').normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase();
export default function Explorar(){
 const [list,L]=useState(null),[q,Q]=useState(''),[cat,C]=useState(''),[uf,U]=useState(''),[error,E]=useState(false);
 useEffect(()=>{rpc('suite_vitrine_publica',{}).then(r=>{if(!Array.isArray(r))throw Error();L(r)}).catch(()=>E(true))},[]);
 const visible=(list||[]).filter(x=>(!cat||x.categoria===cat)&&(!uf||x.uf===uf)&&norm(x.nome+' '+x.cidade).includes(norm(q)));
 return <div className="st"><Cabecalho/><main className="st-pagina"><div className="st-in"><h1>Encontre seu salão de beleza</h1><p>Conheça os salões participantes do Tons Dellas e agende diretamente no app de cada um.</p><div className={s.fields}><label>Nome ou cidade<input placeholder="Ex.: Fortaleza" value={q} onChange={e=>Q(e.target.value)}/></label><InlinePicker label="Categoria" value={cat} options={[{value:'',label:'Todas'},...Object.entries(cats).map(([value,label])=>({value,label}))]} onChange={C}/><InlinePicker label="Estado" value={uf} options={[{value:'',label:'Todos'},...[...new Set((list||[]).map(x=>x.uf))].sort().map(x=>({value:x,label:x}))]} onChange={U} searchable/></div>{error?<p>Diretório indisponível no momento.</p>:list===null?<p>Carregando…</p>:visible.length?<div className={s.grid}>{visible.map(x=><article key={x.slug} className={s.metric}><GrowthIcon name="store" size={28}/><strong style={{fontSize:24}}>{x.nome}</strong><span>{cats[x.categoria]} · {x.cidade}/{x.uf}</span>{/^[a-z0-9.-]+\.[a-z]{2,}$/i.test(x.host)&&<a className={s.primary} href={'https://'+x.host}>Conhecer salão</a>}</article>)}</div>:<p>Nenhum salão publicado para esses filtros.</p>}<p>Somente estabelecimentos que autorizaram a publicação aparecem na vitrine. O diretório não certifica qualidade, disponibilidade ou reputação.</p></div></main><Rodape/></div>
}
