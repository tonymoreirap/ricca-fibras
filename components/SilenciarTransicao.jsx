"use client";

import { useEffect } from "react";

// Quando a barra do navegador muda de tamanho no meio de uma transição de tela, o navegador cancela só a animação.
// A navegação segue normalmente; aqui só evitamos o erro barulhento no console.
export default function SilenciarTransicao() {
  useEffect(() => {
    const ignorar = (e) => {
      if (/transition was (aborted|skipped)|viewport size changed/i.test(String(e?.reason?.message || e?.message || ""))) e.preventDefault();
    };
    window.addEventListener("unhandledrejection", ignorar);
    window.addEventListener("error", ignorar);
    return () => { window.removeEventListener("unhandledrejection", ignorar); window.removeEventListener("error", ignorar); };
  }, []);
  return null;
}
