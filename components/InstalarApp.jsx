"use client";

import { useEffect, useState } from "react";
import { usePathname } from "next/navigation";
import { useSalao } from "./Empresa";

const CHAVE = "tons:instalar-fechou";
const PAUSA_DIAS = 14;
const SEM_CONVITE = ["/master", "/recibo", "/certificado"];

const instalado = () => window.matchMedia("(display-mode: standalone)").matches || navigator.standalone === true;
const ehIOS = () => /iphone|ipad|ipod/i.test(navigator.userAgent) || (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);
const ehSafari = () => !/crios|fxios|edgios|opios/i.test(navigator.userAgent);

function pausado() {
  try {
    const t = Number(localStorage.getItem(CHAVE));
    return t && Date.now() - t < PAUSA_DIAS * 86400000;
  } catch {
    return false;
  }
}

// Convite para colocar o app na tela inicial: botão direto no Android, passo a passo no iPhone.
export default function InstalarApp() {
  const salao = useSalao();
  const rota = usePathname() || "/";
  const [convite, setConvite] = useState(null); // "android" | "ios"
  const [evento, setEvento] = useState(null);
  const [aberto, setAberto] = useState(false);
  const [passos, setPassos] = useState(false);

  useEffect(() => {
    if (instalado() || pausado()) return;
    let tempo;
    const mostrar = (tipo) => { tempo = setTimeout(() => setConvite(tipo), 6000); };
    const aoOferecer = (e) => { e.preventDefault(); setEvento(e); mostrar("android"); };
    const aoInstalar = () => { setConvite(null); setEvento(null); };
    window.addEventListener("beforeinstallprompt", aoOferecer);
    window.addEventListener("appinstalled", aoInstalar);
    if (ehIOS()) mostrar("ios");
    return () => {
      clearTimeout(tempo);
      window.removeEventListener("beforeinstallprompt", aoOferecer);
      window.removeEventListener("appinstalled", aoInstalar);
    };
  }, []);

  function fechar() {
    try { localStorage.setItem(CHAVE, String(Date.now())); } catch {}
    setAberto(false);
    setConvite(null);
  }

  async function instalar() {
    if (!evento) return;
    evento.prompt();
    const r = await evento.userChoice.catch(() => null);
    setEvento(null);
    if (r?.outcome === "accepted") setConvite(null);
    else fechar();
  }

  if (!convite || SEM_CONVITE.some((p) => rota.startsWith(p))) return null;
  const nome = salao?.nome || "o app";
  const icone = salao?.slug !== "rica" && salao?.logo ? salao.logo : "/icon-192.png";

  return (
    <>
      {!passos && <div className="instalar-app" role="region" aria-label="Instalar o app">
        <img src={icone} alt="" width="44" height="44" />
        <div className="instalar-texto">
          <strong>Instalar o app</strong>
          <small>{nome} na tela inicial, abre com um toque.</small>
        </div>
        {convite === "android" ? (
          <button type="button" className="instalar-botao" onClick={instalar}>Instalar</button>
        ) : (
          <button type="button" className="instalar-botao" onClick={() => setPassos(true)}>Como fazer</button>
        )}
        <button type="button" className="instalar-fechar" onClick={fechar} aria-label="Agora não">×</button>
      </div>}
      {passos && (
        <div className="folha-fundo" role="dialog" aria-modal="true" aria-labelledby="inst-titulo" onClick={() => setPassos(false)}>
          <div className="folha instalar-folha" onClick={(e) => e.stopPropagation()}>
            <span className="folha-alca" />
            <h2 id="inst-titulo" className="folha-titulo">Instalar no iPhone</h2>
            {ehSafari() ? (
              <ol className="instalar-passos">
                <li>Toque em <strong>Compartilhar</strong>, o quadrado com a seta, na barra do Safari.</li>
                <li>Role e toque em <strong>Adicionar à Tela de Início</strong>.</li>
                <li>Toque em <strong>Adicionar</strong>. O ícone aparece na tela.</li>
              </ol>
            ) : (
              <p className="pronto-sub">Abra este endereço no <strong>Safari</strong> e repita o passo a passo: Compartilhar, depois Adicionar à Tela de Início.</p>
            )}
            <button type="button" className="botao-ouro" onClick={() => { setPassos(false); fechar(); }}>Entendi</button>
          </div>
        </div>
      )}
    </>
  );
}
