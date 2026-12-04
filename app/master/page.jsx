"use client";

import InlinePicker from '../../components/comercial/InlinePicker';
import { useCallback, useEffect, useState } from "react";
import { ResumoVisitas } from "../../components/admin/Visitas";
import MasterGeral, { AcoesSalao } from "../../components/admin/MasterGeral";
import MasterEmails from "../../components/admin/MasterEmails";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { rpc } from "../../lib/supabase";
import { lerSessao, limparSessao, sessaoExpirada } from "../../lib/sessao";
import { PALETAS, variaveisPaleta } from "../../lib/paletas";
import MenuApp from "../../components/MenuApp";
import Interruptor from "../../components/admin/Interruptor";
import { LogoDe } from "../../components/Empresa";
import { IconeMais } from "../../components/Icones";
import { RECURSOS, NOME_PLANO, precoPlano } from "../../lib/planos";

const SITUACOES = [["teste", "Em teste"], ["ativa", "Ativa"], ["atrasada", "Atrasada"], ["suspensa", "Suspensa"]];
const SIT_CHIP = { teste: "chip-ouro", ativa: "chip-ok", atrasada: "chip-alerta", suspensa: "chip-apagado" };
const dataBr = (iso) => (iso ? String(iso).split("-").reverse().slice(0, 2).join("/") : "");

const apelidoDe = (nome) =>
  nome.normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase().replace(/[^a-z0-9]+/g, "").slice(0, 40);

function msgDona(r, dona) {
  const url = `https://${r.endereco}/admin/entrar?primeiro=1`;
  return [
    `Oi, ${dona.split(" ")[0]}! Seu app está pronto.`,
    `Endereço: https://${r.endereco}`,
    `Para criar sua senha, entre em ${url} com o seu e-mail e este código: ${r.codigo}`,
    "O código vale por 14 dias.",
  ].join("\n\n");
}

