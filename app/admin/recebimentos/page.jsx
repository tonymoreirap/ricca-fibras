"use client";

import { useCallback, useEffect, useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { rpc } from "../../../lib/supabase";
import { lerSessao, limparSessao, sessaoExpirada } from "../../../lib/sessao";
import { useSalao } from "../../../components/Empresa";
import MenuApp from "../../../components/MenuApp";
import Interruptor from "../../../components/admin/Interruptor";
import InlinePicker from "../../../components/comercial/InlinePicker";
import TutoriaisRecebimento from "../../../components/admin/TutoriaisRecebimento";

export const FORMAS = [
  ["dinheiro", "Dinheiro"],
  ["pix", "Pix na hora"],
  ["credito", "Cartão de crédito"],
  ["debito", "Cartão de débito"],
  ["outra", "Outra forma"],
];
const MAQUININHAS = ["", "Mercado Pago", "InfinitePay", "Nubank", "Stone", "Cielo", "PagBank", "Outra"];

export default function Recebimentos() {
  const salao = useSalao();
  const router = useRouter();
  const [token, setToken] = useState(null);
  const [r, setR] = useState(null);
  const [erro, setErro] = useState("");
  const [aviso, setAviso] = useState("");
  const [salvando, setSalvando] = useState(false);
  const [testando, setTestando] = useState(false);
  const [teste, setTeste] = useState(null);
  const [temChave, setTemChave] = useState(false);
  const [chave, setChave] = useState("");
  const [tirarChave, setTirarChave] = useState(false);
  const [liberado, setLiberado] = useState(true);

  const sair = useCallback(() => {
    limparSessao("admin");
    router.replace("/admin/entrar");
  }, [router]);

  useEffect(() => {
    const s = lerSessao("admin");
    if (!s?.token) return router.replace("/admin/entrar");
    setToken(s.token);
    rpc("admin_recebimentos", { p_token: s.token })
      .then((x) => { if (x.ok) { setR(x.recebimentos); setTemChave(Boolean(x.tem_chave)); setLiberado(Boolean(x.pagamento_online)); } else setErro(x.erro); })
      .catch((e) => (sessaoExpirada(e) ? sair() : setErro("Sem conexão. Tente de novo.")));
  }, [router, sair]);

  useEffect(() => {
    if (!aviso) return;
    const t = setTimeout(() => setAviso(""), 3200);
    return () => clearTimeout(t);
  }, [aviso]);

  async function testar() {
    setTestando(true);
    setTeste(null);
    try {
      setTeste(await rpc("admin_infinitepay_testar", { p_token: token, p_handle: r.infinitepay_handle || "" }));
    } catch (e) {
      sessaoExpirada(e) ? sair() : setTeste({ ok: false, erro: "Sem conexão. Tente de novo." });
    }
    setTestando(false);
  }

  async function salvar() {
    setSalvando(true);
    try {
      const x = await rpc("admin_recebimentos_salvar", { p_token: token, p: { ...r, infinitepay_chave: chave.trim(), remover_chave: tirarChave } });
      setAviso(x.ok ? "Recebimentos salvos." : x.erro);
      if (x.ok) { if (chave.trim()) setTemChave(true); if (tirarChave) setTemChave(false); setChave(""); setTirarChave(false); }
    } catch (e) {
      sessaoExpirada(e) ? sair() : setAviso("Sem conexão. Tente de novo.");
    }
    setSalvando(false);
  }

  if (!r) {
    return (
      <div className="app app-admin">
        <main className="tela"><p className="bloco-vazio">{erro || "Carregando…"}</p></main>
      </div>
    );
  }

  const marca = (k, on) => setR((x) => ({ ...x, formas: on ? [...new Set([...x.formas, k])] : x.formas.filter((f) => f !== k) }));
  const chavePix = salao.pix?.exibicao || salao.pix?.chave;

  return (
    <div className="app app-admin app-meu-salao">
      <header className="adm-topo">
        <div>
          <p className="c-saudacao">Painel</p>
          <h1>Recebimentos</h1>
        </div>
        <Link href="/admin" className="barra-link">Voltar</Link>
      </header>

      <main className="tela">
        <section className="ms-bloco vidro">
          <h2>Sinal do agendamento</h2>
          <p className="ms-texto">Escolha como a cliente paga o sinal para reservar o horário.</p>
          <div className="ordenar rec-escolha" role="radiogroup" aria-label="Como receber o sinal">
            <button type="button" role="radio" aria-checked={r.sinal === "manual"} aria-pressed={r.sinal === "manual"} onClick={() => setR((x) => ({ ...x, sinal: "manual" }))}>Pix na minha chave</button>
            <button type="button" role="radio" aria-checked={r.sinal === "infinitepay"} aria-pressed={r.sinal === "infinitepay"} disabled={!liberado} onClick={() => setR((x) => ({ ...x, sinal: "infinitepay" }))}>InfinitePay{liberado ? "" : " (em breve)"}</button>
            <button type="button" role="radio" aria-checked="false" disabled title="Em breve">Mercado Pago (em breve)</button>
          </div>
          {r.sinal === "manual" ? (
            <p className="rec-chave">
              A cliente paga na sua chave e você confere no banco antes de confirmar.{" "}
              {chavePix ? <>Chave atual: <strong>{chavePix}</strong></> : <>Você ainda não informou a chave Pix.</>}{" "}
              <Link href="/admin/salao" className="acao">{chavePix ? "Trocar chave" : "Informar chave"}</Link>
            </p>
          ) : (
            <div className="form form-compacto">
              <p className="rec-chave">A cliente paga por Pix (sem taxa) ou cartão e o horário é confirmado sozinho, na hora. O dinheiro cai direto na sua conta InfinitePay.</p>
              <label htmlFor="rec-handle">Sua InfiniteTag (sem o $)</label>
              <input id="rec-handle" autoCapitalize="none" autoCorrect="off" maxLength={40} value={r.infinitepay_handle || ""} onChange={(e) => setR((x) => ({ ...x, infinitepay_handle: e.target.value.replace(/[^A-Za-z0-9_.$-]/g, "") }))} placeholder="Ex.: minhaloja" />
              <small className="ms-dica">Está no app da InfinitePay, no seu perfil. Veja o passo a passo abaixo.</small>
              <label htmlFor="rec-chave-api">Chave de API (opcional)</label>
              {temChave && !tirarChave ? (
                <p className="rec-chave">Chave salva. O checkout não pede endereço à cliente. <button type="button" className="acao" onClick={() => setTirarChave(true)}>Remover chave</button></p>
              ) : (
                <>
                  <input id="rec-chave-api" type="password" autoComplete="off" autoCapitalize="none" autoCorrect="off" maxLength={220} value={chave} onChange={(e) => setChave(e.target.value.replace(/\s/g, ""))} placeholder="inchk_…" />
                  <small className="ms-dica">Deixa o pagamento mais curto: a cliente não precisa informar endereço. Veja como criar no passo a passo abaixo. Ela só é guardada no servidor e nunca aparece de volta aqui.</small>
                  {tirarChave && <p className="rec-chave">A chave será removida ao salvar. <button type="button" className="acao" onClick={() => setTirarChave(false)}>Desfazer</button></p>}
                </>
              )}
              <button type="button" className="botao-linha" disabled={testando} onClick={testar}>{testando ? "Testando…" : "Testar conexão"}</button>
              {teste && (teste.ok
                ? <p className="rec-chave">Conexão ok. <a className="acao" href={teste.url} target="_blank" rel="noopener noreferrer">Abrir o link de teste (R$ 1,00)</a> Você não precisa pagar.</p>
                : <p className="erro" role="alert">{teste.erro}</p>)}
            </div>
          )}
        </section>

        <section className="ms-bloco vidro">
          <h2>Como você recebe no atendimento</h2>
          <p className="ms-texto">Marque o que você aceita. Ao concluir um atendimento, você escolhe entre essas opções como a cliente pagou.</p>
          {FORMAS.map(([k, nome]) => (
            <Interruptor key={k} rotulo={nome} ligado={r.formas.includes(k)} aoMudar={(on) => marca(k, on)} />
          ))}
          <InlinePicker label="Maquininha de cartão" value={r.maquininha} options={MAQUININHAS.map((m) => ({ value: m, label: m || "Não uso / prefiro não dizer" }))} onChange={(v) => setR((x) => ({ ...x, maquininha: v }))} />
        </section>

        <section className="ms-bloco vidro">
          <h2>Passo a passo</h2>
          <p className="ms-texto">O que preparar em cada banco para confirmar o sinal sozinho:</p>
          <TutoriaisRecebimento />
        </section>

        <div className="ms-salvar">
          <button type="button" className="botao-ouro" disabled={salvando} onClick={salvar}>{salvando ? "Salvando…" : "Salvar recebimentos"}</button>
        </div>
      </main>

      <MenuApp quem={{ tipo: "admin" }} />
      {aviso && <div className="toast" role="status">{aviso}</div>}
    </div>
  );
}
