"use client";

import { useEffect, useState } from "react";
import { rpc } from "../../lib/supabase";

const TIPOS = [
  ["boas_vindas", "Boas-vindas", "quando um salão é criado"],
  ["pagamento", "Comprovante", "a cada pagamento: assinatura ativa, plano atualizado ou obrigada"],
  ["vencimento", "Vencimento", "3 dias antes no mensal, 7 no anual, e se atrasar"],
  ["teste_acabando", "Teste acabando", "2 dias antes e no último dia do teste"],
  ["resumo_mensal", "Recadinho do mês", "todo dia 1, com os números do mês e uma dica"],
];
const NOME_TIPO = Object.fromEntries(TIPOS.map(([k, t]) => [k, t]));
const STATUS = { enviado: ["Enviado", "chip-ok"], pendente: ["Na fila", "chip-alerta"], erro: ["Não enviado", "chip-perigo"], expirado: ["Expirou", "chip-apagado"] };
const quando = (d) => new Date(d).toLocaleString("pt-BR", { timeZone: "America/Fortaleza", day: "2-digit", month: "2-digit", hour: "2-digit", minute: "2-digit" });

export default function MasterEmails({ token, aoAviso }) {
  const [info, setInfo] = useState(null);
  const [aberto, setAberto] = useState(false);
  const [chave, setChave] = useState("");
  const [responder, setResponder] = useState("");
  const [erro, setErro] = useState("");
  const [ocupado, setOcupado] = useState("");
  const [previa, setPrevia] = useState(null);
  const [dominio, setDominio] = useState(null);

  const carregar = () =>
    rpc("master_email_info", { p_token: token })
      .then((r) => { setInfo(r); setResponder(r.responder || ""); })
      .catch(() => {});
  useEffect(() => { if (token) carregar(); }, [token]); // eslint-disable-line react-hooks/exhaustive-deps

  async function salvar(p, msg) {
    setOcupado("salvar");
    setErro("");
    try {
      const r = await rpc("master_email_salvar", { p_token: token, p });
      if (!r.ok) throw new Error(r.erro);
      setChave("");
      aoAviso(msg);
      await carregar();
    } catch (e) {
      setErro(e.message);
    }
    setOcupado("");
  }

  async function verPrevia(tipo) {
    setOcupado(`previa-${tipo}`);
    try {
      const r = await rpc("master_email_previa", { p_token: token, p_tipo: tipo });
      setPrevia({ tipo, ...r });
    } catch (e) {
      setErro(e.message);
    }
    setOcupado("");
  }

  async function testar(tipo) {
    setOcupado(`teste-${tipo}`);
    setErro("");
    try {
      const r = await rpc("master_email_teste", { p_token: token, p_tipo: tipo });
      if (!r.ok) throw new Error(r.erro);
      aoAviso(`Teste enviado para ${r.para}.`);
      await carregar();
    } catch (e) {
      setErro(e.message);
    }
    setOcupado("");
  }

  async function verDominio(acao) {
    setOcupado(`dominio-${acao}`);
    setErro("");
    try {
      const r = await rpc("master_email_dominio", { p_token: token, p_acao: acao });
      if (!r.ok) throw new Error(r.erro);
      setDominio(r);
    } catch (e) {
      setErro(e.message);
    }
    setOcupado("");
  }

  if (!info) return null;
  const resumo = info.configurado
    ? `Ligado · ${info.enviados_30d} enviados em 30 dias${info.pendentes ? ` · ${info.pendentes} na fila` : ""}${info.erros ? ` · ${info.erros} com erro` : ""}`
    : "Desligado: cole a chave do Resend para começar a enviar";

  return (
    <section className="emp-precos vidro">
      <button type="button" className="emp-precos-topo" onClick={() => setAberto(!aberto)} aria-expanded={aberto}>
        <span>
          <strong>E-mails automáticos para os salões</strong>
          <small>{resumo}</small>
        </span>
        <span aria-hidden="true">{aberto ? "−" : "+"}</span>
      </button>

      {aberto && (
        <div className="form form-compacto me-caixa">
          <span className="cr-rotulo">Os e-mails</span>
          <ul className="me-tipos">
            {TIPOS.map(([k, t, quandoSai]) => (
              <li key={k}>
                <span><strong>{t}</strong><small>{quandoSai}</small></span>
                <span className="me-tipos-acoes">
                  <button type="button" className="acao acao-sutil" disabled={!!ocupado} onClick={() => verPrevia(k)}>
                    {ocupado === `previa-${k}` ? "Abrindo…" : "Ver"}
                  </button>
                  {info.configurado && (
                    <button type="button" className="acao acao-sutil" disabled={!!ocupado} onClick={() => testar(k)}>
                      {ocupado === `teste-${k}` ? "Enviando…" : "Testar"}
                    </button>
                  )}
                </span>
              </li>
            ))}
          </ul>
          <small className="ms-dica">“Testar” manda o e-mail para {info.meu_email}, com dados de exemplo.</small>

          <span className="cr-rotulo">Conexão com o Resend</span>
          <label htmlFor="me-chave">{info.configurado ? "Trocar a chave (API Key)" : "Chave do Resend (API Key)"}</label>
          <input id="me-chave" type="password" autoComplete="off" value={chave} onChange={(e) => setChave(e.target.value.trim())} placeholder="re_..." />
          <small className="ms-dica">
            No Resend: API Keys → Create API Key → Full access. A chave fica guardada só no banco de dados e nunca aparece no app.
            Não mande a chave por mensagem para ninguém.
          </small>
          <button type="button" className="botao-ouro" disabled={!!ocupado || chave.length < 12} onClick={() => salvar({ chave }, "Resend conectado.")}>
            {ocupado === "salvar" ? "Salvando…" : info.configurado ? "Trocar chave" : "Conectar Resend"}
          </button>

          <label htmlFor="me-resp">Respostas das donas chegam em</label>
          <input id="me-resp" type="email" value={responder} onChange={(e) => setResponder(e.target.value)} />
          {responder !== (info.responder || "") && (
            <button type="button" className="botao-linha" disabled={!!ocupado} onClick={() => salvar({ responder }, "E-mail de respostas salvo.")}>
              Salvar e-mail de respostas
            </button>
          )}
          <small className="ms-dica">Os e-mails saem de {info.remetente}.</small>

          {info.configurado && (
            <>
              <span className="cr-rotulo">Domínio tonsdellas.com.br</span>
              {!dominio ? (
                <button type="button" className="botao-linha" disabled={!!ocupado} onClick={() => verDominio("ver")}>
                  {ocupado === "dominio-ver" ? "Consultando…" : "Ver situação do domínio"}
                </button>
              ) : !dominio.existe ? (
                <>
                  <p className="ms-dica">O domínio ainda não foi cadastrado no Resend. Sem ele, os e-mails não saem.</p>
                  <button type="button" className="botao-linha" disabled={!!ocupado} onClick={() => verDominio("criar")}>
                    {ocupado === "dominio-criar" ? "Cadastrando…" : "Cadastrar domínio no Resend"}
                  </button>
                </>
              ) : (
                <>
                  {dominio.status !== "verified" && <p className="ms-dica">Assim que o domínio estiver verificado, os e-mails começam a sair sozinhos.</p>}
                  <p className={`me-dominio ${dominio.status === "verified" ? "ok" : ""}`}>
                    {dominio.status === "verified" ? "Domínio verificado. Os e-mails saem com o seu endereço." : `Situação: ${dominio.status === "pending" ? "aguardando os registros de DNS" : dominio.status}`}
                  </p>
                  {dominio.status !== "verified" && (
                    <>
                      <ul className="me-dns">
                        {dominio.registros.map((r, i) => (
                          <li key={i}>
                            <span>{r.tipo} · {r.nome}{r.prioridade ? ` · prioridade ${r.prioridade}` : ""}</span>
                            <code>{r.valor}</code>
                            <small>{r.status === "verified" ? "ok" : "pendente"}</small>
                          </li>
                        ))}
                      </ul>
                      <button type="button" className="botao-linha" disabled={!!ocupado} onClick={() => verDominio("verificar")}>
                        {ocupado === "dominio-verificar" ? "Verificando…" : "Verificar de novo"}
                      </button>
                    </>
                  )}
                </>
              )}
            </>
          )}

          {erro && <p className="erro">{erro}</p>}

          {info.ultimos.length > 0 && (
            <>
              <span className="cr-rotulo">Últimos e-mails</span>
              <ul className="me-ultimos">
                {info.ultimos.map((m) => {
                  const [t, c] = STATUS[m.status] || [m.status, ""];
                  return (
                    <li key={m.id}>
                      <span>
                        <strong>{m.assunto}</strong>
                        <small>{m.empresa || "—"} · {NOME_TIPO[m.tipo] || m.tipo} · {quando(m.criado_em)}</small>
                        {m.erro && m.status !== "enviado" && <small className="me-erro">{m.erro}</small>}
                      </span>
                      <em className={`chip ${c}`}>{t}</em>
                    </li>
                  );
                })}
              </ul>
            </>
          )}
        </div>
      )}

      {previa && (
        <div className="folha-fundo" onClick={() => setPrevia(null)}>
          <div className="folha folha-alta me-previa" role="dialog" aria-modal="true" aria-label={`Prévia: ${previa.assunto}`} onClick={(e) => e.stopPropagation()}>
            <span className="folha-alca" aria-hidden="true" />
            <p className="me-previa-assunto"><small>Assunto</small>{previa.assunto}</p>
            <iframe title="Prévia do e-mail" srcDoc={previa.html} sandbox="" />
            <button type="button" className="folha-fechar" onClick={() => setPrevia(null)}>Fechar</button>
          </div>
        </div>
      )}
    </section>
  );
}