function Folha({ inicial, token, planos, aoFechar, aoSalvo }) {
  const novo = !inicial.id;
  const [f, setF] = useState({
    nome: "", slug: "", dominio: "", ativa: true, paleta: "cafe-ouro", dona_nome: "", dona_email: "",
    modulos: { agenda: true, curso: true, rede: true, promocoes: true, natal: true },
    plano: "essencial", situacao: "teste", teste_ate: "", vence_em: "", cortesias: [], profissionais_extra: 0,
    ...inicial,
    dominio: inicial.dominio || "",
    teste_ate: inicial.teste_ate || "",
    vence_em: inicial.vence_em || "",
    cortesias: inicial.cortesias || [],
    cortesias_ate: inicial.cortesias_ate || {},
  });
  const recPlano = planos.find((p) => p.codigo === f.plano)?.recursos || [];
  const extras = Object.keys(RECURSOS).filter((r) => r !== "agenda" && !r.startsWith("equipe") && !recPlano.includes(r));
  const planoAtual = planos.find((p) => p.codigo === f.plano);
  const [mexeuSlug, setMexeuSlug] = useState(!novo);
  const [erro, setErro] = useState("");
  const [enviando, setEnviando] = useState(false);
  const [pronto, setPronto] = useState(null);
  const muda = (k) => (v) => setF((x) => ({ ...x, [k]: v?.target ? v.target.value : v }));

  async function registrarPagamento() {
    setEnviando(true);
    setErro("");
    try {
      const r = await rpc("master_empresa_plano", { p_token: token, p_id: f.id, p: { plano: f.plano, pago: true } });
      if (!r.ok) throw new Error(r.erro);
      aoSalvo(`Pagamento registrado. Vence em ${dataBr(r.vence_em)}.`);
    } catch (e) {
      setErro(e.message);
      setEnviando(false);
    }
  }

  async function salvar() {
    setEnviando(true);
    setErro("");
    try {
      const r = await rpc("master_empresa_salvar", { p_token: token, p: { ...f, id: f.id || "" } });
      if (!r.ok) throw new Error(r.erro);
      const cort = f.cortesias.filter((c) => !recPlano.includes(c));
      const plano = await rpc("master_empresa_plano", {
        p_token: token,
        p_id: novo ? r.id : f.id,
        p: novo ? { plano: f.plano, cortesias: cort, cortesias_ate: f.cortesias_ate } : { plano: f.plano, situacao: f.situacao, teste_ate: f.teste_ate, vence_em: f.vence_em, cortesias: cort, cortesias_ate: f.cortesias_ate, profissionais_extra: String(f.profissionais_extra || 0) },
      });
      if (!plano.ok) throw new Error(plano.erro);
      if (novo) setPronto(r);
      else aoSalvo("Empresa atualizada.");
    } catch (e) {
      setErro(e.message);
    }
    setEnviando(false);
  }

  if (pronto) {
    const texto = msgDona(pronto, f.dona_nome);
    return (
      <div className="folha-fundo" onClick={() => aoSalvo("Empresa criada.")}>
        <div className="folha" role="dialog" aria-modal="true" aria-labelledby="emp-ok" onClick={(e) => e.stopPropagation()}>
          <span className="folha-alca" aria-hidden="true" />
          <h2 id="emp-ok" className="folha-titulo">{f.nome} criada</h2>
          <p className="emp-endereco">https://{pronto.endereco}</p>
          <div className="emp-codigo">
            <span>Código de primeiro acesso da {f.dona_nome.split(" ")[0]}</span>
            <strong>{pronto.codigo}</strong>
            <small>Vale 14 dias. Ela entra com o e-mail {f.dona_email} e cria a senha.</small>
          </div>
          <a className="botao-ouro" href={`https://wa.me/?text=${encodeURIComponent(texto)}`} target="_blank" rel="noopener">
            Enviar acesso pelo WhatsApp
          </a>
          <button type="button" className="botao-linha" onClick={() => navigator.clipboard?.writeText(texto)}>
            Copiar mensagem
          </button>
          <button type="button" className="folha-fechar" onClick={() => aoSalvo("Empresa criada.")}>Fechar</button>
        </div>
      </div>
    );
  }

  return (
    <div className="folha-fundo" onClick={aoFechar}>
      <div className="folha folha-alta" role="dialog" aria-modal="true" aria-labelledby="emp-titulo" onClick={(e) => e.stopPropagation()}>
        <span className="folha-alca" aria-hidden="true" />
        <h2 id="emp-titulo" className="folha-titulo">{novo ? "Nova empresa" : f.nome}</h2>

        <div className="form form-compacto">
          <label htmlFor="emp-nome">Nome da empresa</label>
          <input id="emp-nome" maxLength={60} value={f.nome} placeholder="Ex.: Cílios por Lívia"
            onChange={(e) => { muda("nome")(e); if (!mexeuSlug) setF((x) => ({ ...x, slug: apelidoDe(e.target.value) })); }} />

          <label htmlFor="emp-slug">Apelido no endereço</label>
          <input id="emp-slug" maxLength={40} value={f.slug} autoCapitalize="none"
            onChange={(e) => { setMexeuSlug(true); muda("slug")(e.target.value.toLowerCase().replace(/[^a-z0-9-]/g, "")); }} />
          <small className="ms-dica">Endereço do app: {f.slug || "apelido"}.tonsdellas.com.br</small>

          <label htmlFor="emp-dom">Domínio próprio (opcional)</label>
          <input id="emp-dom" value={f.dominio} autoCapitalize="none" placeholder="Ex.: ciliosporlivia.com.br" onChange={muda("dominio")} />
          <small className="ms-dica">Só preencha depois que o domínio estiver apontado para a Vercel.</small>

          {novo && (
            <>
              <label htmlFor="emp-dona">Nome da dona</label>
              <input id="emp-dona" maxLength={60} value={f.dona_nome} onChange={muda("dona_nome")} placeholder="Ex.: Lívia Souza" />
              <label htmlFor="emp-email">E-mail da dona</label>
              <input id="emp-email" type="email" autoCapitalize="none" value={f.dona_email} onChange={muda("dona_email")} placeholder="ela@email.com" />
            </>
          )}
        </div>

        {novo && (
          <>
            <span className="cr-rotulo">Paleta inicial</span>
            <div className="ms-paletas" role="radiogroup" aria-label="Paleta inicial">
              {Object.entries(PALETAS).map(([k, p]) => (
                <button key={k} type="button" role="radio" aria-checked={f.paleta === k} className="ms-paleta" onClick={() => muda("paleta")(k)}>
                  <span className="ms-amostra" style={{ background: p.fundo }} aria-hidden="true">
                    <i style={{ background: variaveisPaleta(k)["--folha-ouro"] }} />
                    <i style={{ background: p.acento2 }} />
                    <b style={{ color: p.texto }}>Aa</b>
                  </span>
                  <span>{p.nome}</span>
                </button>
              ))}
            </div>
          </>
        )}

        <span className="cr-rotulo">Plano</span>
        <div className="ordenar emp-planos" role="radiogroup" aria-label="Plano">
          {planos.map((p) => (
            <button key={p.codigo} type="button" role="radio" aria-checked={f.plano === p.codigo} aria-pressed={f.plano === p.codigo} onClick={() => muda("plano")(p.codigo)}>
              {p.nome} · {precoPlano(p.preco)}
            </button>
          ))}
        </div>
        {novo && <small className="ms-dica">Começa com 30 dias de teste grátis com os recursos do Profissional.</small>}

        {!novo && (
          <div className="form form-compacto">
            <InlinePicker label="Situação" value={f.situacao} options={SITUACOES.map(([value,label])=>({value,label}))} onChange={value=>muda("situacao")({target:{value}})}/>
            <div className="duas">
              <div>
                <label htmlFor="emp-teste">Teste até</label>
                <input id="emp-teste" type="date" value={f.teste_ate} onChange={muda("teste_ate")} />
              </div>
              <div>
                <label htmlFor="emp-vence">Vence em</label>
                <input id="emp-vence" type="date" value={f.vence_em} onChange={muda("vence_em")} />
              </div>
            </div>
            <small className="ms-dica">Sem data de vencimento, o salão não sai do ar sozinho (cortesia).</small>
            {planoAtual?.extra_profissional > 0 && (
              <>
                <label htmlFor="emp-extra">Profissionais extras ({precoPlano(planoAtual.extra_profissional)} cada)</label>
                <input id="emp-extra" inputMode="numeric" value={f.profissionais_extra}
                  onChange={(e) => muda("profissionais_extra")(e.target.value.replace(/\D/g, "").slice(0, 2))} />
                <small className="ms-dica">
                  Equipe de até {planoAtual.profissionais + Number(f.profissionais_extra || 0)} profissionais
                  {Number(f.profissionais_extra) > 0 ? ` · mensalidade ${precoPlano(Number(planoAtual.preco) + Number(planoAtual.extra_profissional) * Number(f.profissionais_extra))}` : ""}.
                </small>
              </>
            )}
          </div>
        )}

        {extras.length > 0 && (
          <>
            <span className="cr-rotulo">Cortesias (além do plano)</span>
            <div className="sv-chaves">
              {extras.map((r) => {
                const on = f.cortesias.includes(r);
                const ate = f.cortesias_ate?.[r];
                const vencida = Boolean(ate) && ate < hojeIso();
                const opcoes = [
                  { value: "sem", label: "Sem prazo" },
                  ...(ate ? [{ value: "atual", label: `${vencida ? "Venceu em" : "Até"} ${dataBr(ate)}` }] : []),
                  ...[7, 30, 60, 90].map((d) => ({ value: String(d), label: `${d} dias a partir de hoje` })),
                ];
                const escolher = (v) => setF((x) => {
                  const m = { ...(x.cortesias_ate || {}) };
                  if (v === "sem") delete m[r];
                  else if (v !== "atual") m[r] = somaDias(Number(v));
                  return { ...x, cortesias_ate: m };
                });
                return (
                  <div key={r}>
                    <Interruptor ligado={on} rotulo={RECURSOS[r].nome}
                      texto={RECURSOS[r].beta ? "Em teste: libere só para este salão" : `Normalmente no plano ${NOME_PLANO[RECURSOS[r].plano]}`}
                      aoMudar={(v) => setF((x) => ({ ...x, cortesias: v ? [...x.cortesias, r] : x.cortesias.filter((c) => c !== r) }))} />
                    {on && <InlinePicker label="Cortesia vale" value={ate ? "atual" : "sem"} options={opcoes} onChange={escolher} />}
                  </div>
                );
              })}
            </div>
          </>
        )}

        <div className="sv-chaves">
          {!novo && (
            <Interruptor ligado={f.ativa} aoMudar={muda("ativa")} rotulo="App no ar"
              texto={f.ativa ? "Clientes acessam normalmente." : "O app mostra que está fora do ar."} />
          )}
        </div>

        {erro && <p className="erro">{erro}</p>}
        <button type="button" className="botao-ouro" disabled={enviando || f.nome.trim().length < 2 || !f.slug} onClick={salvar}>
          {enviando ? "Salvando…" : novo ? "Criar empresa" : "Salvar"}
        </button>
        {!novo && (
          <button type="button" className="botao-linha emp-pago" disabled={enviando} onClick={registrarPagamento}>
            Registrar pagamento de 1 mês ({NOME_PLANO[f.plano]})
          </button>
        )}
        <button type="button" className="folha-fechar" onClick={aoFechar}>Fechar</button>
      </div>
    </div>
  );
}

