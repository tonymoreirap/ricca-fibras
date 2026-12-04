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

  const sair = useCallback(() => {
    limparSessao("admin");
    router.replace("/admin/entrar");
  }, [router]);

  useEffect(() => {
    const s = lerSessao("admin");
    if (!s?.token) return router.replace("/admin/entrar");
    setToken(s.token);
    rpc("admin_recebimentos", { p_token: s.token })
      .then((x) => (x.ok ? setR(x.recebimentos) : setErro(x.erro)))
      .catch((e) => (sessaoExpirada(e) ? sair() : setErro("Sem conexão. Tente de novo.")));
  }, [router, sair]);

  useEffect(() => {
    if (!aviso) return;
    const t = setTimeout(() => setAviso(""), 3200);
    return () => clearTimeout(t);
  }, [aviso]);

  async function salvar() {
    setSalvando(true);
    try {
      const x = await rpc("admin_recebimentos_salvar", { p_token: token, p: r });
      setAviso(x.ok ? "Recebimentos salvos." : x.erro);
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
  const chave = salao.pix?.exibicao || salao.pix?.chave;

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
          <p className="ms-texto">Hoje a cliente paga o sinal por Pix na sua chave e você confere no banco antes de confirmar o horário.</p>
          <p className="rec-chave">
            {chave ? <>Chave Pix atual: <strong>{chave}</strong></> : <>Você ainda não informou a chave Pix.</>}{" "}
            <Link href="/admin/salao" className="acao">{chave ? "Trocar chave" : "Informar chave"}</Link>
          </p>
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
          <h2>Receber o sinal sozinho (em breve)</h2>
          <p className="ms-texto">Em breve o Pix do sinal poderá ser confirmado sem você conferir o banco. Veja desde já o que preparar em cada banco:</p>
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
