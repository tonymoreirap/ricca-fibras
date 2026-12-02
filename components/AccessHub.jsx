"use client";
import Link from "next/link";
import { useEffect, useState } from "react";
import { lerSessao } from "../lib/sessao";
const profiles=[
 {key:"cliente",title:"Sou cliente",detail:"Agendamentos, resultados e benefícios",href:"/entrar?perfil=cliente",area:"/cliente",icon:"heart"},
 {key:"admin",title:"Sou empresária",detail:"Gestão do meu negócio de beleza",href:"/admin/entrar",area:"/admin",icon:"crown"},
 {key:"profissional",title:"Sou profissional",detail:"Minha agenda e atendimentos",href:"/equipe/entrar",area:"/equipe",icon:"case"}
];
function Icon({kind}){return <svg viewBox="0 0 24 24" width="25" height="25" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">{kind==="heart"?<path d="M20.8 8.6c0 4-8.8 9.4-8.8 9.4S3.2 12.6 3.2 8.6a4.6 4.6 0 0 1 8.8-1.8 4.6 4.6 0 0 1 8.8 1.8Z"/>:kind==="crown"?<><path d="m3 6 4.5 5L12 4l4.5 7L21 6l-2 12H5Z"/><path d="M5 21h14"/></>:<><rect x="3" y="7" width="18" height="14" rx="2"/><path d="M8 7V5a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2M3 13h18M10 13v2h4v-2"/></>}</svg>}
export default function AccessHub(){
 const [active,A]=useState({});
 useEffect(()=>{A(Object.fromEntries(profiles.map(p=>[p.key,Boolean(lerSessao(p.key)?.token)])))},[]);
 return <nav className="access-hub" aria-label="Escolha seu perfil de acesso">
 {profiles.map(p=><Link key={p.key} className="access-profile" href={active[p.key]?p.area:p.href}><span className="access-icon"><Icon kind={p.icon}/></span><span className="access-copy"><strong>{p.title}</strong><small>{active[p.key]?"Continuar na minha área":p.detail}</small></span><span aria-hidden="true" className="access-chevron">›</span></Link>)}
 <Link className="botao-ouro" href="/visitante">Explorar como visitante</Link>
 <p className="entrada-nota">Primeira vez? <Link href="/entrar?perfil=cliente&nova=1">Criar minha conta</Link></p>
 </nav>
}
