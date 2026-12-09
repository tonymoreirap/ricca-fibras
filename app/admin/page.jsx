"use client";

import { guardarCache, lerCache } from "../../lib/cacheOffline";
import AvisoOffline from "../../components/AvisoOffline";
import Esqueleto from "../../components/Esqueleto";
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { VisitasDoSalao } from "../../components/admin/Visitas";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { rpc } from "../../lib/supabase";
import { useSalao } from "../../components/Empresa";
import { FolhaPlano, IconeCadeado } from "../../components/admin/Cadeado";
import CartaoPlano from "../../components/admin/CartaoPlano";
import Primeiros from "../../components/admin/Primeiros";
import { temRecurso, NOME_PLANO, RECURSOS } from "../../lib/planos";
import { real, hora, dataLonga, celularFormatado, celularProvisorio, hojeISO, somaDias, FUSO } from "../../lib/formato";
import { STATUS, nivelDe, pagamento, primeiroNome } from "../../lib/agenda";
import { lerSessao, limparSessao, sessaoExpirada } from "../../lib/sessao";
import NovoHorario from "../../components/admin/NovoHorario";
import SepararCliente from "../../components/admin/SepararCliente";
import FilaDoSalao from "../../components/admin/FilaDoSalao";
import RemarcarHorario from "../../components/admin/RemarcarHorario";
import BaixaPagamento from "../../components/admin/BaixaPagamento";
import LinhaDoTempo from "../../components/LinhaDoTempo";
import { useVistaAgenda, TrocaVista, FolhaHorario } from "../../components/VistaAgenda";
import FolhaCliente from "../../components/admin/FolhaCliente";
import { whatsCliente, msgBoasVindas } from "../../lib/mensagens";
import MenuApp from "../../components/MenuApp";
import FotoPerfil from "../../components/FotoPerfil";
import { useTema } from "../../components/TemaSazonal";
import { useAlertas, useResumoDoDia, BotaoSino, FolhaAlertas, ModalResumo, ConviteAvisos } from "../../components/admin/Alertas";
import { IconeCalendario, IconeConversa, IconeMais, IconeBusca, IconeRecibo, IconeCheck, IlustracaoServico, IconeHistorico, IconeClientes, IconeGrafico, IconeSalao, IconeBrilho, IconeUsuario, IconePromocao, IconeCurso, IconeCoroa } from "../../components/Icones";
import Vazio from "../../components/Vazio";

const ICONE = { aplicacao: "fibra", manutencao: "manutencao" };
const diaDe = (d) => new Intl.DateTimeFormat("en-CA", { timeZone: FUSO }).format(new Date(d));
const curta = (d) => new Date(d).toLocaleDateString("pt-BR", { timeZone: FUSO, day: "2-digit", month: "short" }).replace(".", "");
const dataDia = (iso) => new Date(`${iso}T12:00:00-03:00`).toLocaleDateString("pt-BR", { timeZone: FUSO, day: "numeric", month: "long" });
const anoMes = (d) => (d ? new Date(`${String(d).slice(0, 10)}T12:00:00-03:00`).toLocaleDateString("pt-BR", { month: "short", year: "numeric" }).replace(".", "").replace(" de ", "/") : "—");
const ORDENS = { frequentes: "Mais frequentes", antigas: "Mais antigas", nome: "A–Z" };
const whats = (cel, texto) => `https://wa.me/55${String(cel).replace(/\D/g, "")}?text=${encodeURIComponent(texto)}`;

function rotuloDia(iso) {
  const hoje = hojeISO();
  if (iso === hoje) return "Hoje";
  if (iso === somaDias(hoje, 1)) return "Amanhã";
  if (iso === somaDias(hoje, -1)) return "Ontem";
  return dataLonga(`${iso}T12:00:00-03:00`);
}

// ações possíveis em cada status (o servidor confere de novo)
const ACOES = {
  aguardando_sinal: [
    { para: "confirmado", texto: "Sinal recebido", forte: true },
    { para: "cancelado", texto: "Cancelar", perigo: true },
  ],
  confirmado: [
    { para: "concluido", texto: "Concluir atendimento", forte: true },
    { para: "aguardando_sinal", texto: "Voltar para aguardando" },
    { para: "cancelado", texto: "Cancelar", perigo: true },
  ],
  aguardando_confirmacao: [
    { para: "confirmado", texto: "Código conferido", forte: true },
    { para: "cancelado", texto: "Cancelar", perigo: true },
  ],
  concluido: [{ para: "confirmado", texto: "Reabrir" }],
  cancelado: [{ para: "aguardando_sinal", texto: "Reativar horário" }],
};

// sem sinal, não existe "aguardando sinal": reativar volta direto para confirmado
const acoesDe = (a) =>
  (ACOES[a.status] || [])
    .filter((x) => !(x.para === "aguardando_sinal" && a.status === "confirmado" && !(Number(a.sinal) > 0)))
    .map((x) => (x.para === "aguardando_sinal" && a.status === "cancelado" && !(Number(a.sinal) > 0) ? { ...x, para: "confirmado" } : x));

const ola = (salao, nome) => `Oi, ${primeiroNome(nome)}! Aqui é ${salao.contato !== salao.nome ? `a ${salao.contato}, da ` : "a equipe da "}${salao.nome}.`;

function msgSinal(salao, a, origem) {
  return [
    ola(salao, a.cliente_nome),
    `Seu horário de ${a.servico_nome} está reservado para ${dataLonga(a.inicio)}, às ${hora(a.inicio)}.`,
    `Para confirmar, falta o sinal de ${real(a.sinal)} via Pix. Chave: ${salao.pix.exibicao || salao.pix.chave}.`,
    `Seu recibo: ${origem}/recibo/${a.codigo}`,
  ].join("\n");
}

function msgCodigo(salao, a, origem) {
  return [
    ola(salao, a.cliente_nome),
    `Recebemos seu agendamento de ${a.servico_nome} para ${dataLonga(a.inicio)}, às ${hora(a.inicio)}.`,
    `Para confirmar, me responda aqui com o código que apareceu no app (começa com TD-). Ele também está no seu recibo: ${origem}/recibo/${a.codigo}`,
  ].join("\n");
}

function msgManutencao(salao, c, origem) {
  const m = c.manutencao;
  const quando = m.dias_restantes < 0 ? `venceu em ${dataDia(m.proxima)}` : `vence em ${dataDia(m.proxima)}`;
  return [
    ola(salao, c.nome),
    `Sua manutenção${salao.slug === "rica" ? " da fibra" : ""} ${quando}. Vamos garantir seu horário?`,
    `Agende pelo app: ${origem}/agendar?servico=manutencao`,
  ].join("\n");
}