const quando = (iso) => {
  if (!iso) return "nunca entrou";
  const d = Math.floor((Date.now() - new Date(iso).getTime()) / 864e5);
  return d <= 0 ? "entrou hoje" : d === 1 ? "entrou ontem" : `entrou há ${d} dias`;
};

function Empresa({ e, aoEditar, aoNovoAcesso, aoAcao }) {
  const dona = e.donas[0];
  return (
    <li className="emp-item vidro">
      <div className="emp-topo">
        <LogoDe salao={{ nome: e.nome, logo: e.logo }} tamanho={46} />
        <span className="emp-nome">
          <strong>{e.nome}</strong>
          <a href={`https://${e.endereco}`} target="_blank" rel="noopener">{e.endereco}</a>
        </span>
        <span className={`chip ${e.ativa ? "chip-ok" : "chip-apagado"}`}>{e.ativa ? "No ar" : "Fora do ar"}</span>
      </div>
      <dl className="emp-numeros">
        <div><dt>Clientes</dt><dd>{e.clientes}</dd></div>
        <div><dt>Agendamentos 30 dias</dt><dd>{e.agendamentos_30d}</dd></div>
        <div><dt>Serviços</dt><dd>{e.servicos}</dd></div>
        {e.limite_equipe != null && <div><dt>Equipe</dt><dd>{e.equipe_ativa} de {e.limite_equipe}</dd></div>}
      </dl>
      <p className="emp-modulos">
        <span className="chip chip-ouro">{NOME_PLANO[e.plano] || e.plano}</span>
        <span className={`chip ${SIT_CHIP[e.situacao] || ""}`}>
          {e.situacao === "teste" ? `Teste até ${dataBr(e.teste_ate)}` : e.situacao === "ativa" ? (e.vence_em ? `Ativa até ${dataBr(e.vence_em)}` : "Ativa") : e.situacao === "atrasada" ? `Atrasada desde ${dataBr(e.vence_em)}` : "Suspensa"}
        </span>
        {e.ciclo === "anual" && <span className="chip">Anual</span>}
        {(() => { const n = (e.cortesias || []).filter((c) => !e.cortesias_ate?.[c] || e.cortesias_ate[c] >= hojeIso()).length; return n > 0 ? <span className="chip">+{n} cortesia{n > 1 ? "s" : ""}</span> : null; })()}
      </p>
      <p className="emp-dona">
        {quando(e.ultimo_acesso)} · {e.visitas_30d} visitas em 30 dias · pagou {precoPlano(e.pago_total || 0)} no total
        {e.whatsapp && <> · <a href={`https://wa.me/${e.whatsapp}`} target="_blank" rel="noopener">WhatsApp</a></>}
      </p>
      {e.nota && <p className="emp-nota-texto">“{e.nota}”</p>}
      {dona && (
        <p className="emp-dona">
          {dona.nome} · {dona.email} · {dona.tem_senha ? "senha criada" : "aguardando primeiro acesso"}
        </p>
      )}
      <div className="emp-acoes">
        <button type="button" className="acao" onClick={aoEditar}>Editar</button>
        {dona && <button type="button" className="acao acao-sutil" onClick={() => aoNovoAcesso(e, dona)}>Novo código da dona</button>}
      </div>
      <AcoesSalao key={`${e.id}-${e.situacao}-${e.vence_em}-${e.teste_ate}`} e={e} aoAcao={aoAcao} />
    </li>
  );
}

