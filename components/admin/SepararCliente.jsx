"use client";

import { useState } from "react";
import { rpc } from "../../lib/supabase";

// Tira UM agendamento da ficha atual e cria uma cliente nova só para ele
// (para quando duas pessoas diferentes caíram na mesma ficha).
export default function SepararCliente({ token, a, aoFechar, aoFeito }) {
  const [nome, setNome] = useState(a.cliente_nome || "");
  const [enviando, setEnviando] = useState(false);
  const [erro, setErro] = useState("");
  const valido = nome.trim().length >= 2;

  async function separar() {
    setEnviando(true);
    setErro("");
    try {
      const r = await rpc("admin_agendamento_separar", { p_token: token, p_codigo: a.codigo, p_nome: nome.trim() });
      if (!r.ok) throw new Error(r.erro);
      aoFeito();
      aoFechar();
    } catch (e) {
      setErro(e.message);
      setEnviando(false);
    }
  }

  return (
    <div className="folha-fundo" onClick={aoFechar}>
      <div className="folha" role="dialog" aria-modal="true" aria-labelledby="sp-titulo" onClick={(e) => e.stopPropagation()}>
        <span className="folha-alca" aria-hidden="true" />
        <h2 id="sp-titulo" className="folha-titulo">Separar cliente</h2>
        <p className="pronto-nota">Este horário vira uma cliente nova. Os outros horários continuam com a ficha atual.</p>
        <div className="form form-compacto">
          <input aria-label="Nome da nova cliente" value={nome} onChange={(e) => setNome(e.target.value)} placeholder="Nome da nova cliente" autoFocus />
        </div>
        {erro && <p className="erro" role="alert">{erro}</p>}
        <button type="button" className="botao-ouro" disabled={!valido || enviando} onClick={separar}>
          {enviando ? "Separando…" : "Separar cliente"}
        </button>
        <button type="button" className="link-botao" onClick={aoFechar}>Cancelar</button>
      </div>
    </div>
  );
}
