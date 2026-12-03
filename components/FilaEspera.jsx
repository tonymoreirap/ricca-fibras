"use client";

import Link from "next/link";
import { useState } from "react";
import { rpc } from "../lib/supabase";
import { dataLonga } from "../lib/formato";

// Dia lotado: a cliente pede aviso se abrir um horário.
export default function FilaEspera({ servico, dia, sessao, instante, aoFechar }) {
  const [enviando, setEnviando] = useState(false);
  const [feito, setFeito] = useState(false);
  const [erro, setErro] = useState("");

  async function entrar() {
    setEnviando(true);
    setErro("");
    try {
      const r = await rpc("cliente_fila_entrar", { p_token: sessao.token, p_servico: servico.codigo, p_dia: dia });
      if (r?.ok === false) setErro(r.erro || "Não foi possível entrar na fila.");
      else setFeito(true);
    } catch (e) {
      setErro(e.message || "Não foi possível entrar na fila. Verifique a internet.");
    }
    setEnviando(false);
  }

  return (
    <div className="folha-fundo" onClick={aoFechar}>
      <div className="folha" role="dialog" aria-modal="true" aria-labelledby="fila-titulo" onClick={(e) => e.stopPropagation()}>
        <span className="folha-alca" aria-hidden="true" />
        {feito ? (
          <div className="pronto">
            <h2 id="fila-titulo" className="folha-titulo">Você está na fila</h2>
            <p className="pronto-sub">{servico.nome} · {dataLonga(instante)}</p>
            <p className="pronto-nota">Se alguém cancelar, o horário aparece na sua tela inicial e você pega primeiro. Veja em Minha área.</p>
            <Link className="botao-ouro" href="/cliente">Ver minha fila</Link>
            <button type="button" className="folha-fechar" onClick={aoFechar}>Fechar</button>
          </div>
        ) : (
          <>
            <h2 id="fila-titulo" className="folha-titulo">Esse dia está lotado</h2>
            <p className="pronto-sub">{servico.nome} · {dataLonga(instante)}</p>
            <p className="pronto-nota">Entre na fila de espera. Se um horário abrir, avisamos o salão e mostramos para você em primeiro lugar.</p>
            {erro && <p className="erro">{erro}</p>}
            {sessao?.token ? (
              <button type="button" className="botao-ouro" disabled={enviando} onClick={entrar}>
                {enviando ? "Entrando na fila…" : "Avise-me se abrir horário"}
              </button>
            ) : (
              <Link className="botao-ouro" href="/entrar?perfil=cliente&volta=/agendar">Entrar para usar a fila</Link>
            )}
            <button type="button" className="folha-fechar" onClick={aoFechar}>Escolher outro dia</button>
          </>
        )}
      </div>
    </div>
  );
}
