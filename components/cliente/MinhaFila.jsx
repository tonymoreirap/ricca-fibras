"use client";

import Link from "next/link";
import { useCallback, useEffect, useState } from "react";
import { rpc } from "../../lib/supabase";
import { dataLonga } from "../../lib/formato";

const instante = (iso) => new Date(`${iso}T12:00:00-03:00`);

// Fila de espera da cliente. Some se ela não está em nenhuma (ou se o recurso ainda não existe no banco).
export default function MinhaFila({ token }) {
  const [lista, setLista] = useState([]);

  const carregar = useCallback(() => {
    rpc("cliente_fila", { p_token: token }).then((r) => setLista(Array.isArray(r) ? r : [])).catch(() => setLista([]));
  }, [token]);
  useEffect(() => { carregar(); }, [carregar]);

  async function sair(id) {
    setLista((l) => l.filter((x) => x.id !== id));
    await rpc("cliente_fila_sair", { p_token: token, p_id: id }).catch(() => {});
  }

  if (!lista.length) return null;
  return (
    <section className="fila vidro entra" aria-labelledby="fila-cli-titulo">
      <h2 id="fila-cli-titulo">Fila de espera</h2>
      <ul>
        {lista.map((f) => (
          <li key={f.id} className={f.status === "avisada" ? "fila-aberta" : ""}>
            <div>
              <strong>{f.servico_nome}</strong>
              <small>{dataLonga(instante(f.dia))}</small>
              <span className={`chip ${f.status === "avisada" ? "chip-ok" : ""}`}>{f.status === "avisada" ? "Abriu um horário!" : "Esperando"}</span>
            </div>
            <div className="fila-acoes">
              {f.status === "avisada" && <Link className="botao-ouro" href={`/agendar?servico=${encodeURIComponent(f.servico)}&dia=${f.dia}`}>Pegar horário</Link>}
              <button type="button" className="botao-linha" onClick={() => sair(f.id)}>Sair da fila</button>
            </div>
          </li>
        ))}
      </ul>
    </section>
  );
}
