"use client";

import { useState } from "react";
import { rpc } from "../../lib/supabase";
import { real } from "../../lib/formato";
import { primeiroNome } from "../../lib/agenda";
import { sessaoExpirada } from "../../lib/sessao";

const FORMAS = [
  ["dinheiro", "Dinheiro"],
  ["pix", "Pix"],
  ["credito", "Crédito"],
  ["debito", "Débito"],
  ["outra", "Outra"],
];

// Ao concluir o atendimento: como a cliente pagou e quanto foi recebido agora.
export default function BaixaPagamento({ token, a, aceitas, aoFechar, aoFeito, aoSessao }) {
  const lista = FORMAS.filter(([k]) => !aceitas || aceitas.includes(k));
  const restante = Math.max(0, Number(a.valor || 0) - (a.status === "confirmado" ? Number(a.sinal || 0) : 0));
  const [forma, setForma] = useState("");
  const [valor, setValor] = useState(String(restante.toFixed(2)).replace(".", ","));
  const [erro, setErro] = useState("");
  const [ocupado, setOcupado] = useState(false);

  async function concluir() {
    const v = Number(String(valor).replace(",", "."));
    if (!forma) return setErro("Escolha como a cliente pagou.");
    if (!Number.isFinite(v) || v < 0) return setErro("Informe o valor recebido.");
    setOcupado(true);
    setErro("");
    try {
      const r = await rpc("admin_baixar", { p_token: token, p_codigo: a.codigo, p_forma: forma, p_valor: v });
      if (!r.ok) setErro(r.erro);
      else aoFeito();
    } catch (e) {
      sessaoExpirada(e) ? aoSessao() : setErro("Sem conexão. Tente de novo.");
    }
    setOcupado(false);
  }

  return (
    <div className="folha-fundo" onClick={aoFechar}>
      <div className="folha" role="dialog" aria-modal="true" aria-labelledby="bx-titulo" onClick={(e) => e.stopPropagation()}>
        <span className="folha-alca" aria-hidden="true" />
        <h2 id="bx-titulo" className="folha-titulo">Como {primeiroNome(a.cliente_nome)} pagou?</h2>
        <p className="pronto-nota">{a.servico_nome} · total {real(a.valor)}{Number(a.sinal) > 0 && a.status === "confirmado" ? ` · sinal ${real(a.sinal)}` : ""}</p>
        <div className="ordenar" role="radiogroup" aria-label="Forma de pagamento">
          {lista.map(([k, nome]) => (
            <button key={k} type="button" role="radio" aria-checked={forma === k} aria-pressed={forma === k} onClick={() => setForma(k)}>{nome}</button>
          ))}
        </div>
        <div className="form form-compacto">
          <label htmlFor="bx-valor">Valor recebido agora (R$)</label>
          <input id="bx-valor" inputMode="decimal" value={valor} onChange={(e) => setValor(e.target.value.replace(/[^\d,.]/g, ""))} />
        </div>
        {erro && <p className="erro" role="alert">{erro}</p>}
        <button type="button" className="botao-ouro" disabled={ocupado} onClick={concluir}>{ocupado ? "Concluindo…" : "Concluir atendimento"}</button>
      </div>
    </div>
  );
}
