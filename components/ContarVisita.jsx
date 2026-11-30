"use client";

import { useEffect } from "react";
import { usePathname } from "next/navigation";
import { rpc } from "../lib/supabase";
import { eventoComercial } from "../lib/comercialEventos";
import { growth, growthAtivo, origemLegado } from "../lib/growth";

// Conta a visita (sem cookies). Painéis internos não entram na conta.
const INTERNAS = /^\/(admin|master|equipe|api)(\/|$)/;

export default function ContarVisita() {
  const caminho = usePathname();
  useEffect(() => {
    if (!caminho || INTERNAS.test(caminho)) return;
    eventoComercial("visitou");
    growth("pagina", caminho);
    const ping = () => { if (document.visibilityState === "visible" && document.hasFocus()) growth("ativo", caminho); };
    const timer = setInterval(ping, 60000);
    const click = (e) => {
      const a = e.target instanceof Element ? e.target.closest("a[href]") : null;
      if (a) { try { const u = new URL(a.href); if (u.origin === location.origin && u.pathname === "/criar") eventoComercial("clicou_teste"); if (u.origin === location.origin && (u.pathname === "/planos" || u.hash === "#planos")) growth("clicou_planos", caminho); if (["wa.me","api.whatsapp.com","web.whatsapp.com"].includes(u.hostname)) growth("clicou_whatsapp", caminho); if (u.hostname.endsWith(".tonsdellas.com.br") && u.hostname !== "www.tonsdellas.com.br" && !INTERNAS.test(u.pathname)) growth("clicou_demo", caminho); } catch {} }
    };
    document.addEventListener("click", click);
    return () => { clearInterval(timer); document.removeEventListener("click", click); };
  }, [caminho]);
  useEffect(() => {
    if (!caminho || INTERNAS.test(caminho)) return;
    try {
      if (navigator.webdriver) return;
      if (["tonsdellas.com.br","www.tonsdellas.com.br"].includes(location.hostname) && !growthAtivo()) return;
      const dia = new Intl.DateTimeFormat("en-CA", {timeZone:"America/Fortaleza",year:"numeric",month:"2-digit",day:"2-digit"}).format(new Date());
      const chave = `tons:visita:${dia}:${caminho}`;
      if (sessionStorage.getItem(chave)) return;
      sessionStorage.setItem(chave, "1");
    } catch {}
    let origem = "";
    try {
      const ref = document.referrer ? new URL(document.referrer) : null;
      if (ref && ref.hostname !== window.location.hostname) origem = ref.href.slice(0, 200);
    } catch {}
    if (growthAtivo()) { try { origem = origemLegado() || ""; } catch {} }
    rpc("registrar_visita", { p_caminho: caminho, p_origem: origem || null }).catch(() => {});
  }, [caminho]);
  return null;
}
