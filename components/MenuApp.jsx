"use client";

import { useEffect, useState } from "react";
import Link from "next/link";
import GrowthIcon from "./comercial/GrowthIcon";
import { usePathname, useRouter } from "next/navigation";
import { rpc } from "../lib/supabase";
import { MASTER_MARKER } from "../lib/masterSessionPolicy.mjs";
import { lerSessao, limparSessao } from "../lib/sessao";
import { IconeCasa, IconeBrilho, IconeCalendario, IconeSair, IconeCoroa, IconeMais } from "./Icones";

// Quem está usando o app neste aparelho: "admin" (Luana ou master), "cliente" ou null (visitante)
export function useQuemEsta() {
  const [quem, setQuem] = useState(undefined);
  useEffect(() => {
    const adm = lerSessao("admin");
    const cli = lerSessao("cliente");
    setQuem(adm?.token ? { tipo: "admin", ...adm } : cli?.token ? { tipo: "cliente", ...cli } : null);
  }, []);
  return quem;
}

export async function sairDeTudo(router) {
  const tokens = [lerSessao("admin")?.token, lerSessao("cliente")?.token].filter(Boolean);
  const encerramento=limparSessao("admin");
  limparSessao("cliente");
  await Promise.all([encerramento,...tokens.filter(t=>t!==MASTER_MARKER).map(t=>rpc("sair",{p_token:t}).catch(()=>{}))]);
  router.replace("/");
}

// Menu fixo do rodapé para quem entrou. A dona vê o Painel; a cliente vê a área dela.
export default function MenuApp({ quem, aoNovoHorario, premiumAdmin=false, aoIrSecao, aoMais }) {
  const router = useRouter();
  const rota = usePathname();
  if (!quem) return null;
  const atual = (h) => (rota === h ? "page" : undefined);
  const admin = quem.tipo === "admin";
  if(admin&&premiumAdmin)return <nav className="abas p9-bottom" aria-label="Menu empresa"><button type="button" aria-current="page" onClick={()=>window.scrollTo({top:0,behavior:"smooth"})}><IconeCasa/>Início</button><button type="button" onClick={()=>aoIrSecao?.("agenda")}><IconeCalendario/>Agenda</button><button type="button" onClick={()=>aoIrSecao?.("clientes")}><GrowthIcon name="users"/>Clientes</button><Link href="/admin/resultados"><GrowthIcon name="wallet"/>Financeiro</Link><button type="button" onClick={aoMais}><GrowthIcon name="more"/>Mais</button></nav>;

  return (
    <nav className="abas" aria-label="Menu">
      {admin ? (
        <Link href="/admin" aria-current={atual("/admin")}>
          <IconeCoroa />
          Painel
        </Link>
      ) : (
        <Link href="/cliente" aria-current={atual("/cliente")}>
          <IconeCasa />
          Minha área
        </Link>
      )}
      <Link href="/visitante" aria-current={atual("/visitante")}>
        <IconeBrilho />
        Salão
      </Link>
      {admin && aoNovoHorario ? (
        <button type="button" onClick={aoNovoHorario}>
          <IconeMais />
          Novo horário
        </button>
      ) : (
        <Link href={admin ? "/admin?novo=1" : "/agendar"} aria-current={atual("/agendar")}>
          <IconeCalendario />
          {admin ? "Novo horário" : "Agendar"}
        </Link>
      )}
      <button type="button" onClick={() => sairDeTudo(router)}>
        <IconeSair />
        Sair
      </button>
    </nav>
  );
}
