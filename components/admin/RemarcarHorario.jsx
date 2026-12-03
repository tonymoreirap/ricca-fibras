"use client";

import { useEffect, useMemo, useState } from "react";
import { rpc } from "../../lib/supabase";
import { hora, hojeISO, somaDias, dataLonga, instante, FUSO } from "../../lib/formato";
import { blocosEquipe, ocupadosDaEquipe, primeiroNome } from "../../lib/agenda";
import { whatsCliente } from "../../lib/mensagens";
import { useSalao } from "../Empresa";
import { IconeConversa } from "../Icones";

const DIAS = 21;
const curto = (iso) =>
  instante(iso, 12).toLocaleDateString("pt-BR", { timeZone: FUSO, weekday: "short", day: "2-digit" }).replace(".", "");

// Remarcar sem sair da agenda: escolhe o dia, escolhe o horário, avisa a cliente.
export default function RemarcarHorario({ token, a, equipe = [], aoFechar, aoFeito }) {
  const salao = useSalao();
  const hoje = useMemo(() => hojeISO(), []);
  const [ocupados, setOcupados] = useState(null);
  const [dia, setDia] = useState(hoje);
  const [inicio, setInicio] = useState(null);
  const [erro, setErro] = useState("");
  const [enviando, setEnviando] = useState(false);
  const [feito, setFeito] = useState(null);
  const [horaLivre, setHoraLivre] = useState("");

  const duracao = Math.round((new Date(a.fim) - new Date(a.inicio)) / 60000);
  const ini0 = new Date(a.inicio).getTime();
  const fim0 = new Date(a.fim).getTime();
  const ids = a.profissional_id ? [a.profissional_id] : equipe.map((q) => q.id);

  useEffect(() => {
    let vivo = true;
    ocupadosDaEquipe(rpc, hoje, somaDias(hoje, DIAS + 1))
      .then((l) => vivo && setOcupados(l))
      .catch(() => vivo && setErro("Não foi possível consultar os horários. Verifique a internet."));
    return () => { vivo = false; };
  }, [hoje]);

  // o próprio horário não conta como ocupado (dá para andar 30 min no mesmo dia)
  const livres = useMemo(() => {
    if (!ocupados) return [];
    const outros = ocupados.filter(([i, f]) => !(i === ini0 && f === fim0));
    return blocosEquipe(salao, dia, duracao, outros, ids, 0).filter((v) => v.livre && v.ini !== ini0);
  }, [ocupados, dia, salao, duracao, ini0, fim0, ids.join(",")]);

  const horaDigitada = (v) => {
    setHoraLivre(v);
    if (!/^\d{2}:\d{2}$/.test(v)) { setInicio(null); return; }
    const [h, m] = v.split(":").map(Number);
    setInicio(instante(dia, 0).getTime() + (h * 60 + m) * 60000);
  };
  const duracaoTxt = duracao >= 60 ? `${Math.floor(duracao / 60)}h${duracao % 60 ? String(duracao % 60).padStart(2, "0") : ""}` : `${duracao} min`;

  async function remarcar() {
    setEnviando(true);
    setErro("");
    try {
      const r = await rpc("admin_remarcar", { p_token: token, p_codigo: a.codigo, p_inicio: new Date(inicio).toISOString(), p_profissional: a.profissional_id || null });
      if (!r.ok) throw new Error(r.erro);
      setFeito(r.agendamento);
      aoFeito?.();
    } catch (e) {
      setErro(e.message || "Não foi possível remarcar.");
    }
    setEnviando(false);
  }

  const msg = (n) => `Oi, ${primeiroNome(a.cliente_nome)}! Seu horário de ${a.servico_nome} foi remarcado para ${dataLonga(n.inicio)}, às ${hora(n.inicio)}. Qualquer dúvida é só me chamar.`;

  return (
    <div className="folha-fundo" onClick={aoFechar}>
      <div className="folha folha-alta" role="dialog" aria-modal="true" aria-labelledby="rm-titulo" onClick={(e) => e.stopPropagation()}>
        <span className="folha-alca" aria-hidden="true" />
        {feito ? (
          <div className="pronto entra">
            <span className="reservado-icone" aria-hidden="true">✓</span>
            <h2 id="rm-titulo" className="folha-titulo">Horário remarcado</h2>
            <p className="pronto-sub">{a.cliente_nome}</p>
            <p className="pronto-nota">{dataLonga(feito.inicio)} · {hora(feito.inicio)} às {hora(feito.fim)}</p>
            {!a.demo && (
              <a className="botao-ouro" href={whatsCliente(a.cliente_celular, msg(feito))} target="_blank" rel="noopener">
                <IconeConversa stroke="currentColor" /> Avisar {primeiroNome(a.cliente_nome)} no WhatsApp
              </a>
            )}
            <button type="button" className="folha-fechar" onClick={aoFechar}>Fechar</button>
          </div>
        ) : (
          <>
            <h2 id="rm-titulo" className="folha-titulo">Remarcar horário</h2>
            <p className="pronto-sub">{a.cliente_nome} · {a.servico_nome}</p>
            <p className="pronto-nota">Agora: {dataLonga(a.inicio)} · {hora(a.inicio)}</p>
            <div className="rm-dias" role="radiogroup" aria-label="Dia">
              {Array.from({ length: DIAS }, (_, i) => somaDias(hoje, i)).map((d) => (
                <button key={d} type="button" role="radio" aria-checked={dia === d} className={dia === d ? "ativo" : ""} onClick={() => { setDia(d); setInicio(null); setHoraLivre(""); }}>
                  {curto(d)}
                </button>
              ))}
            </div>
            {ocupados === null && !erro && <p className="bloco-vazio">Procurando horários…</p>}
            {ocupados && !livres.length && <p className="bloco-vazio">Nenhum horário livre neste dia.</p>}
            <div className="vagas">
              {livres.map((v) => (
                <button key={v.ini} type="button" className={`vaga ${inicio === v.ini ? "ativa" : ""}`} onClick={() => { setInicio(v.ini); setHoraLivre(""); }}>
                  <strong>{hora(v.ini)}</strong>
                  <small>até {hora(v.fim)}</small>
                </button>
              ))}
            </div>
            <div className="rm-livre">
              <label htmlFor="rm-hora">Ou escolha o horário que quiser</label>
              <input id="rm-hora" type="time" step="300" value={horaLivre} onChange={(e) => horaDigitada(e.target.value)} />
              <small>{horaLivre && inicio ? `Fica das ${hora(inicio)} às ${hora(inicio + duracao * 60000)} (${duracaoTxt}).` : `O atendimento dura ${duracaoTxt}; o fim é calculado sozinho.`}</small>
            </div>
            {erro && <p className="erro">{erro}</p>}
            <button type="button" className="botao-ouro" disabled={!inicio || enviando} onClick={remarcar}>
              {enviando ? "Remarcando…" : inicio ? `Remarcar para ${hora(inicio)}` : "Escolha um horário"}
            </button>
            <button type="button" className="folha-fechar" onClick={aoFechar}>Cancelar</button>
          </>
        )}
      </div>
    </div>
  );
}
