"use client";

import { useEffect, useRef, useState } from "react";
import { usePathname } from "next/navigation";

const LIMITE = 84;
const TELAS = ["/admin", "/cliente", "/equipe", "/visitante"];

// Puxar a tela para baixo no topo atualiza os dados (anel dourado enche até soltar)
export default function PuxarAtualizar() {
  const rota = usePathname();
  const [puxa, setPuxa] = useState(0);
  const [indo, setIndo] = useState(false);
  const est = useRef(null);
  const ativo = TELAS.some((t) => rota === t || rota.startsWith(`${t}/`));

  useEffect(() => {
    if (!ativo) return;
    const livre = () => window.scrollY <= 0 && !document.querySelector('[role="dialog"], .foto-folha-fundo, .modal-fundo');
    const ini = (e) => { est.current = e.touches.length === 1 && livre() ? { y: e.touches[0].clientY, x: e.touches[0].clientX, eixo: null } : null; };
    const mov = (e) => {
      const c = est.current; if (!c) return;
      const dy = e.touches[0].clientY - c.y; const dx = e.touches[0].clientX - c.x;
      if (!c.eixo) { if (Math.abs(dy) < 8 && Math.abs(dx) < 8) return; c.eixo = dy > 0 && Math.abs(dy) > Math.abs(dx) ? "y" : "n"; }
      if (c.eixo !== "y" || window.scrollY > 0) { if (c.eixo === "n") est.current = null; return; }
      setPuxa(Math.min(LIMITE * 1.35, dy * 0.55));
    };
    const fim = () => {
      const c = est.current; est.current = null;
      if (!c || c.eixo !== "y") return setPuxa(0);
      setPuxa((p) => {
        if (p >= LIMITE * 0.55) {
          setIndo(true);
          if (navigator.vibrate) try { navigator.vibrate(10); } catch {}
          setTimeout(() => window.location.reload(), 350);
          return LIMITE * 0.55;
        }
        return 0;
      });
    };
    document.addEventListener("touchstart", ini, { passive: true });
    document.addEventListener("touchmove", mov, { passive: true });
    document.addEventListener("touchend", fim, { passive: true });
    document.addEventListener("touchcancel", fim, { passive: true });
    return () => { document.removeEventListener("touchstart", ini); document.removeEventListener("touchmove", mov); document.removeEventListener("touchend", fim); document.removeEventListener("touchcancel", fim); };
  }, [ativo]);

  if (!ativo || (puxa <= 2 && !indo)) return null;
  const pronto = puxa >= LIMITE * 0.55;
  const prog = Math.min(1, puxa / (LIMITE * 0.55));
  return (
    <div className="puxar" role="status" style={{ transform: `translateY(${Math.min(puxa, LIMITE) - 56}px)`, opacity: Math.min(1, puxa / 30) }}>
      <i className={indo ? "girando" : ""} style={{ "--p": prog, transform: indo ? undefined : `rotate(${prog * 220}deg)` }} />
      <span>{indo ? "Atualizando…" : pronto ? "Solte para atualizar" : "Puxe para atualizar"}</span>
    </div>
  );
}