// Preços dos planos e WhatsApp de vendas
function PlanosPrecos({ token, dados, aoSalvo }) {
  const [aberto, setAberto] = useState(false);
  const [precos, setPrecos] = useState({});
  const [whats, setWhats] = useState("");
  const [erro, setErro] = useState("");
  useEffect(() => {
    if (!dados) return;
    const br = (v) => (v == null ? "" : String(v).replace(".", ","));
    setPrecos(Object.fromEntries(dados.planos.map((p) => [p.codigo, { m: br(p.preco), a: br(p.preco_anual), r: br(p.preco_anual_renova) }])));
    setWhats(dados.whatsapp || "");
  }, [dados]);
  async function salvar() {
    setErro("");
    try {
      const r = await rpc("master_planos_salvar", {
        p_token: token,
        p: { planos: Object.entries(precos).map(([codigo, v]) => ({ codigo, preco: v.m || "0", preco_anual: v.a, preco_anual_renova: v.r })), whatsapp: whats },
      });
      if (!r.ok) throw new Error(r.erro);
      aoSalvo(r);
      setAberto(false);
    } catch (e) {
      setErro(e.message);
    }
  }
  if (!dados) return null;
  return (
    <section className="emp-precos vidro">
      <button type="button" className="emp-precos-topo" onClick={() => setAberto(!aberto)} aria-expanded={aberto}>
        <span>
          <strong>Planos e preços</strong>
          <small>{dados.planos.map((p) => `${p.nome} ${precoPlano(p.preco)}/mês · ${precoPlano(p.preco_anual || p.preco * 10)}/ano`).join(" · ")}</small>
        </span>
        <span aria-hidden="true">{aberto ? "−" : "+"}</span>
      </button>
      {aberto && (
        <div className="form form-compacto">
          {dados.planos.map((p) => {
            const v = precos[p.codigo] || {};
            const muda = (k) => (e) => setPrecos((x) => ({ ...x, [p.codigo]: { ...x[p.codigo], [k]: e.target.value.replace(/[^\d,.]/g, "") } }));
            const num = (t) => Number(String(t || "0").replace(",", "."));
            return (
              <fieldset key={p.codigo} className="pp-plano">
                <legend>{p.nome}</legend>
                <label htmlFor={`pp-${p.codigo}`}>Mensal (R$)</label>
                <input id={`pp-${p.codigo}`} inputMode="decimal" value={v.m || ""} onChange={muda("m")} />
                <div className="duas">
                  <div>
                    <label htmlFor={`pa-${p.codigo}`}>Anual, 1º ano</label>
                    <input id={`pa-${p.codigo}`} inputMode="decimal" value={v.a || ""} onChange={muda("a")} />
                  </div>
                  <div>
                    <label htmlFor={`pr-${p.codigo}`}>Anual, renovação</label>
                    <input id={`pr-${p.codigo}`} inputMode="decimal" value={v.r || ""} onChange={muda("r")} />
                  </div>
                </div>
                {num(v.m) > 0 && (
                  <small className="ms-dica">
                    1º ano = {(num(v.a) / num(v.m)).toFixed(1).replace(".", ",")} mensalidades ({precoPlano(num(v.a) / 12)}/mês) ·
                    renovação = {(num(v.r) / num(v.m)).toFixed(1).replace(".", ",")} mensalidades
                  </small>
                )}
              </fieldset>
            );
          })}
          <label htmlFor="pp-whats">WhatsApp de vendas</label>
          <input id="pp-whats" inputMode="tel" value={whats} onChange={(e) => setWhats(e.target.value)} placeholder="(85) 99999-9999" />
          <small className="ms-dica">Para onde vão os botões “Quero este plano” de todos os salões e da página de planos.</small>
          {erro && <p className="erro">{erro}</p>}
          <button type="button" className="botao-ouro" onClick={salvar}>Salvar preços</button>
        </div>
      )}
    </section>
  );
}