function IconeX() { return <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.25" strokeLinecap="round" aria-hidden="true"><path d="M6 6l12 12M18 6L6 18" /></svg>; }

const celTexto = (n) => (celularProvisorio(n) ? "Sem celular" : celularFormatado(n));

function Item({ a, aberto, alternar, mudar, ocupado, origem, comEquipe, aoRemarcar, aoAddCelular, aoSeparar }) {
  const salao = useSalao();
  const [confirmarCancelar, setConfirmarCancelar] = useState(false);
  const st = STATUS[a.status];
  const pag = pagamento(a, real);
  const rapidas = acoesDe(a);
  const principal = rapidas.find((x) => x.forte);
  const podeDeslizar = !a.demo && !aberto && !!principal && rapidas.some((x) => x.perigo);
  const [dx, setDx] = useState(0);
  const [arrastando, setArrastando] = useState(false);
  const [armar, setArmar] = useState(false);
  const toque = useRef(null);
  const ABERTO = -168;
  const iniciar = (e) => { if (!podeDeslizar || ocupado) return; const t = e.touches[0]; toque.current = { x: t.clientX, y: t.clientY, base: dx, eixo: null }; };
  const mover = (e) => {
    const c = toque.current; if (!c) return;
    const t = e.touches[0]; const mx = t.clientX - c.x; const my = t.clientY - c.y;
    if (!c.eixo) { if (Math.abs(mx) < 8 && Math.abs(my) < 8) return; c.eixo = Math.abs(mx) > Math.abs(my) ? "x" : "y"; if (c.eixo === "x") setArrastando(true); }
    if (c.eixo !== "x") return;
    setDx(Math.max(ABERTO - 24, Math.min(0, c.base + mx)));
  };
  const soltar = () => {
    const c = toque.current; toque.current = null;
    if (!c || c.eixo !== "x") return;
    setArrastando(false); c.moveu = true; ultimo.current = Date.now();
    const alvo = dx < ABERTO / 2 ? ABERTO : 0;
    setDx(alvo); if (alvo === 0) setArmar(false);
    if (alvo === ABERTO && navigator.vibrate) try { navigator.vibrate(8); } catch {}
  };
  const ultimo = useRef(0);
  const clicar = () => { if (Date.now() - ultimo.current < 350) return; if (dx !== 0) { setDx(0); setArmar(false); return; } alternar(); };
  return (
    <li className={`ag-item ${aberto ? "aberto" : ""} ag-${a.status}`} data-chave={a.codigo}>
      <div className={`ag-desliza ${dx !== 0 ? "ativo" : ""}`}>
      {podeDeslizar && dx !== 0 && (
        <div className="ag-rapidas" aria-hidden={dx === 0}>
          <button type="button" className="rap-ok" disabled={ocupado} onClick={() => { setDx(0); mudar(a.codigo, principal.para); }}>
            <IconeCheck stroke="currentColor" width="20" height="20" />
            {principal.para === "concluido" ? "Concluir" : principal.para === "confirmado" ? "Confirmar" : principal.texto}
          </button>
          <button type="button" className={`rap-x ${armar ? "armada" : ""}`} disabled={ocupado} onClick={() => (armar ? (setDx(0), setArmar(false), mudar(a.codigo, "cancelado")) : setArmar(true))}>
            <IconeX />
            {armar ? "Tocar de novo" : "Cancelar"}
          </button>
        </div>
      )}
      <button type="button" className="ag-linha" onClick={clicar} aria-expanded={aberto}
        onTouchStart={iniciar} onTouchMove={mover} onTouchEnd={soltar} onTouchCancel={soltar}
        style={dx !== 0 || arrastando ? { transform: `translateX(${dx}px)`, transition: arrastando ? "none" : undefined } : undefined}>
        <span className="ag-hora">
          {hora(a.inicio)}
          <small>até {hora(a.fim)}</small>
        </span>
        <span className="ag-texto">
          <strong>{a.cliente_nome}</strong>
          <small>
            {a.servico_nome}
            {comEquipe && a.profissional_nome && <span className="ag-prof"> · com {primeiroNome(a.profissional_nome)}</span>}
            {a.demo && <em className="selo-exemplo">exemplo</em>}
          </small>
        </span>
        <span className={`chip ${st.classe}`}>{st.texto}</span>
      </button>
      </div>
      {aberto && (
        <div className="ag-detalhe">
          <dl className="ag-dados">
            <div><dt>Celular</dt><dd className={celularProvisorio(a.cliente_celular) ? "sem-celular" : undefined}>{celTexto(a.cliente_celular)}</dd></div>
            <div><dt>Valor</dt><dd>{real(a.valor)}</dd></div>
            {Number(a.sinal) > 0 && <div><dt>Sinal</dt><dd>{real(a.sinal)}</dd></div>}
            <div><dt>Recibo</dt><dd>{a.codigo}</dd></div>
            {a.status === "aguardando_confirmacao" && a.codigo_confirmacao && (
              <div className="ag-pag ag-codigo">
                <dt>Código da cliente</dt>
                <dd><strong>{a.codigo_confirmacao}</strong> · confirme quando ela mandar este código do celular {celularFormatado(a.cliente_celular)}</dd>
              </div>
            )}
            <div className="ag-pag"><dt>Pagamento</dt><dd className={pag.ok ? "pag-ok" : pag.ok === false ? "pag-pendente" : ""}>{pag.texto}</dd></div>
          </dl>
          <div className="ag-acoes">
            {acoesDe(a).map((x) =>
              x.perigo ? (
                <button
                  key={x.para}
                  type="button"
                  className={`acao acao-perigo ${confirmarCancelar ? "armada" : ""}`}
                  disabled={ocupado}
                  onClick={() => (confirmarCancelar ? mudar(a.codigo, x.para) : setConfirmarCancelar(true))}
                >
                  {confirmarCancelar ? "Toque de novo para cancelar" : x.texto}
                </button>
              ) : (
                <button
                  key={x.para}
                  type="button"
                  className={`acao ${x.forte ? "acao-forte" : ""}`}
                  disabled={ocupado}
                  onClick={() => mudar(a.codigo, x.para)}
                >
                  {x.forte && <IconeCheck stroke="currentColor" width="18" height="18" />}
                  {x.texto}
                </button>
              )
            )}
          </div>
          {aoRemarcar && ["aguardando_sinal", "aguardando_confirmacao", "confirmado"].includes(a.status) && (
            <div className="ag-acoes">
              <button type="button" className="acao" disabled={ocupado} onClick={() => aoRemarcar(a)}>
                <IconeCalendario width="18" height="18" stroke="currentColor" /> Remarcar
              </button>
            </div>
          )}
          <div className="ag-links">
            {a.demo ? <span className="ag-links-off">WhatsApp desligado nos exemplos</span> : celularProvisorio(a.cliente_celular) ? <button type="button" className="ag-link-botao" onClick={() => aoAddCelular?.(a)}>
              <IconeConversa width="18" height="18" /> Adicionar celular
            </button> : <a href={whats(a.cliente_celular, a.status === "aguardando_sinal" ? msgSinal(salao, a, origem) : ola(salao, a.cliente_nome))} target="_blank" rel="noopener">
              <IconeConversa width="18" height="18" /> WhatsApp
            </a>}
            {aoSeparar && celularProvisorio(a.cliente_celular) && !a.demo && (
              <button type="button" className="ag-link-botao" onClick={() => aoSeparar(a)}>Separar cliente</button>
            )}
            <a href={`/recibo/${a.codigo}/pdf`} target="_blank" rel="noopener">
              <IconeRecibo width="18" height="18" /> Recibo PDF
            </a>
          </div>
        </div>
      )}
    </li>
  );
}

function Cliente({ c, aberto, alternar, liberar, agendarPara, editar, gerarAcesso, origem }) {
  const salao = useSalao();
  const [confirmar, setConfirmar] = useState(false);
  const [convite, setConvite] = useState(null);
  const pedirAcesso = async (fn) => {
    const cod = await fn(c.celular);
    if (cod) setConvite(cod);
    setConfirmar(false);
  };
  const conta = !c.tem_conta ? "Sem conta no app" : c.verificado ? "Conta verificada" : "Conta criada";
  const nv = nivelDe(c.nivel, salao);
  return (
    <li className={`cl-item vidro ${aberto ? "aberto" : ""}`} data-chave={c.celular}>
      <button type="button" className="cl-linha" onClick={alternar} aria-expanded={aberto}>
        <span className="avatar avatar-p" aria-hidden="true"><span>{c.nome[0]}</span></span>
        <span className="cl-texto">
          <strong>{c.nome}{c.demo && <em className="selo-exemplo">exemplo</em>}</strong>
          <small>{c.atendimentos} {c.atendimentos === 1 ? "atendimento" : "atendimentos"} · desde {anoMes(c.cliente_desde)}</small>
        </span>
        {celularProvisorio(c.celular) ? <span className="chip chip-sem-celular">Sem celular</span> : c.nivel !== "nova" && <span className={`chip ${nv.classe}`}>{c.nivel === "ouro" ? "Ouro" : "Prata"}</span>}
      </button>
      {aberto && (
        <div className="cl-detalhe">
          <dl className="ag-dados">
            <div><dt>Último</dt><dd>{c.ultimo ? curta(c.ultimo) : "—"}</dd></div>
            <div><dt>Próximo</dt><dd>{c.proximo ? `${curta(c.proximo)} · ${hora(c.proximo)}` : "—"}</dd></div>
            <div><dt>Manutenção</dt><dd>{c.manutencao ? dataDia(c.manutencao.proxima) : "—"}</dd></div>
            <div><dt>Celular</dt><dd className={celularProvisorio(c.celular) ? "sem-celular" : undefined}>{celTexto(c.celular)}</dd></div>
            <div><dt>Total pago</dt><dd className="pag-ok">{real(c.pago)}</dd></div>
            <div><dt>Nível</dt><dd>{nv.texto}</dd></div>
            <div><dt>App</dt><dd>{conta}</dd></div>
            {c.aniversario && <div><dt>Aniversário</dt><dd>{dataDia(String(c.aniversario).slice(0, 10)).replace(/ de \d{4}$/, "")}</dd></div>}
            {c.observacoes && <div className="ag-pag"><dt>Observações</dt><dd>{c.observacoes}</dd></div>}
          </dl>
          <div className="ag-acoes">
            <button type="button" className="acao acao-forte" onClick={() => agendarPara(c)}>
              <IconeMais stroke="currentColor" width="18" height="18" /> Agendar para ela
            </button>
            <button type="button" className={celularProvisorio(c.celular) ? "acao acao-forte" : "acao"} onClick={() => editar(c)}>{celularProvisorio(c.celular) ? "Adicionar celular" : "Editar cadastro"}</button>
            {convite && !c.demo ? (
              <a className="acao acao-forte" href={whatsCliente(c.celular, msgBoasVindas(salao, c, convite, origem))} target="_blank" rel="noopener">
                <IconeConversa stroke="currentColor" width="18" height="18" /> Enviar link de acesso
              </a>
            ) : c.tem_conta ? (
              <button
                type="button"
                className={`acao ${confirmar ? "armada" : ""}`}
                onClick={() => (confirmar ? pedirAcesso(liberar) : setConfirmar(true))}
              >
                {confirmar ? "Toque de novo para liberar" : "Liberar nova senha"}
              </button>
            ) : !c.demo && (
              <button type="button" className="acao" onClick={() => pedirAcesso(gerarAcesso)}>
                {c.convite_pendente ? "Reenviar acesso ao app" : "Enviar acesso ao app"}
              </button>
            )}
          </div>
          <div className="ag-links">
            {c.demo ? <span className="ag-links-off">WhatsApp desligado nos exemplos</span> : celularProvisorio(c.celular) ? <span className="ag-links-off">WhatsApp liberado quando o celular for cadastrado</span> : <>
            <a href={whats(c.celular, ola(salao, c.nome))} target="_blank" rel="noopener">
              <IconeConversa width="18" height="18" /> WhatsApp
            </a>
            {c.manutencao && (
              <a href={whats(c.celular, msgManutencao(salao, c, origem))} target="_blank" rel="noopener">
                Lembrar manutenção
              </a>
            )}
            </>}
          </div>
        </div>
      )}
    </li>
  );
}

function ConfirmacaoConta({ c, decidir }) {
  const [recusar, setRecusar] = useState(false);
  const [ocupado, setOcupado] = useState(false);
  const agir = async (aprovar) => { setOcupado(true); await decidir(c.celular, aprovar); setOcupado(false); };
  const outroNome = c.nome_no_salao && c.nome_no_salao.trim().toLowerCase() !== c.nome.trim().toLowerCase();
  return (
    <li className="conf vidro" data-chave={`conf-${c.celular}`}>
      <div className="conf-topo">
        <span>
          <strong>{c.nome}</strong>
          <small>{celularFormatado(c.celular)} · conta criada {curta(c.criado_em)}</small>
        </span>
        <span className="conf-codigo">{c.codigo}</span>
      </div>
      <p className="conf-info">
        {c.pedida_em ? `Disse que enviou o código em ${curta(c.pedida_em)} às ${hora(c.pedida_em)}.` : "Ainda não enviou o código."}
        {outroNome && <> No salão esse número está como <strong>{c.nome_no_salao}</strong>.</>}
        {c.atendimentos > 0 && <> {c.atendimentos} {c.atendimentos === 1 ? "atendimento" : "atendimentos"} no histórico.</>}
      </p>
      <a className="botao-linha conf-conferir" href={`https://wa.me/55${c.celular}`} target="_blank" rel="noopener">
        <IconeConversa width="20" height="20" /> Conferir a conversa no WhatsApp
      </a>
      <p className="conf-dica">Se a mensagem com o código {c.codigo} veio desta conversa, o número é dela.</p>
      <div className="mt-acoes">
        <button type="button" className="acao acao-forte" disabled={ocupado} onClick={() => agir(true)}>
          <IconeCheck stroke="currentColor" width="18" height="18" /> Confirmar
        </button>
        <button type="button" className={`acao acao-perigo ${recusar ? "armada" : ""}`} disabled={ocupado} onClick={() => (recusar ? agir(false) : setRecusar(true))}>
          {recusar ? "Toque de novo: tirar acesso" : "Recusar"}
        </button>
      </div>
    </li>
  );
}

export default function Painel() {
  const salao = useSalao();
  const router = useRouter();
  const [sessao, setSessao] = useState(null);
  const [dados, setDados] = useState(null);
  const [erro, setErro] = useState("");
  const [aba, setAba] = useState("agenda");
  const [maisGer, setMaisGer] = useState(false);
  const [remarcando, setRemarcando] = useState(null);
  const [offline, setOffline] = useState(null);
  const [aberto, setAberto] = useState(null);
  const [ocupado, setOcupado] = useState(false);
  const [anteriores, setAnteriores] = useState(false);
  const [busca, setBusca] = useState("");
  const [soSemCel, setSoSemCel] = useState(false);
  const [ordem, setOrdem] = useState("frequentes");
  const [limpar, setLimpar] = useState(false);
  const [verAlertas, setVerAlertas] = useState(false);
  const [travado, setTravado] = useState(null);
  const [filtroProf, setFiltroProf] = useState(null);
  const [vista, setVista] = useVistaAgenda("admin");
  const [detalhe, setDetalhe] = useState(null);
  const [bemvinda, setBemvinda] = useState(false);
  useEffect(() => {
    if (new URLSearchParams(window.location.search).get("bemvinda")) {
      setBemvinda(true);
      window.history.replaceState(null, "", "/admin");
    }
  }, []);
  const tema = useTema();
  const alertas = useAlertas(dados);
  const resumoDia = useResumoDoDia(alertas.lista, Boolean(dados));

  function irPara({ aba: destino, chave, href }) {
    setVerAlertas(false);
    if (href) {
      resumoDia.fechar();
      return router.push(href);
    }
    resumoDia.fechar();
    setAba(destino);
    setAberto(chave);
    setTimeout(() => document.querySelector(`[data-chave="${chave}"]`)?.scrollIntoView({ behavior: "smooth", block: "center" }), 120);
  }
  const abrirAlertas = () => {
    resumoDia.fechar();
    setVerAlertas(true);
    alertas.marcarVistos();
  };
  const [novo, setNovo] = useState(null);
  const [fichaCliente, setFichaCliente] = useState(null);
  const [separando, setSeparando] = useState(null);
  const [aviso, setAviso] = useState("");
  const [origem, setOrigem] = useState("");

  const sairPorSessao = useCallback(() => {
    limparSessao("admin");
    router.replace("/admin/entrar");
  }, [router]);

  const carregar = useCallback(
    (token) =>
      Promise.all([
        rpc("admin_painel", { p_token: token }),
        rpc("admin_curso_novas", { p_token: token }).catch(() => 0),
        rpc("admin_confirmacoes", { p_token: token }).catch(() => []),
        rpc("admin_equipe", { p_token: token }).catch(() => null),
      ])
        .then(([d, novas, conf, eq]) => {
          const novo = { ...d, curso_novas: novas || 0, confirmacoes: conf || [], equipe: eq?.equipe || [], limite_equipe: eq?.limite || 1 };
          setDados(novo);
          guardarCache("admin", novo);
          setOffline(null);
          setErro("");
        })
        .catch((e) => {
          if (sessaoExpirada(e)) return sairPorSessao();
          const c = lerCache("admin");
          if (c) { setDados(c.dados); setOffline(c.t); } else setErro("Não foi possível carregar o painel. Verifique a internet.");
        }),
    [sairPorSessao]
  );

  useEffect(() => {
    setOrigem(window.location.origin);
    const s = lerSessao("admin");
    if (!s?.token) {
      router.replace("/admin/entrar");
      return;
    }
    setSessao(s);
    carregar(s.token);
    if (new URLSearchParams(window.location.search).get("novo") === "1") {
      setNovo({});
      window.history.replaceState(null, "", "/admin");
    }
    const atualizar = () => document.visibilityState === "visible" && carregar(s.token);
    const voltou = () => carregar(s.token);
    document.addEventListener("visibilitychange", atualizar);
    window.addEventListener("online", voltou);
    return () => { document.removeEventListener("visibilitychange", atualizar); window.removeEventListener("online", voltou); };
  }, [router, carregar]);

  useEffect(() => {
    if (!aviso) return;
    const t = setTimeout(() => setAviso(""), 3200);
    return () => clearTimeout(t);
  }, [aviso]);

  const [baixa, setBaixa] = useState(null);
  const [aceitas, setAceitas] = useState(null);
  async function mudar(codigo, status) {
    if (status === "concluido") {
      const alvo = dados.agendamentos.find((x) => x.codigo === codigo);
      if (alvo && !alvo.demo) {
        rpc("admin_recebimentos", { p_token: sessao.token }).then((x) => x.ok && setAceitas(x.recebimentos.formas)).catch(() => {});
        setBaixa(alvo);
        return;
      }
    }
    setOcupado(true);
    try {
      const r = await rpc("admin_status", { p_token: sessao.token, p_codigo: codigo, p_status: status });
      if (!r.ok) setAviso(r.erro);
      else {
        setAviso({ confirmado: "Horário confirmado", concluido: "Atendimento concluído", cancelado: "Horário cancelado", aguardando_sinal: "Horário aguardando sinal" }[status]);
        await carregar(sessao.token);
      }
    } catch (e) {
      sessaoExpirada(e) ? sairPorSessao() : setAviso("Sem conexão. Tente de novo.");
    }
    setOcupado(false);
  }

  async function decidirConta(celular, aprovar) {
    try {
      const r = await rpc("admin_conta_confirmar", { p_token: sessao.token, p_celular: celular, p_aprovar: aprovar });
      setAviso(r.ok ? (aprovar ? "Conta confirmada: ela já vê o histórico." : "Acesso retirado. Se for a dona do número, envie o link de acesso.") : r.erro);
      if (r.ok) carregar(sessao.token);
    } catch (e) {
      sessaoExpirada(e) ? sairPorSessao() : setAviso("Sem conexão. Tente de novo.");
    }
  }

  async function gerarAcesso(celular) {
    try {
      const r = await rpc("admin_cliente_convite", { p_token: sessao.token, p_celular: celular });
      if (!r.ok) { setAviso(r.erro); return null; }
      setAviso("Link pronto: toque em Enviar link de acesso.");
      return r.convite;
    } catch (e) {
      sessaoExpirada(e) ? sairPorSessao() : setAviso("Sem conexão. Tente de novo.");
      return null;
    }
  }

  async function liberar(celular) {
    try {
      const r = await rpc("admin_liberar_senha", { p_token: sessao.token, p_celular: celular });
      setAviso(r.ok ? "Senha liberada: envie o link de acesso para ela criar outra." : r.erro);
      if (r.ok) { carregar(sessao.token); return r.convite; }
      return null;
    } catch (e) {
      sessaoExpirada(e) ? sairPorSessao() : setAviso("Sem conexão. Tente de novo.");
    }
  }

  async function limparExemplos() {
    try {
      const r = await rpc("admin_limpar_exemplos", { p_token: sessao.token });
      setAviso(`${r.removidos} agendamentos de exemplo removidos`);
      setLimpar(false);
      carregar(sessao.token);
    } catch (e) {
      setAviso(sessaoExpirada(e) ? "Só o acesso Master pode remover os exemplos." : "Sem conexão. Tente de novo.");
    }
  }

  const vis = useMemo(() => {
    if (!dados) return null;
    const agora = Date.now();
    const hoje = hojeISO();
    const lista = dados.agendamentos;
    const daAgenda = filtroProf ? lista.filter((a) => a.profissional_id === filtroProf) : lista;
    const futuros = daAgenda.filter((a) => diaDe(a.inicio) >= hoje && a.status !== "cancelado");
    const passados = daAgenda.filter((a) => diaDe(a.inicio) < hoje).reverse();
    const agrupar = (l) => {
      const g = new Map();
      l.forEach((a) => { const k = diaDe(a.inicio); if (!g.has(k)) g.set(k, []); g.get(k).push(a); });
      return [...g.entries()];
    };
    const sinais = lista.filter((a) => ["aguardando_sinal", "aguardando_confirmacao"].includes(a.status) && new Date(a.fim).getTime() > agora);
    const manut = dados.clientes
      .filter((c) => c.manutencao)
      .sort((x, y) => x.manutencao.dias_restantes - y.manutencao.dias_restantes);
    const termo = busca.trim().toLowerCase();
    const filtradas = soSemCel ? dados.clientes.filter((c) => celularProvisorio(c.celular)) : termo
      ? dados.clientes.filter((c) => c.nome.toLowerCase().includes(termo) || c.celular.includes(termo.replace(/\D/g, "") || "§"))
      : dados.clientes;
    const clientes = [...filtradas].sort((x, y) =>
      ordem === "frequentes" ? y.atendimentos - x.atendimentos || Number(y.pago) - Number(x.pago)
      : ordem === "antigas" ? String(x.cliente_desde).localeCompare(String(y.cliente_desde))
      : x.nome.localeCompare(y.nome, "pt-BR"));
    return {
      dias: agrupar(futuros),
      passados: agrupar(passados),
      sinais,
      manut,
      vencendo: manut.filter((c) => c.manutencao.dias_restantes <= 5 && !c.proximo).length,
      clientes,
    };
  }, [dados, busca, ordem, filtroProf, soSemCel]);
  const semCelTotal = dados ? dados.clientes.filter((c) => celularProvisorio(c.celular)).length : 0;

  if (!dados || !vis) {
    return (
      <div className="app app-admin">
        <main className="tela">{erro ? <p className="erro">{erro}</p> : <Esqueleto />}</main>
      </div>
    );
  }

  const { eu, resumo } = dados;
  const pctRecebido = Number(resumo.previsto_mes) > 0 ? Math.min(100, Math.round((Number(resumo.recebido_mes) / Number(resumo.previsto_mes)) * 100)) : 0;
  const ativas = dados.equipe.filter((q) => q.ativo);
  const comEquipe = ativas.length > 1;
  const alternar = (k) => setAberto((v) => (v === k ? null : k));

  return (
    <div className="app app-admin">
      <header className="adm-topo">
        <div className="eqp-marca">
          <FotoPerfil sessao="admin" nome={eu.nome} tamanho={48} editavel={eu.papel !== "master"} />
          <div>
          <p className="c-saudacao">{tema === "natal" ? `Boas festas · Painel ${salao.nome}` : `Painel ${salao.nome}`}</p>
          <h1>
            Olá, {primeiroNome(eu.nome)}
            {eu.papel === "master" && <span className="selo selo-master">Master</span>}
          </h1>
          </div>
        </div>
        <div className="adm-topo-acoes">
          {eu.papel === "master" && <Link href="/master" className="adm-empresas">Empresas</Link>}
          <BotaoSino novos={alertas.novos} aoAbrir={abrirAlertas} />
        </div>
      </header>

      <main className="tela">
        {sessao?.token && <ConviteAvisos token={sessao.token} />}
        {resumo.exemplos > 0 && (
          <div className="aviso-demo">
            <p>
              <strong>Simulação ativa.</strong> {resumo.exemplos} agendamentos de exemplo, marcados com “exemplo”. Eles não
              ocupam vagas reais e os botões de WhatsApp ficam desligados neles.
            </p>
            {eu.papel === "master" && (
              <button type="button" className={`acao acao-perigo ${limpar ? "armada" : ""}`} onClick={() => (limpar ? limparExemplos() : setLimpar(true))}>
                {limpar ? "Toque de novo para remover tudo" : "Remover dados de exemplo"}
              </button>
            )}
          </div>
        )}

        <AvisoOffline desde={offline} aoTentar={() => sessao?.token && carregar(sessao.token)} />
        <section className="kpis" aria-label="Resumo">
          <div className="kpi vidro kpi-hero">
            <span>Recebido no mês</span>
            <strong className="kpi-valor">{real(resumo.recebido_mes)}</strong>
            <div className="kpi-barra" role="img" aria-label={`${pctRecebido}% da previsão do mês`}>
              <i style={{ width: `${pctRecebido}%` }} />
            </div>
            <small>{pctRecebido}% da previsão · previsto {real(resumo.previsto_mes)}</small>
          </div>
          <div className="kpi vidro">
            <span>Hoje</span>
            <strong>{resumo.hoje}</strong>
            <small>{resumo.hoje === 1 ? "atendimento" : "atendimentos"}</small>
          </div>
          <button type="button" className={`kpi vidro ${resumo.pendentes ? "kpi-alerta" : ""}`} onClick={() => setAba("sinais")}>
            <span>Sinais pendentes</span>
            <strong>{resumo.pendentes}</strong>
            <small>aguardando Pix</small>
          </button>
        </section>

        {(vis.sinais.filter((a) => !a.demo).length > 0 || vis.vencendo > 0) && (
          <section className="td-premium-card" aria-label="Precisa da sua atenção">
            <h2>Precisa da sua atenção</h2>
            {vis.sinais.filter((a) => !a.demo).length > 0 && (
              <button type="button" className="td-action" onClick={() => setAba("sinais")}><IconeRecibo width="24" height="24" /><span>{vis.sinais.filter((a) => !a.demo).length} {vis.sinais.filter((a) => !a.demo).length === 1 ? "reserva aguardando" : "reservas aguardando"} confirmação<small>Conferir sinais e códigos</small></span></button>
            )}
            {vis.vencendo > 0 && (
              <button type="button" className="td-action" onClick={() => setAba("manut")}><IconeCheck width="24" height="24" /><span>{vis.vencendo} {vis.vencendo === 1 ? "cliente próxima" : "clientes próximas"} da manutenção<small>Revisar oportunidades de retorno</small></span></button>
            )}
          </section>
        )}
        <FilaDoSalao token={sessao.token} />
        <Primeiros nome={primeiroNome(eu.nome)} bemvinda={bemvinda} />
        <CartaoPlano token={sessao.token} soAlerta />
        <VisitasDoSalao token={sessao.token} />

        <section className="gerenciar" aria-labelledby="ger-titulo">
          <h2 id="ger-titulo" className="gerenciar-titulo">Gerenciar</h2>
          <div className={`gerenciar-grade ${maisGer ? "" : "ger-recolhido"}`}>
            {[
              { href: "/admin/experiencia", titulo: "Gestão da experiência", sub: "EMPRESA · Fichas, fotos, clube e performance", Ic: IconeHistorico, destaque: true },
              { href: "/admin/crescimento", titulo: "Central de crescimento", sub: "Clientes, estoque, encaixes e vitrine", Ic: IconeClientes, destaque: true },
              { href: "/admin/resultados", titulo: "Resultados do mês", sub: "Lucro, despesas, perdas e alertas", Ic: IconeGrafico, destaque: true },
              { href: "/admin/salao", titulo: "Meu salão", sub: "Fotos, cores, Pix", Ic: IconeSalao },
              { href: "/admin/anamnese", titulo: "Ficha e termo", sub: "Anamnese e consentimento", Ic: IconeHistorico, oculto: !temRecurso(salao, "anamnese") },
              { href: "/admin/recebimentos", titulo: "Recebimentos", sub: "Sinal e formas de pagamento", Ic: IconeRecibo },
              { href: "/admin/servicos", titulo: "Serviços", sub: "Preços e ofertas", Ic: IconeBrilho },
              { href: "/admin/equipe", titulo: "Equipe", sub: `${ativas.length} de ${dados.limite_equipe}`, Ic: IconeUsuario },
              { href: "/admin/promocoes", titulo: "Promoções", sub: "Com data", Ic: IconePromocao, recurso: "promocoes", liberado: temRecurso(salao, "promocoes") },
              { href: "/admin/curso", titulo: "Curso e Rede", sub: dados.curso_novas ? `${dados.curso_novas} ${dados.curso_novas === 1 ? "nova" : "novas"}` : "Turmas", Ic: IconeCurso, recurso: "curso", liberado: temRecurso(salao, "curso") || temRecurso(salao, "rede"), n: dados.curso_novas },
              { href: "/admin/plano", titulo: "Meu plano", sub: NOME_PLANO[salao.plano] || "", Ic: IconeCoroa },
            ].filter((g) => !g.oculto && (maisGer || g.destaque)).map((g, i, todos) => {
              const travado = g.liberado === false;
              const comuns = todos.filter((x) => !x.destaque).length;
              const sozinho = !g.destaque && i === todos.length - 1 && comuns % 2 === 1;
              const corpo = (
                <>
                  <span className="ger-arte" aria-hidden="true"><g.Ic width="26" height="26" /></span>
                  <span className="ger-texto">
                    <strong>{g.titulo}</strong>
                    <small>{travado ? `Plano ${NOME_PLANO[RECURSOS[g.recurso]?.plano] || ""}` : g.sub}</small>
                  </span>
                  {travado ? <span className="ger-cadeado"><IconeCadeado width="14" height="14" /></span> : g.n > 0 && <i className="ger-n">{g.n}</i>}
                </>
              );
              return travado ? (
                <button key={g.href} type="button" className={`ger-item ger-travado ${sozinho ? "ger-largo" : ""}`} onClick={() => setTravado(g.recurso)} aria-label={`${g.titulo}: disponível no plano ${NOME_PLANO[RECURSOS[g.recurso]?.plano] || ""}`}>
                  {corpo}
                </button>
              ) : (
                <Link key={g.href} href={g.href} className={`ger-item ${g.destaque ? "ger-destaque" : ""} ${sozinho ? "ger-largo" : ""}`}>{corpo}</Link>
              );
            })}
          </div>
          <button type="button" className="botao-linha ger-mais" aria-expanded={maisGer} onClick={() => setMaisGer((v) => !v)}>
            {maisGer ? "Mostrar menos" : "Mais opções do salão"}
          </button>
        </section>

        <nav className="segmento" aria-label="Seções">
          {[
            ["agenda", "Agenda", 0],
            ["sinais", "Sinais", vis.sinais.length],
            ["clientes", "Clientes", dados.confirmacoes?.length || 0],
            ["manut", "Manutenção", vis.vencendo],
          ].map(([k, t, n]) => (
            <button key={k} type="button" aria-pressed={aba === k} onClick={() => { setAba(k); setAberto(null); }}>
              {t}
              {n > 0 && <i>{n}</i>}
            </button>
          ))}
        </nav>

        {aba === "agenda" && (
          <section className="adm-secao">
            {comEquipe && (
              <div className="ag-filtro" role="radiogroup" aria-label="Agenda de quem">
                {[{ id: null, nome: "Todas" }, ...ativas].map((q) => (
                  <button key={q.id || "todas"} type="button" role="radio" aria-checked={filtroProf === q.id} onClick={() => { setFiltroProf(q.id); setAberto(null); }}>
                    {q.id ? primeiroNome(q.nome) : q.nome}
                  </button>
                ))}
              </div>
            )}
            <TrocaVista vista={vista} mudar={(x) => { setVista(x); setAberto(null); }} />
            {vista === "linha" && (
              <LinhaDoTempo
                agendamentos={filtroProf ? dados.agendamentos.filter((a) => a.profissional_id === filtroProf) : dados.agendamentos}
                salao={salao}
                equipe={filtroProf ? ativas.filter((q) => q.id === filtroProf) : ativas}
                aoAbrir={(a) => setDetalhe(a.codigo)}
                aoLivre={({ dia, profissional }) => setNovo({ dia, profissional })}
              />
            )}
            {vista === "lista" && vis.dias.length === 0 && <Vazio tipo="agenda" titulo="Agenda livre" acao={{ texto: "Novo horário", onClick: () => setNovo({}) }}>Nenhum horário marcado daqui pra frente.</Vazio>}
            {vista === "lista" && vis.dias.map(([dia, itens]) => (
              <div key={dia} className="ag-dia">
                <h2 className="ag-dia-titulo"><span>{rotuloDia(dia)}</span><small>{itens.length}</small></h2>
                <ul className="ag-lista vidro">
                  {itens.map((a) => (
                    <Item key={a.codigo} a={a} aberto={aberto === a.codigo} alternar={() => alternar(a.codigo)} mudar={mudar} ocupado={ocupado} origem={origem} comEquipe={comEquipe} aoRemarcar={(x) => setRemarcando(x)} aoSeparar={(x) => setSeparando(x)} aoAddCelular={(x) => setFichaCliente({ id: x.conta_id, nome: x.cliente_nome, celular: x.cliente_celular })} />
                  ))}
                </ul>
              </div>
            ))}
            {vista === "lista" && vis.passados.length > 0 && (
              <button type="button" className="botao-linha" onClick={() => setAnteriores((v) => !v)}>
                {anteriores ? "Esconder anteriores" : "Ver horários anteriores"}
              </button>
            )}
            {vista === "lista" && anteriores &&
              vis.passados.map(([dia, itens]) => (
                <div key={dia} className="ag-dia ag-dia-passado">
                  <h2 className="ag-dia-titulo"><span>{rotuloDia(dia)}</span><small>{itens.length}</small></h2>
                  <ul className="ag-lista vidro">
                    {itens.map((a) => (
                      <Item key={a.codigo} a={a} aberto={aberto === a.codigo} alternar={() => alternar(a.codigo)} mudar={mudar} ocupado={ocupado} origem={origem} comEquipe={comEquipe} aoRemarcar={(x) => setRemarcando(x)} aoSeparar={(x) => setSeparando(x)} aoAddCelular={(x) => setFichaCliente({ id: x.conta_id, nome: x.cliente_nome, celular: x.cliente_celular })} />
                    ))}
                  </ul>
                </div>
              ))}
          </section>
        )}

        {aba === "sinais" && (
          <section className="adm-secao">
            {vis.sinais.length === 0 ? (
              <Vazio tipo="ok" titulo="Tudo confirmado">Nenhum sinal pendente.</Vazio>
            ) : (
              <ul className="sinais">
                {vis.sinais.map((a) => (
                  <li key={a.codigo} className={`sinal vidro ${aberto === a.codigo ? "sinal-foco" : ""}`} data-chave={a.codigo}>
                    <div className="sinal-topo">
                      <IlustracaoServico tipo={ICONE[a.servico] || "fibra"} tamanho={40} />
                      <span>
                        <strong>{a.cliente_nome}</strong>
                        <small>{a.servico_nome}</small>
                      </span>
                      <span className="sinal-valor">{a.status === "aguardando_confirmacao" ? "Nova" : real(a.sinal)}</span>
                    </div>
                    <p className="sinal-quando">{dataLonga(a.inicio)} · {hora(a.inicio)} às {hora(a.fim)}</p>
                    {a.status === "aguardando_confirmacao" ? (
                      <>
                        <p className="sinal-codigo">
                          Código <strong>{a.codigo_confirmacao}</strong>
                          <small>Confirme quando ela mandar esse código do celular {celularFormatado(a.cliente_celular)}.</small>
                        </p>
                        {a.confirmacao_pedida_em && <p className="sinal-informado">A cliente avisou que enviou o código. Confira no WhatsApp.</p>}
                        <div className="sinal-acoes">
                          <button type="button" className="botao-ouro" disabled={ocupado} onClick={() => mudar(a.codigo, "confirmado")}>
                            <IconeCheck stroke="currentColor" width="20" height="20" /> Código conferido
                          </button>
                          {a.demo ? (
                            <p className="ag-links-off">Exemplo: WhatsApp desligado</p>
                          ) : (
                            <a className="botao-linha" href={whats(a.cliente_celular, msgCodigo(salao, a, origem))} target="_blank" rel="noopener">
                              <IconeConversa width="20" height="20" /> Pedir o código
                            </a>
                          )}
                        </div>
                      </>
                    ) : (
                      <>
                        {a.pix_informado_em && <p className="sinal-informado">A cliente avisou que enviou o Pix. Confira no banco e confirme.</p>}
                        <div className="sinal-acoes">
                          <button type="button" className="botao-ouro" disabled={ocupado} onClick={() => mudar(a.codigo, "confirmado")}>
                            <IconeCheck stroke="currentColor" width="20" height="20" /> Sinal recebido
                          </button>
                          {a.demo ? (
                            <p className="ag-links-off">Exemplo: WhatsApp desligado</p>
                          ) : (
                            <a className="botao-linha" href={whats(a.cliente_celular, msgSinal(salao, a, origem))} target="_blank" rel="noopener">
                              <IconeConversa width="20" height="20" /> Cobrar pelo WhatsApp
                            </a>
                          )}
                        </div>
                      </>
                    )}
                  </li>
                ))}
              </ul>
            )}
          </section>
        )}

        {aba === "clientes" && (
          <section className="adm-secao">
            {dados.confirmacoes?.length > 0 && (
              <div className="conf-bloco">
                <h2 className="ag-dia-titulo"><span>Aguardando confirmação</span><small>{dados.confirmacoes.length}</small></h2>
                <ul className="conf-lista">
                  {dados.confirmacoes.map((c) => <ConfirmacaoConta key={c.celular} c={c} decidir={decidirConta} />)}
                </ul>
              </div>
            )}
            <button type="button" className="botao-linha nova-cliente" onClick={() => setFichaCliente({})}>
              <IconeMais width="20" height="20" /> Nova cliente
            </button>
            <label className="busca">
              <IconeBusca width="20" height="20" />
              <input value={busca} onChange={(e) => setBusca(e.target.value)} placeholder="Buscar por nome ou celular" aria-label="Buscar cliente" />
            </label>
            <div className="ordenar" role="group" aria-label="Ordenar clientes">
              {Object.entries(ORDENS).map(([k, t]) => (
                <button key={k} type="button" aria-pressed={ordem === k} onClick={() => setOrdem(k)}>{t}</button>
              ))}
            </div>
            {semCelTotal > 0 && (
              <button type="button" className={`chip-filtro ${soSemCel ? "ativo" : ""}`} aria-pressed={soSemCel} onClick={() => setSoSemCel(!soSemCel)}>
                Sem celular ({semCelTotal})
              </button>
            )}
            {!busca && vis.clientes.length > 0 && (
              <p className="cl-resumo">
                {vis.clientes.length} clientes · {vis.clientes.filter((c) => c.nivel === "ouro").length} Ouro ·{" "}
                {vis.clientes.filter((c) => c.nivel === "prata").length} Prata
              </p>
            )}
            {vis.clientes.length === 0 ? (
              <Vazio tipo="clientes" titulo={busca ? "Ninguém encontrada" : "Suas clientes aparecem aqui"}>{busca ? "Confira o nome ou o celular." : "Elas entram na lista depois do primeiro agendamento."}</Vazio>
            ) : (
              <ul className="cl-lista">
                {vis.clientes.map((c) => (
                  <Cliente
                    key={c.celular}
                    c={c}
                    aberto={aberto === c.celular}
                    alternar={() => alternar(c.celular)}
                    liberar={liberar}
                    gerarAcesso={gerarAcesso}
                    editar={(x) => setFichaCliente(x)}
                    agendarPara={(x) => setNovo({ nome: x.nome, celular: x.celular })}
                    origem={origem}
                  />
                ))}
              </ul>
            )}
          </section>
        )}

        {aba === "manut" && (
          <section className="adm-secao">
            {vis.manut.length === 0 ? (
              <Vazio tipo="relogio" titulo="Nenhuma manutenção a vencer">Quando você concluir um atendimento de fibra, a próxima manutenção aparece aqui.</Vazio>
            ) : (
              <ul className="mt-lista">
                {vis.manut.map((c) => {
                  const m = c.manutencao;
                  const p = Math.max(0, Math.min(1, (m.ciclo_dias - m.dias_restantes) / m.ciclo_dias));
                  const estado = m.dias_restantes < 0 ? "atrasada" : m.dias_restantes <= 5 ? "quase" : "ok";
                  return (
                    <li key={c.celular} className={`mt-item vidro mt-${estado} ${aberto === c.celular ? "mt-foco" : ""}`} data-chave={c.celular}>
                      <div className="mt-topo">
                        <span>
                          <strong>{c.nome}{c.demo && <em className="selo-exemplo">exemplo</em>}</strong>
                          <small>Até {dataDia(m.proxima)}</small>
                        </span>
                        <span className="mt-dias">
                          {m.dias_restantes < 0 ? `+${-m.dias_restantes}` : m.dias_restantes}
                          <small>{m.dias_restantes < 0 ? "atrasada" : Math.abs(m.dias_restantes) === 1 ? "dia" : "dias"}</small>
                        </span>
                      </div>
                      <span className="mt-barra" aria-hidden="true"><span style={{ width: `${p * 100}%` }} /></span>
                      {c.proximo ? (
                        <p className="mt-agendada">Já agendada para {curta(c.proximo)} às {hora(c.proximo)}</p>
                      ) : (
                        <div className="mt-acoes">
                          {c.demo ? (
                            <span className="acao acao-off">Lembrar (exemplo)</span>
                          ) : (
                            <a className="acao acao-forte" href={whats(c.celular, msgManutencao(salao, c, origem))} target="_blank" rel="noopener">
                              <IconeConversa stroke="currentColor" width="18" height="18" /> Lembrar
                            </a>
                          )}
                          <button type="button" className="acao" onClick={() => setNovo({ nome: c.nome, celular: c.celular, servico: "manutencao" })}>
                            Agendar
                          </button>
                        </div>
                      )}
                    </li>
                  );
                })}
              </ul>
            )}
          </section>
        )}

      </main>

      {detalhe && (() => {
        const a = dados.agendamentos.find((x) => x.codigo === detalhe);
        return a ? (
          <FolhaHorario aoFechar={() => setDetalhe(null)}>
            <Item a={a} aberto alternar={() => setDetalhe(null)} mudar={mudar} ocupado={ocupado} origem={origem} comEquipe={comEquipe} aoRemarcar={(x) => { setDetalhe(null); setRemarcando(x); }} aoSeparar={(x) => { setDetalhe(null); setSeparando(x); }} aoAddCelular={(x) => { setDetalhe(null); setFichaCliente({ id: x.conta_id, nome: x.cliente_nome, celular: x.cliente_celular }); }} />
          </FolhaHorario>
        ) : null;
      })()}
      <MenuApp quem={{ tipo: "admin" }} aoNovoHorario={() => setNovo({})} />

      {novo && (
        <NovoHorario
          token={sessao.token}
          inicial={novo}
          clientes={dados.clientes}
          aoFechar={() => setNovo(null)}
          aoSalvar={() => carregar(sessao.token)}
        />
      )}

      {baixa && (
        <BaixaPagamento
          token={sessao.token}
          a={baixa}
          aceitas={aceitas}
          aoFechar={() => setBaixa(null)}
          aoSessao={sairPorSessao}
          aoFeito={() => { setBaixa(null); setAviso("Atendimento concluído"); carregar(sessao.token); }}
        />
      )}

      {remarcando && (
        <RemarcarHorario
          token={sessao.token}
          a={remarcando}
          equipe={ativas}
          aoFechar={() => setRemarcando(null)}
          aoFeito={() => carregar(sessao.token)}
        />
      )}

      {separando && (
        <SepararCliente token={sessao.token} a={separando} aoFechar={() => setSeparando(null)} aoFeito={() => { setAviso("Cliente separada"); carregar(sessao.token); }} />
      )}

      {fichaCliente && (
        <FolhaCliente
          token={sessao.token}
          inicial={fichaCliente}
          aoFechar={() => setFichaCliente(null)}
          aoSalvo={() => carregar(sessao.token)}
          aoAgendar={(c) => { setFichaCliente(null); setNovo(c); }}
        />
      )}

      {verAlertas && (
        <FolhaAlertas
          lista={alertas.lista}
          token={sessao.token}
          push={temRecurso(salao, "push")}
          aoTravado={(r) => { setVerAlertas(false); setTravado(r); }}
          aoFechar={() => setVerAlertas(false)}
          aoIr={irPara}
        />
      )}
      {travado && <FolhaPlano recurso={travado} aoFechar={() => setTravado(null)} />}
      {resumoDia.aberto && !verAlertas && temRecurso(salao, "resumo") && (
        <ModalResumo lista={alertas.lista} nome={primeiroNome(eu.nome)} aoFechar={resumoDia.fechar} aoVerTudo={abrirAlertas} />
      )}

      {aviso && <div className="toast" role="status">{aviso}</div>}
    </div>
  );
}
