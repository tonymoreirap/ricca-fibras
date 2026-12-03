"use client";

import { useCallback, useEffect, useState } from "react";
import { rpc } from "../../lib/supabase";
import { dataLonga } from "../../lib/formato";
import { primeiroNome } from "../../lib/agenda";
import { whatsCliente } from "../../lib/mensagens";
import { useSalao } from "../Empresa";
import { IconeConversa } from "../Icones";

const instante = (iso) => new Date(`${iso}T12:00:00-03:00`);

// Quem espera vaga. Abriu horário: a dona chama pelo WhatsApp com um toque.
export default function FilaDoSalao({ token }) {
  const salao = useSalao();
  const [lista, setLista] = useState([]);

  const carregar = useCallback(() => {
    rpc("admin_fila", { p_token: token }).then((r) => setLista(Array.isArray(r) ? r : [])).catch(() => setLista([]));
  }, [token]);
  useEffect(() => { carregar(); }, [carregar]);

  async function remover(id) {
    setLista((l) => l.filter((x) => x.id !== id));
    await rpc("admin_fila_remover", { p_token: token, p_id: id }).catch(() => {});
  }

  if (!lista.length) return null;
  const msg = (f) => `Oi, ${primeiroNome(f.nome)}! Abriu um horário de ${f.servico_nome} em ${dataLonga(instante(f.dia))} no ${salao?.nome || "salão"}. Quer pegar? Você estava na fila de espera.`;
  return (
    <section className="td-premium-card fila-salao" aria-label="Fila de espera">
      <h2>Fila de espera</h2>
      <ul>
        {lista.map((f) => (
          <li key={f.id} className={f.status === "avisada" ? "fila-aberta" : ""}>
            <div>
              <strong>{f.nome}</strong>
              <small>{f.servico_nome} · {dataLonga(instante(f.dia))}{f.status === "avisada" ? " · abriu horário" : ""}</small>
            </div>
            <div className="fila-acoes">
              {f.celular && (
                <a className="botao-linha" href={whatsCliente(f.celular, msg(f))} target="_blank" rel="noopener">
                  <IconeConversa stroke="currentColor" /> Chamar
                </a>
              )}
              <button type="button" className="botao-linha" onClick={() => remover(f.id)} aria-label={`Tirar ${f.nome} da fila`}>Tirar</button>
            </div>
          </li>
        ))}
      </ul>
    </section>
  );
}
