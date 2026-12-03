"use client";

import { useEffect, useState } from "react";
import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { rpc } from "../lib/supabase";
import { MASTER_MARKER } from "../lib/masterSessionPolicy.mjs";
import { lerSessao, limparSessao } from "../lib/sessao";
import { IconeCasa, IconeSalao, IconeCalendario, IconeSair, IconePainel, IconeCalendarioMais, IconeCoroa, IconePromocao } from "./Icones";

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
export default function MenuApp({ quem, aoNovoHorario }) {
  const router = useRouter();
  const rota = usePathname();
  if (!quem) return null;
  const atual = (h) => (rota === h ? "page" : undefined);
  const admin = quem.tipo === "admin";

  return (
    <nav className="abas" aria-label="Menu">
      {admin ? (
        <Link href="/admin" aria-current={atual("/admin")}>
          <IconePainel />
          Painel
        </Link>
      ) : (
        <Link href="/cliente" aria-current={atual("/cliente")}>
          <IconeCasa />
          Início
        </Link>
      )}
      <Link href="/visitante" aria-current={atual("/visitante")}>
        <IconeSalao />
        Salão
      </Link>
      {admin && aoNovoHorario ? (
        <button type="button" className="abas-centro" onClick={aoNovoHorario}>
          <i><IconeCalendarioMais strokeWidth={1.8} /></i>
          Novo horário
        </button>
      ) : (
        <Link className="abas-centro" href={admin ? "/admin?novo=1" : "/agendar"} aria-current={atual("/agendar")}>
          <i><IconeCalendario /></i>
          {admin ? "Novo horário" : "Agendar"}
        </Link>
      )}
      {admin ? (
        <Link href="/admin/promocoes" aria-current={atual("/admin/promocoes")}>
          <IconePromocao />
          Promoções
        </Link>
      ) : (
        <Link href="/cliente/beleza" aria-current={rota.startsWith("/cliente/beleza") ? "page" : undefined}>
          <IconeCoroa />
          Beleza
        </Link>
      )}
      <button type="button" onClick={() => sairDeTudo(router)}>
        <IconeSair />
        Sair
      </button>
    </nav>
  );
}