// Números do negócio: receita mensal, salões parados e saídas
const hojeIso = () => { const d = new Date(); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`; };
const somaDias = (n) => { const d = new Date(); d.setDate(d.getDate() + n); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`; };

function Liberacoes({ token }) {
  const [todos, setTodos] = useState(null);
  const [erro, setErro] = useState("");
  const itens = Object.entries(RECURSOS).filter(([, v]) => v.beta);
  useEffect(() => {
    if (token) rpc("master_liberacoes", { p_token: token }).then((r) => r?.ok && setTodos(r.liberacoes || {})).catch(() => {});
  }, [token]);
  if (todos === null) return null;
  const mudar = async (recurso, v) => {
    setErro("");
    setTodos((x) => ({ ...x, [recurso]: v }));
    try {
      const r = await rpc("master_liberacao_salvar", { p_token: token, p_recurso: recurso, p_todos: v });
      if (!r?.ok) throw new Error();
    } catch {
      setTodos((x) => ({ ...x, [recurso]: !v }));
      setErro("Não consegui salvar. Tente de novo.");
    }
  };
  return (
    <section className="emp-precos vidro">
      <div className="emp-precos-topo">
        <span>
          <strong>Liberações</strong>
          <small>Recursos em teste. Liberados só para quem tiver a cortesia no cadastro do salão.</small>
        </span>
      </div>
      <div className="sv-chaves">
        {itens.map(([r, v]) => (
          <Interruptor key={r} ligado={Boolean(todos[r])} rotulo={`${v.nome} para todos os salões`}
            texto="Desligado: só os salões com a cortesia ligada."
            aoMudar={(x) => mudar(r, x)} />
        ))}
      </div>
      {erro && <p className="erro" role="alert">{erro}</p>}
    </section>
  );
}

function Numeros({ token }) {
  const [d, setD] = useState(null);
  useEffect(() => {
    if (token) rpc("master_numeros", { p_token: token }).then((r) => r?.ok && setD(r)).catch(() => {});
  }, [token]);
  if (!d) return null;
  const real = (v) => Number(v).toLocaleString("pt-BR", { style: "currency", currency: "BRL", minimumFractionDigits: 0 });
  const lista = (itens, vazio) =>
    itens.length ? (
      <ul className="vis-saloes">
        {itens.map((x) => (
          <li key={x.id}><span>{x.nome}</span><small>{x.dias != null ? (x.dias === 0 ? "termina hoje" : `termina em ${x.dias} d`) : x.situacao ? x.situacao.replace("_", " ") : x.ultimo ? `último agendamento em ${new Date(x.ultimo).toLocaleDateString("pt-BR")}` : "sem agendamentos"}</small></li>
        ))}
      </ul>
    ) : (
      <p className="vis-nota">{vazio}</p>
    );
  return (
    <section className="emp-precos vidro">
      <div className="emp-precos-topo">
        <span>
          <strong>Números</strong>
          <small>{real(d.receita_mensal)} por mês · {d.pagantes} pagantes · {d.em_teste} em teste · {d.novas_30d} novos em 30 dias</small>
        </span>
      </div>
      <h3 className="vis-sub">Testes acabando (3 dias)</h3>
      {lista(d.testes_acabando, "Nenhum teste termina nos próximos dias.")}
      <h3 className="vis-sub">Parados há 14 dias</h3>
      {lista(d.parados, "Todos os salões tiveram agendamentos.")}
      <h3 className="vis-sub">Saídas e atrasos</h3>
      {lista(d.saidas, "Nenhum salão atrasado ou cancelado.")}
    </section>
  );
}

