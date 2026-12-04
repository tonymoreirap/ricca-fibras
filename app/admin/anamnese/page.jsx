"use client";

import { useCallback, useEffect, useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { rpc } from "../../../lib/supabase";
import MenuApp from "../../../components/MenuApp";
import { lerSessao, limparSessao, sessaoExpirada } from "../../../lib/sessao";

export default function AnamneseAdmin() {
  const router = useRouter();
  const [token, setToken] = useState(null);
  const [m, setM] = useState(null);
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
    rpc("admin_anamnese", { p_token: s.token })
      .then((x) => (x.ok ? setM({ perguntas: x.modelo.perguntas, termo: x.modelo.termo }) : setErro(x.erro)))
      .catch((e) => (sessaoExpirada(e) ? sair() : setErro("Esse recurso ainda não está liberado para o seu salão.")));
  }, [router, sair]);

  useEffect(() => {
    if (!aviso) return;
    const t = setTimeout(() => setAviso(""), 3200);
    return () => clearTimeout(t);
  }, [aviso]);

  if (!m) {
    return (
      <div className="app app-admin">
        <main className="tela"><p className="bloco-vazio">{erro || "Carregando…"}</p></main>
      </div>
    );
  }

  const muda = (i, campo, v) => setM((x) => ({ ...x, perguntas: x.perguntas.map((q, j) => (j === i ? { ...q, [campo]: v } : q)) }));
  const tira = (i) => setM((x) => ({ ...x, perguntas: x.perguntas.filter((_, j) => j !== i) }));
  const sobe = (i) => setM((x) => {
    if (i === 0) return x;
    const p = [...x.perguntas];
    [p[i - 1], p[i]] = [p[i], p[i - 1]];
    return { ...x, perguntas: p };
  });

  async function salvar() {
    setSalvando(true);
    setErro("");
    setAviso("");
    try {
      const r = await rpc("admin_anamnese_salvar", { p_token: token, p: m });
      if (!r.ok) throw new Error(r.erro);
      setAviso("Salvo. As clientes assinam o termo novo no próximo acesso.");
    } catch (e) {
      if (sessaoExpirada(e)) return sair();
      setErro(e.message || "Não consegui salvar. Tente de novo.");
    }
    setSalvando(false);
  }

  return (
    <div className="app app-admin app-meu-salao">
      <header className="adm-topo">
        <div>
          <p className="c-saudacao">Painel</p>
          <h1>Ficha e termo</h1>
        </div>
        <Link href="/admin" className="barra-link">Voltar</Link>
      </header>

      <main className="tela">
        <section className="ms-bloco vidro">
          <h2>Perguntas da ficha</h2>
          <p className="ms-texto">A cliente responde uma vez, no app. Você vê as respostas na página dela. Já vem com perguntas prontas para unhas: ajuste como quiser.</p>
          {m.perguntas.map((q, i) => (
            <div key={i} className="form form-compacto">
              <label htmlFor={`q-${i}`}>Pergunta {i + 1}</label>
              <input id={`q-${i}`} maxLength={200} value={q.texto} onChange={(e) => muda(i, "texto", e.target.value)} />
              <div className="ordenar" role="radiogroup" aria-label={`Tipo da pergunta ${i + 1}`}>
                <button type="button" role="radio" aria-checked={q.tipo === "sim_nao"} aria-pressed={q.tipo === "sim_nao"} onClick={() => muda(i, "tipo", "sim_nao")}>Sim ou não</button>
                <button type="button" role="radio" aria-checked={q.tipo !== "sim_nao"} aria-pressed={q.tipo !== "sim_nao"} onClick={() => muda(i, "tipo", "texto")}>Texto livre</button>
              </div>
              <div className="avisos-botoes">
                {i > 0 && <button type="button" className="acao" onClick={() => sobe(i)}>Subir</button>}
                <button type="button" className="acao" onClick={() => tira(i)}>Remover</button>
              </div>
            </div>
          ))}
          {m.perguntas.length < 30 && (
            <button type="button" className="botao-linha" onClick={() => setM((x) => ({ ...x, perguntas: [...x.perguntas, { texto: "", tipo: "sim_nao" }] }))}>Adicionar pergunta</button>
          )}
        </section>

        <section className="ms-bloco vidro">
          <h2>Termo de consentimento</h2>
          <p className="ms-texto">É o texto que a cliente lê e assina com o nome. Peça para um advogado conferir o texto antes de usar.</p>
          <div className="form form-compacto">
            <label htmlFor="termo">Texto do termo</label>
            <textarea id="termo" rows={8} maxLength={4000} value={m.termo} onChange={(e) => setM((x) => ({ ...x, termo: e.target.value }))} />
          </div>
        </section>

        {erro && <p className="erro" role="alert">{erro}</p>}
        <div className="ms-salvar">
          <button type="button" className="botao-ouro" disabled={salvando} onClick={salvar}>{salvando ? "Salvando…" : "Salvar ficha e termo"}</button>
        </div>
      </main>

      <MenuApp quem={{ tipo: "admin" }} />
      {aviso && <div className="toast" role="status">{aviso}</div>}
    </div>
  );
}
