"use client";

import { useCallback, useEffect, useMemo, useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { rpc } from "../../../lib/supabase";
import { lerSessao, limparSessao, sessaoExpirada } from "../../../lib/sessao";
import { TIPOS_IMPORTACAO, lerArquivo, acharCabecalho, mapearColunas, organizar, problemas, modeloCSV } from "../../../lib/importar";

const LOTE = 300;
const dataHora = (d) => new Date(d).toLocaleString("pt-BR", { timeZone: "America/Fortaleza", day: "2-digit", month: "2-digit", year: "2-digit", hour: "2-digit", minute: "2-digit" });
const mostra = (v) => {
  if (v == null || v === "") return "—";
  const m = String(v).match(/^(\d{4})-(\d{2})-(\d{2})$/);
  return m ? (m[1] === "1904" ? `${m[3]}/${m[2]}` : `${m[3]}/${m[2]}/${m[1]}`) : String(v);
};

export default function Importar() {
  const router = useRouter();
  const [token, setToken] = useState(null);
  const [empresas, setEmpresas] = useState([]);
  const [empresa, setEmpresa] = useState("");
  const [resumo, setResumo] = useState(null);
  const [tipo, setTipo] = useState("clientes");
  const [arquivo, setArquivo] = useState(null);
  const [folhas, setFolhas] = useState(null);
  const [folha, setFolha] = useState(0);
  const [inicio, setInicio] = useState(0);
  const [mapa, setMapa] = useState({});
  const [ddd, setDdd] = useState("85");
  const [erro, setErro] = useState("");
  const [progresso, setProgresso] = useState(null);
  const [resultado, setResultado] = useState(null);
  const [desfazer, setDesfazer] = useState(null);

  const sair = useCallback(() => { limparSessao("admin"); router.replace("/admin/entrar"); }, [router]);

  useEffect(() => {
    const s = lerSessao("admin");
    if (!s?.token) return router.replace("/admin/entrar");
    if (s.papel && s.papel !== "master") return router.replace("/admin");
    setToken(s.token);
    const id = new URLSearchParams(window.location.search).get("empresa") || "";
    rpc("master_empresas", { p_token: s.token })
      .then((l) => {
        setEmpresas(l || []);
        const e = (l || []).find((x) => x.id === id) || (l || [])[0];
        if (e) { setEmpresa(e.id); if (e.whatsapp) setDdd(String(e.whatsapp).replace(/^55/, "").slice(0, 2)); }
      })
      .catch((e) => (sessaoExpirada(e) ? sair() : setErro("Sem conexão. Tente de novo.")));
  }, [router, sair]);

  const carregarResumo = useCallback(() => {
    if (token && empresa) rpc("master_importacoes", { p_token: token, p_empresa: empresa }).then(setResumo).catch(() => {});
  }, [token, empresa]);
  useEffect(() => { carregarResumo(); }, [carregarResumo]);

  const linhas = folhas?.[folha]?.linhas || [];
  const cabecalho = linhas[inicio] || [];
  const objetos = useMemo(() => (folhas ? organizar(tipo, linhas, inicio, mapa, { ddd }) : []), [folhas, tipo, linhas, inicio, mapa, ddd]);
  const comProblema = objetos.filter((o) => problemas(tipo, o).length);
  const def = TIPOS_IMPORTACAO[tipo];
  const faltaObrigatorio = def.campos.filter(([k, , obrig]) => obrig && mapa[k] == null && !(tipo === "agendamentos" && k === "hora" && mapa.data != null));

  function prepararFolha(fs, idx, t = tipo) {
    const ls = fs[idx]?.linhas || [];
    const h = acharCabecalho(ls);
    setInicio(h);
    setMapa(mapearColunas(t, ls[h] || []));
    setResultado(null);
  }

  async function escolherArquivo(f) {
    setErro("");
    setResultado(null);
    if (!f) return;
    try {
      const fs = await lerArquivo(f);
      const cheias = (x) => x.linhas.filter((l) => l?.some((c) => c != null && String(c).trim() !== "")).length;
      if (!fs.length || !fs.some((x) => cheias(x) > 1)) throw new Error("Não encontrei linhas nesse arquivo.");
      const idx = Math.max(0, fs.findIndex((x) => cheias(x) > 1 && x.nome.toLowerCase().includes(def.nome.toLowerCase().slice(0, 5))));
      const fsOk = fs;
      setArquivo(f);
      setFolhas(fsOk);
      setFolha(idx);
      if (/\.vcf$/i.test(f.name)) setTipo("clientes");
      prepararFolha(fsOk, idx, /\.vcf$/i.test(f.name) ? "clientes" : tipo);
    } catch (e) {
      setErro(e.message || "Não consegui ler esse arquivo.");
      setFolhas(null);
    }
  }

  function trocarTipo(t) {
    setTipo(t);
    if (folhas) {
      const ls = folhas[folha]?.linhas || [];
      setMapa(mapearColunas(t, ls[inicio] || []));
    }
    setResultado(null);
  }

  async function enviar(simular) {
    setErro("");
    setResultado(null);
    const total = { novos: 0, atualizados: 0, ignorados: 0, servicos_criados: 0, erros: [], simulacao: simular };
    let lote = null;
    try {
      for (let i = 0; i < objetos.length; i += LOTE) {
        setProgresso({ feito: i, total: objetos.length, simular });
        const r = await rpc("master_importar", {
          p_token: token, p_empresa: empresa, p_tipo: tipo, p_linhas: objetos.slice(i, i + LOTE),
          p_simular: simular, p_lote: lote, p_arquivo: arquivo?.name || null,
        });
        if (!r.ok) throw new Error(r.erro);
        if (!simular) lote = r.lote;
        total.novos += r.novos; total.atualizados += r.atualizados; total.ignorados += r.ignorados;
        total.servicos_criados += r.servicos_criados || 0;
        total.erros.push(...(r.erros || []));
      }
      setResultado(total);
      if (!simular) carregarResumo();
    } catch (e) {
      if (sessaoExpirada(e)) return sair();
      setErro(e.message || "Algo deu errado. Nada foi perdido: tente de novo.");
      if (lote) { setResultado({ ...total, parcial: true }); carregarResumo(); }
    }
    setProgresso(null);
  }

  async function confirmarDesfazer(l) {
    if (desfazer !== l.id) return setDesfazer(l.id);
    setDesfazer(null);
    try {
      const r = await rpc("master_importacao_desfazer", { p_token: token, p_lote: l.id });
      if (!r.ok) throw new Error(r.erro);
      setResultado(null);
      setErro("");
      carregarResumo();
      alertaTexto(`Desfeito: ${r.clientes} clientes, ${r.servicos} serviços e ${r.agendamentos} agendamentos removidos.`);
    } catch (e) {
      setErro(e.message);
    }
  }
  const [aviso, setAviso] = useState("");
  const alertaTexto = (t) => { setAviso(t); setTimeout(() => setAviso(""), 4200); };

  function baixarModelo(t) {
    const blob = new Blob([modeloCSV(t)], { type: "text/csv;charset=utf-8" });
    const a = document.createElement("a");
    a.href = URL.createObjectURL(blob);
    a.download = `modelo-${t}-tons-dellas.csv`;
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 1000);
  }

  const emp = empresas.find((e) => e.id === empresa);

  return (
    <div className="app app-admin">
      <header className="adm-topo">
        <div>
          <p className="c-saudacao">Master</p>
          <h1>Importar dados</h1>
        </div>
        <Link href="/master" className="barra-link">Voltar</Link>
      </header>

      <main className="tela imp">
        <p className="sv-intro">
          Traga clientes, serviços e agendamentos do sistema antigo do salão. Funciona com planilha do Excel (.xlsx), CSV e a lista de
          contatos do celular (.vcf). Antes de gravar, você simula e vê o que vai entrar.
        </p>

        <section className="vidro imp-bloco">
          <label htmlFor="imp-emp" className="imp-rotulo">Salão</label>
          <select id="imp-emp" value={empresa} onChange={(e) => { setEmpresa(e.target.value); setResultado(null); }}>
            {empresas.map((e) => <option key={e.id} value={e.id}>{e.nome}</option>)}
          </select>
          {resumo && (
            <p className="ms-dica">
              Hoje tem {resumo.clientes} clientes, {resumo.servicos} serviços e {resumo.agendamentos} agendamentos
              {resumo.equipe?.length ? ` · equipe: ${resumo.equipe.join(", ")}` : ""}.
            </p>
          )}
        </section>

        <section className="vidro imp-bloco">
          <span className="imp-rotulo">O que vai importar</span>
          <div className="imp-tipos" role="radiogroup" aria-label="Tipo de dado">
            {Object.entries(TIPOS_IMPORTACAO).map(([k, t]) => (
              <button key={k} type="button" role="radio" aria-checked={tipo === k} onClick={() => trocarTipo(k)}>
                <strong>{t.nome}</strong>
                <small>{t.explica}</small>
              </button>
            ))}
          </div>
          <p className="ms-dica">
            Ordem que funciona melhor: serviços, depois clientes, depois agendamentos. Serviços que aparecem nos agendamentos e não existem no app
            são criados escondidos, para a dona revisar.
          </p>
        </section>

        <section className="vidro imp-bloco">
          <span className="imp-rotulo">Arquivo</span>
          <label className="imp-arquivo">
            <input type="file" accept=".xlsx,.xlsm,.csv,.txt,.vcf,.xls" onChange={(e) => escolherArquivo(e.target.files?.[0])} />
            <span>{arquivo ? arquivo.name : "Escolher arquivo"}</span>
            <small>{arquivo ? "Toque para trocar" : "Excel, CSV ou contatos (.vcf)"}</small>
          </label>
          <div className="imp-modelos">
            <span>Sem exportação no sistema antigo? Mande a planilha modelo para a dona preencher:</span>
            {Object.entries(TIPOS_IMPORTACAO).map(([k, t]) => (
              <button key={k} type="button" className="link-botao" onClick={() => baixarModelo(k)}>Modelo de {t.nome.toLowerCase()}</button>
            ))}
          </div>
          {folhas && folhas.length > 1 && (
            <>
              <label htmlFor="imp-folha" className="imp-rotulo">Aba da planilha</label>
              <select id="imp-folha" value={folha} onChange={(e) => { const i = +e.target.value; setFolha(i); prepararFolha(folhas, i); }}>
                {folhas.map((f, i) => <option key={i} value={i}>{f.nome}</option>)}
              </select>
            </>
          )}
        </section>

        {folhas && (
          <section className="vidro imp-bloco">
            <span className="imp-rotulo">Colunas</span>
            <p className="ms-dica">
              Já liguei as colunas que reconheci. Confira e troque o que estiver errado. O cabeçalho está na linha {inicio + 1}
              {" "}(<button type="button" className="link-botao" onClick={() => { const n = Math.max(0, inicio - 1); setInicio(n); setMapa(mapearColunas(tipo, linhas[n] || [])); }}>subir</button>
              {" · "}
              <button type="button" className="link-botao" onClick={() => { const n = Math.min(linhas.length - 2, inicio + 1); setInicio(n); setMapa(mapearColunas(tipo, linhas[n] || [])); }}>descer</button>).
            </p>
            <div className="imp-mapa">
              {def.campos.map(([k, rotulo, obrig]) => (
                <label key={k}>
                  <span>{rotulo}{obrig ? " *" : ""}</span>
                  <select value={mapa[k] ?? ""} onChange={(e) => setMapa({ ...mapa, [k]: e.target.value === "" ? undefined : +e.target.value })}>
                    <option value="">Não tem</option>
                    {cabecalho.map((c, i) => <option key={i} value={i}>{String(c ?? "").trim() || `Coluna ${i + 1}`}</option>)}
                  </select>
                </label>
              ))}
              {(tipo === "clientes" || tipo === "agendamentos") && (
                <label>
                  <span>DDD para números sem DDD</span>
                  <input inputMode="numeric" maxLength={2} value={ddd} onChange={(e) => setDdd(e.target.value.replace(/\D/g, "").slice(0, 2))} />
                </label>
              )}
            </div>

            <span className="imp-rotulo">Prévia · {objetos.length} {objetos.length === 1 ? "linha" : "linhas"}{comProblema.length ? ` · ${comProblema.length} com dado faltando` : ""}</span>
            <div className="imp-tabela-caixa">
              <table className="imp-tabela">
                <thead>
                  <tr>
                    <th>Linha</th>
                    {def.campos.filter(([k]) => mapa[k] != null || (k === "hora" && tipo === "agendamentos")).map(([k, r]) => <th key={k}>{r}</th>)}
                  </tr>
                </thead>
                <tbody>
                  {objetos.slice(0, 8).map((o) => {
                    const p = problemas(tipo, o);
                    return (
                      <tr key={o.linha} className={p.length ? "imp-ruim" : ""}>
                        <td>{o.linha}</td>
                        {def.campos.filter(([k]) => mapa[k] != null || (k === "hora" && tipo === "agendamentos")).map(([k]) => {
                          const v = k === "duracao" ? o.duracao_min : o[k];
                          return <td key={k}>{mostra(k === "valor" && v != null ? Number(v).toLocaleString("pt-BR", { style: "currency", currency: "BRL" }) : v)}</td>;
                        })}
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            </div>

            {faltaObrigatorio.length > 0 && <p className="erro">Ligue as colunas: {faltaObrigatorio.map(([, r]) => r).join(", ")}.</p>}
            <div className="imp-botoes">
              <button type="button" className="botao-linha" disabled={!!progresso || !objetos.length || faltaObrigatorio.length > 0} onClick={() => enviar(true)}>
                {progresso?.simular ? `Simulando… ${progresso.feito}/${progresso.total}` : "Simular (não grava nada)"}
              </button>
              <button type="button" className="botao-ouro" disabled={!!progresso || !resultado?.simulacao || faltaObrigatorio.length > 0} onClick={() => enviar(false)}>
                {progresso && !progresso.simular ? `Importando… ${progresso.feito}/${progresso.total}` : `Importar para ${emp?.nome || "o salão"}`}
              </button>
            </div>
            {!resultado?.simulacao && !progresso && objetos.length > 0 && <small className="ms-dica">Simule primeiro: o botão de importar libera depois.</small>}
          </section>
        )}

        {erro && <p className="erro" role="alert">{erro}</p>}

        {resultado && (
          <section className={`vidro imp-bloco imp-resultado ${resultado.simulacao ? "" : "imp-feito"}`} aria-live="polite">
            <span className="imp-rotulo">{resultado.simulacao ? "Simulação: isto é o que vai acontecer" : resultado.parcial ? "Importação parcial" : "Importação concluída"}</span>
            <div className="imp-numeros">
              <span><strong>{resultado.novos}</strong>{tipo === "clientes" ? "clientes novas" : tipo === "servicos" ? "serviços novos" : "agendamentos"}</span>
              {tipo === "clientes" && <span><strong>{resultado.atualizados}</strong>já existiam (completo o que falta)</span>}
              {resultado.servicos_criados > 0 && <span><strong>{resultado.servicos_criados}</strong>serviços criados escondidos</span>}
              <span><strong>{resultado.ignorados}</strong>{resultado.ignorados === 1 ? "linha ficou de fora" : "linhas ficaram de fora"}</span>
            </div>
            {resultado.erros.length > 0 && (
              <ul className="imp-erros">
                {resultado.erros.slice(0, 40).map((e, i) => (
                  <li key={i} className={e.tipo === "aviso" ? "aviso" : ""}><b>Linha {e.linha}</b>{e.motivo}</li>
                ))}
                {resultado.erros.length > 40 && <li>…e mais {resultado.erros.length - 40}.</li>}
              </ul>
            )}
            {!resultado.simulacao && <p className="ms-dica">Pronto. Se algo ficou estranho, use “Desfazer” logo abaixo.</p>}
          </section>
        )}

        {resumo?.lotes?.length > 0 && (
          <section className="vidro imp-bloco">
            <span className="imp-rotulo">Importações deste salão</span>
            <ul className="imp-lotes">
              {resumo.lotes.map((l) => (
                <li key={l.id}>
                  <span>
                    <strong>{TIPOS_IMPORTACAO[l.tipo]?.nome} · {l.novos} novos{l.atualizados ? ` · ${l.atualizados} completados` : ""}</strong>
                    <small>{l.arquivo || "arquivo"} · {dataHora(l.criado_em)}{l.desfeita_em ? " · desfeita" : ""}</small>
                  </span>
                  {!l.desfeita_em && (
                    <button type="button" className={`acao acao-perigo ${desfazer === l.id ? "armada" : ""}`} onClick={() => confirmarDesfazer(l)}>
                      {desfazer === l.id ? "Toque de novo para desfazer" : "Desfazer"}
                    </button>
                  )}
                </li>
              ))}
            </ul>
            <small className="ms-dica">Desfazer apaga só o que essa importação criou e ninguém mexeu depois (cliente que já entrou no app fica).</small>
          </section>
        )}
      </main>
      {aviso && <div className="toast" role="status">{aviso}</div>}
    </div>
  );
}