// Quantas pessoas visitaram o site de vendas e os apps dos salões
function Visitas({ token }) {
  const [d, setD] = useState(null);
  const [aberto, setAberto] = useState(false);
  useEffect(() => {
    if (token) rpc("master_visitas", { p_token: token }).then(setD).catch(() => {});
  }, [token]);
  if (!d) return null;
  return (
    <section className="emp-precos vidro">
      <button type="button" className="emp-precos-topo" onClick={() => setAberto(!aberto)} aria-expanded={aberto}>
        <span>
          <strong>Visitas</strong>
          <small>Site de vendas: {d.site.hoje} hoje · {d.site.semana} em 7 dias · {d.site.mes} em 30 dias</small>
        </span>
        <span aria-hidden="true">{aberto ? "−" : "+"}</span>
      </button>
      {aberto && (
        <>
          <h3 className="vis-sub">tonsdellas.com.br</h3>
          <ResumoVisitas r={d.site} />
          <h3 className="vis-sub">Apps dos salões (pessoas)</h3>
          {d.saloes.length ? (
            <ul className="vis-saloes">
              {d.saloes.map((x) => (
                <li key={x.slug}><span>{x.nome}</span><small>{x.semana} em 7 dias</small><strong>{x.mes}</strong></li>
              ))}
            </ul>
          ) : (
            <p className="vis-nota">Nenhuma visita nos apps dos salões ainda.</p>
          )}
        </>
      )}
    </section>
  );
}

