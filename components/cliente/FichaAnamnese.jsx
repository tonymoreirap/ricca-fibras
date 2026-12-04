"use client";

import { useEffect, useState } from "react";
import { rpc } from "../../lib/supabase";
import Interruptor from "../admin/Interruptor";

// Ficha de anamnese + termo, preenchida e assinada pela cliente
export default function FichaAnamnese({ token }) {
  const [d, setD] = useState(null);
  const [aberta, setAberta] = useState(false);
  const [resp, setResp] = useState({});
  const [aceite, setAceite] = useState(false);
  const [assinatura, setAssinatura] = useState("");
  const [erro, setErro] = useState("");
  const [salvando, setSalvando] = useState(false);

  const carrega = () =>
    rpc("cliente_anamnese", { p_token: token })
      .then((x) => {
        if (!x?.ok || !x.ativo) return setD(false);
        setD(x);
        setResp(x.ficha?.respostas || {});
      })
      .catch(() => setD(false));
  useEffect(() => { if (token) carrega(); }, [token]); // eslint-disable-line react-hooks/exhaustive-deps

  if (!token || !d) return null;
  const pronta = d.ficha?.atualizada;

  async function enviar() {
    setSalvando(true);
    setErro("");
    try {
      const r = await rpc("cliente_anamnese_salvar", { p_token: token, p: { respostas: resp, aceite, assinatura } });
      if (!r.ok) throw new Error(r.erro);
      setAberta(false);
      setAceite(false);
      await carrega();
    } catch (e) {
      setErro(e.message || "Não consegui salvar. Tente de novo.");
    }
    setSalvando(false);
  }

  if (!aberta) {
    return (
      <div className="aviso-demo convite-avisos">
        <p>
          <strong>{pronta ? "Sua ficha está em dia." : d.ficha ? "O termo mudou. Assine de novo." : "Preencha sua ficha de saúde."}</strong>{" "}
          {pronta ? "Você pode revisar quando quiser." : "Leva um minuto e a profissional já te atende sabendo de tudo."}
        </p>
        <div className="avisos-botoes">
          <button type="button" className={pronta ? "acao" : "botao-ouro"} onClick={() => setAberta(true)}>{pronta ? "Rever ficha" : "Preencher ficha"}</button>
        </div>
      </div>
    );
  }

  return (
    <section className="ms-bloco vidro" aria-label="Ficha de saúde">
      <h2>Ficha de saúde</h2>
      <div className="form form-compacto">
        {d.modelo.perguntas.map((q) => (
          <div key={q.id}>
            <label htmlFor={`fq-${q.id}`}>{q.texto}</label>
            {q.tipo === "sim_nao" ? (
              <div className="ordenar" role="radiogroup" aria-label={q.texto}>
                {[["sim", "Sim"], ["nao", "Não"]].map(([v, rot]) => (
                  <button key={v} type="button" role="radio" aria-checked={resp[q.id] === v} aria-pressed={resp[q.id] === v} onClick={() => setResp((x) => ({ ...x, [q.id]: v }))}>{rot}</button>
                ))}
              </div>
            ) : (
              <input id={`fq-${q.id}`} maxLength={500} value={resp[q.id] || ""} onChange={(e) => setResp((x) => ({ ...x, [q.id]: e.target.value }))} />
            )}
          </div>
        ))}
        {d.modelo.termo && <p className="ms-texto" style={{ whiteSpace: "pre-wrap" }}>{d.modelo.termo}</p>}
        <Interruptor ligado={aceite} aoMudar={setAceite} rotulo="Li e concordo com o termo" />
        <label htmlFor="fq-ass">Digite seu nome completo para assinar</label>
        <input id="fq-ass" autoComplete="name" maxLength={120} value={assinatura} onChange={(e) => setAssinatura(e.target.value)} />
      </div>
      {erro && <p className="erro" role="alert">{erro}</p>}
      <button type="button" className="botao-ouro" disabled={salvando} onClick={enviar}>{salvando ? "Salvando…" : "Assinar e salvar"}</button>
      <button type="button" className="folha-fechar" onClick={() => setAberta(false)}>Fechar</button>
    </section>
  );
}