// Mensagens do formulário de contato do site
function Mensagens({ token }) {
  const [d, setD] = useState(null);
  const [aberto, setAberto] = useState(false);
  useEffect(() => {
    if (token) rpc("master_contatos", { p_token: token }).then(setD).catch(() => {});
  }, [token]);
  if (!d) return null;
  function abrir() {
    const novo = !aberto;
    setAberto(novo);
    if (novo && d.novas > 0) rpc("master_contatos", { p_token: token, p_marcar_lidas: true }).then((r) => setD({ ...r, mensagens: d.mensagens })).catch(() => {});
  }
  return (
    <section className="emp-precos vidro">
      <button type="button" className="emp-precos-topo" onClick={abrir} aria-expanded={aberto}>
        <span>
          <strong>Mensagens do site</strong>
          <small>{d.mensagens.length ? (d.novas ? `${d.novas} ${d.novas === 1 ? "nova" : "novas"} · ${d.mensagens.length} no total` : `${d.mensagens.length} mensagens`) : "Nenhuma mensagem ainda"}</small>
        </span>
        <span aria-hidden="true">{aberto ? "−" : "+"}</span>
      </button>
      {aberto && (
        <ul className="emp-mensagens">
          {d.mensagens.map((m) => (
            <li key={m.id} className={m.lida ? "" : "nova"}>
              <strong>{m.nome}{m.salao ? ` · ${m.salao}` : ""}</strong>
              <small>{new Date(m.criado_em).toLocaleString("pt-BR", { dateStyle: "short", timeStyle: "short" })}{m.porte ? ` · ${m.porte}` : ""}</small>
              <p>{m.mensagem}</p>
              <span className="emp-mensagem-acoes">
                {m.whatsapp && <a href={`https://wa.me/${m.whatsapp.length <= 11 ? "55" + m.whatsapp : m.whatsapp}`} target="_blank" rel="noopener">WhatsApp</a>}
                {m.email && <a href={`mailto:${m.email}`}>{m.email}</a>}
              </span>
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}

// Cobrança automática: liga o app à conta do Mercado Pago do Tony
function Cobranca({ token, aoAviso }) {
  const [info, setInfo] = useState(null);
  const [aberto, setAberto] = useState(false);
  const [chave, setChave] = useState("");
  const [erro, setErro] = useState("");
  const [enviando, setEnviando] = useState(false);
  useEffect(() => {
    if (token) rpc("master_cobranca_info", { p_token: token }).then(setInfo).catch(() => {});
  }, [token]);
  async function salvar(p) {
    setEnviando(true);
    setErro("");
    try {
      const r = await rpc("master_cobranca_salvar", { p_token: token, p });
      if (!r.ok) throw new Error(r.erro);
      setInfo(r);
      setChave("");
      aoAviso(p.desligar ? "Cobrança pelo app desligada." : "Mercado Pago conectado.");
      if (!p.desligar) setAberto(false);
    } catch (e) {
      setErro(e.message);
    }
    setEnviando(false);
  }
  if (!info) return null;
  return (
    <section className="emp-precos vidro">
      <button type="button" className="emp-precos-topo" onClick={() => setAberto(!aberto)} aria-expanded={aberto}>
        <span>
          <strong>Mensalidades pelo Mercado Pago</strong>
          <small>
            {info.ativa
              ? `Ligado${info.conta ? ` · ${info.conta}` : ""} · recebido este mês ${precoPlano(info.mes || 0)}${info.estornadas ? ` · ${info.estornadas} ${info.estornadas === 1 ? "estorno" : "estornos"} em 90 dias` : ""}`
              : "Desligado: as donas pagam pelo seu WhatsApp"}
          </small>
        </span>
        <span aria-hidden="true">{aberto ? "−" : "+"}</span>
      </button>
      {aberto && (
        <div className="form form-compacto">
          {info.teste && <p className="erro">Você conectou uma chave de TESTE: os pagamentos não são de verdade.</p>}
          <label htmlFor="mp-chave">{info.ativa ? "Trocar a chave (Access Token)" : "Access Token do Mercado Pago"}</label>
          <input id="mp-chave" type="password" autoComplete="off" value={chave} onChange={(e) => setChave(e.target.value.trim())} placeholder="APP_USR-..." />
          <small className="ms-dica">
            No Mercado Pago: Suas integrações → sua aplicação → Credenciais de produção → Access Token. A chave fica guardada
            só no banco de dados e nunca aparece no app.
          </small>
          {erro && <p className="erro">{erro}</p>}
          <button type="button" className="botao-ouro" disabled={enviando || chave.length < 20} onClick={() => salvar({ chave })}>
            {enviando ? "Conferindo…" : "Conectar Mercado Pago"}
          </button>
          {info.ativa && (
            <button type="button" className="botao-linha" disabled={enviando} onClick={() => salvar({ desligar: true })}>
              Desligar cobrança pelo app
            </button>
          )}
          {info.recebidas?.length > 0 && (
            <>
              <span className="cr-rotulo">Últimos pagamentos</span>
              <ul className="emp-recebidas">
                {info.recebidas.map((r, i) => (
                  <li key={i}>
                    <span>{r.empresa}<small>{NOME_PLANO[r.plano] || r.plano} · {new Date(r.pago_em).toLocaleDateString("pt-BR")}</small></span>
                    <strong>{precoPlano(r.valor)}</strong>
                  </li>
                ))}
              </ul>
            </>
          )}
        </div>
      )}
    </section>
  );
}

export default function Master() {
  const router = useRouter();
  const [planos, setPlanos] = useState(null);
  const [token, setToken] = useState(null);
  const [lista, setLista] = useState(null);
  const [editar, setEditar] = useState(null);
  const [acesso, setAcesso] = useState(null);
  const [aviso, setAviso] = useState("");

  const sair = useCallback(() => {
    limparSessao("admin");
    router.replace("/admin/entrar?destino=master");
  }, [router]);

  const carregar = useCallback(
    (t) => rpc("master_empresas", { p_token: t }).then(setLista).catch((e) => (sessaoExpirada(e) ? sair() : setAviso("Sem conexão. Tente de novo."))),
    [sair]
  );

  useEffect(() => {
    const s = lerSessao("admin");
    if (!s?.token) return router.replace("/admin/entrar?destino=master");
    if (s.papel && s.papel !== "master") return router.replace("/admin");
    setToken(s.token);
    carregar(s.token);
    rpc("planos_publicos").then(setPlanos).catch(() => {});
  }, [router, carregar]);

  useEffect(() => {
    if (!aviso) return;
    const t = setTimeout(() => setAviso(""), 3200);
    return () => clearTimeout(t);
  }, [aviso]);

  const [versao, setVersao] = useState(0);
  const [filtro, setFiltro] = useState("todas");
  async function acao(id, p, msg) {
    try {
      const r = await rpc("master_empresa_acao", { p_token: token, p_id: id, p });
      if (!r.ok) throw new Error(r.erro);
      setAviso(msg);
      carregar(token);
      setVersao((v) => v + 1);
    } catch (err) {
      sessaoExpirada(err) ? sair() : setAviso(err.message);
    }
  }
  const FILTROS = [
    ["todas", "Todas", () => true],
    ["teste", "Em teste", (e) => e.situacao === "teste"],
    ["pagantes", "Pagantes", (e) => ["ativa", "atrasada"].includes(e.situacao) && Number(e.pago_total) > 0],
    ["anual", "Anuais", (e) => e.ciclo === "anual"],
    ["atrasada", "Atrasadas", (e) => e.situacao === "atrasada"],
    ["suspensa", "Fora do ar", (e) => e.situacao === "suspensa"],
  ];
  const filtrada = (lista || []).filter((FILTROS.find((f) => f[0] === filtro) || FILTROS[0])[2]);

  async function novoAcesso(e, dona) {
    try {
      const r = await rpc("master_novo_acesso", { p_token: token, p_email: dona.email });
      if (!r.ok) throw new Error(r.erro);
      setAcesso({ ...r, endereco: e.endereco, nome: dona.nome, email: dona.email });
      carregar(token);
    } catch (err) {
      sessaoExpirada(err) ? sair() : setAviso(err.message);
    }
  }

  return (
    <div className="app app-admin">
      <header className="adm-topo">
        <div>
          <p className="c-saudacao">Master</p>
          <h1>Tons Dellas</h1>
        </div>
        <Link href="/admin" className="barra-link">Painel</Link>
      </header>

      <main className="tela">
        <MasterGeral token={token} versao={versao} aoAcao={acao} />
        <Link href="/master/inteligencia-comercial" className="emp-precos vidro imp-atalho">
          <span className="emp-precos-topo"><span><strong>Inteligência Comercial</strong><small>Visitas, oportunidades, funil e campanhas</small></span><span aria-hidden="true">›</span></span>
        </Link>
        <h2 className="mg-titulo">Configurações</h2>
        <PlanosPrecos token={token} dados={planos} aoSalvo={(r) => { setPlanos(r); setAviso("Preços salvos."); }} />
        <Cobranca token={token} aoAviso={setAviso} />
        <MasterEmails token={token} aoAviso={setAviso} />
        <Link href="/master/importar" className="emp-precos vidro imp-atalho">
          <span className="emp-precos-topo">
            <span>
              <strong>Importar dados de outro sistema</strong>
              <small>Clientes, serviços e agendamentos por planilha ou contatos do celular</small>
            </span>
            <span aria-hidden="true">›</span>
          </span>
        </Link>
        <Liberacoes token={token} />
        <Numeros token={token} />
        <Visitas token={token} />
        <Mensagens token={token} />
        <h2 className="mg-titulo">Salões</h2>
        <div className="ordenar mg-filtros" role="group" aria-label="Filtrar salões">
          {FILTROS.map(([k, t, f]) => (
            <button key={k} type="button" aria-pressed={filtro === k} onClick={() => setFiltro(k)}>
              {t} <small>{(lista || []).filter(f).length}</small>
            </button>
          ))}
        </div>
        <button type="button" className="botao-linha nova-cliente" onClick={() => setEditar({})}>
          <IconeMais width="20" height="20" /> Nova empresa
        </button>

        {lista === null ? (
          <p className="bloco-vazio">Carregando empresas…</p>
        ) : (
          <ul className="emp-lista">
            {filtrada.map((e) => (
              <Empresa key={e.id} e={e} aoEditar={() => setEditar(e)} aoNovoAcesso={novoAcesso} aoAcao={acao} />
            ))}
            {filtrada.length === 0 && <p className="bloco-vazio">Nenhum salão neste filtro.</p>}
          </ul>
        )}
      </main>

      <MenuApp quem={{ tipo: "admin" }} />

      {editar && (
        <Folha
          token={token}
          planos={planos?.planos || []}
          inicial={editar}
          aoFechar={() => setEditar(null)}
          aoSalvo={(msg) => {
            setEditar(null);
            setAviso(msg);
            carregar(token);
          }}
        />
      )}

      {acesso && (
        <div className="folha-fundo" onClick={() => setAcesso(null)}>
          <div className="folha" role="dialog" aria-modal="true" aria-labelledby="emp-acesso" onClick={(e) => e.stopPropagation()}>
            <span className="folha-alca" aria-hidden="true" />
            <h2 id="emp-acesso" className="folha-titulo">Novo código para {acesso.nome.split(" ")[0]}</h2>
            <div className="emp-codigo">
              <span>Código de primeiro acesso</span>
              <strong>{acesso.codigo}</strong>
              <small>A senha antiga deixou de valer. Ela entra com {acesso.email} e cria uma nova.</small>
            </div>
            <a className="botao-ouro" href={`https://wa.me/?text=${encodeURIComponent(msgDona(acesso, acesso.nome))}`} target="_blank" rel="noopener">
              Enviar pelo WhatsApp
            </a>
            <button type="button" className="folha-fechar" onClick={() => setAcesso(null)}>Fechar</button>
          </div>
        </div>
      )}
      {aviso && <div className="toast" role="status">{aviso}</div>}
    </div>
  );
}
