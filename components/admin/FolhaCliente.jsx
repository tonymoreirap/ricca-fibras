"use client";

import { useEffect, useState } from "react";
import { rpc } from "../../lib/supabase";
import { mascaraCelular, celularFormatado, celularProvisorio } from "../../lib/formato";
import { primeiroNome } from "../../lib/agenda";
import { whatsCliente, msgBoasVindas } from "../../lib/mensagens";
import { useSalao } from "../Empresa";
import { IconeConversa, IconeCalendario } from "../Icones";

// Cadastrar ou editar cliente. Ao salvar, oferece enviar as boas-vindas e agendar.
export default function FolhaCliente({ token, inicial, aoFechar, aoSalvo, aoAgendar }) {
  const salao = useSalao();
  const provisorio = celularProvisorio(inicial?.celular);
  const editando = Boolean(inicial?.celular);
  const [c, setC] = useState({
    nome: inicial?.nome || "",
    celular: inicial?.celular && !provisorio ? mascaraCelular(inicial.celular) : "",
    aniversario: inicial?.aniversario || "",
    observacoes: inicial?.observacoes || "",
  });
  const [erro, setErro] = useState("");
  const [enviando, setEnviando] = useState(false);
  const [pronto, setPronto] = useState(null);
  const [ficha, setFicha] = useState(null);
  useEffect(() => {
    if (!editando || provisorio || !token || inicial?.demo) return;
    rpc("admin_ficha_cliente", { p_token: token, p_celular: inicial.celular })
      .then((x) => x?.ok && x.ativo && setFicha(x))
      .catch(() => {});
  }, [editando, provisorio, token, inicial?.celular, inicial?.demo]);
  const muda = (k) => (e) => setC({ ...c, [k]: k === "celular" ? mascaraCelular(e.target.value) : e.target.value });
  const soNome = provisorio && !c.celular.trim();
  const valido = c.nome.trim().length >= 2 && (soNome || c.celular.replace(/\D/g, "").length >= 10);

  async function salvar() {
    setEnviando(true);
    setErro("");
    try {
      if (soNome) {
        const t = await rpc("admin_cliente_renomear", { p_token: token, p_celular: inicial.celular, p: { id: inicial.id || null, nome: c.nome, aniversario: c.aniversario, observacoes: c.observacoes } });
        if (!t.ok) throw new Error(t.erro);
        setPronto({ nome: c.nome.trim(), celular: inicial.celular, convite: null, semCelular: true });
        aoSalvo?.();
        setEnviando(false);
        return;
      }
      const novo = c.celular.replace(/\D/g, "");
      if (provisorio) {
        const t = await rpc("admin_cliente_celular", { p_token: token, p_antigo: inicial.celular, p_novo: novo });
        if (!t.ok) throw new Error(t.erro);
      }
      const r = await rpc("admin_cliente_salvar", { p_token: token, p: { ...c, celular: novo } });
      if (!r.ok) throw new Error(r.erro);
      setPronto({ ...r.cliente, convite: r.convite });
      aoSalvo?.();
    } catch (e) {
      setErro(e.message);
    }
    setEnviando(false);
  }

  return (
    <div className="folha-fundo" onClick={aoFechar}>
      <div className="folha folha-alta" role="dialog" aria-modal="true" aria-labelledby="fc-titulo" onClick={(e) => e.stopPropagation()}>
        <span className="folha-alca" aria-hidden="true" />
        {pronto ? (
          <div className="pronto entra">
            <span className="reservado-icone" aria-hidden="true">✓</span>
            <h2 id="fc-titulo" className="folha-titulo">{editando ? "Cadastro atualizado" : "Cliente cadastrada"}</h2>
            <p className="pronto-sub">{pronto.nome}{pronto.semCelular ? " · falta o celular" : ` · ${celularFormatado(pronto.celular)}`}</p>
            {!inicial?.demo && !pronto.semCelular && (
              <a className="botao-ouro" href={whatsCliente(pronto.celular, msgBoasVindas(salao, pronto, pronto.convite, window.location.origin))} target="_blank" rel="noopener">
                <IconeConversa stroke="currentColor" /> Enviar boas-vindas no WhatsApp
              </a>
            )}
            <p className="pronto-nota">
              {pronto.semCelular ? "Nome salvo em todos os horários dela. Quando tiver o celular, é só adicionar." : pronto.tem_conta ? "Ela já tem senha no app." : "A mensagem leva o link para ela criar a senha e acompanhar tudo pelo app."}
            </p>
            {!pronto.semCelular && <button type="button" className="botao-linha" onClick={() => aoAgendar({ nome: pronto.nome, celular: pronto.celular })}>
              <IconeCalendario width="20" height="20" /> Agendar para {primeiroNome(pronto.nome)}
            </button>}
            <button type="button" className="folha-fechar" onClick={aoFechar}>Fechar</button>
          </div>
        ) : (
          <>
            <h2 id="fc-titulo" className="folha-titulo">{editando ? "Editar cliente" : "Nova cliente"}</h2>
            <div className="form form-compacto">
              <label htmlFor="fc-nome">Nome</label>
              <input id="fc-nome" autoComplete="off" value={c.nome} onChange={muda("nome")} placeholder="Nome e sobrenome" />
              <label htmlFor="fc-cel">{provisorio ? "Celular com WhatsApp (falta cadastrar)" : "Celular com WhatsApp"}</label>
              <input id="fc-cel" inputMode="numeric" value={c.celular} onChange={muda("celular")} placeholder="(85) 90000-0000" disabled={editando && !provisorio} autoFocus={provisorio} />
              <label htmlFor="fc-aniv">Aniversário (opcional)</label>
              <input id="fc-aniv" type="date" value={c.aniversario || ""} onChange={muda("aniversario")} />
              <label htmlFor="fc-obs">Observações (opcional)</label>
              <textarea id="fc-obs" rows={3} maxLength={500} value={c.observacoes} onChange={muda("observacoes")} placeholder="Formato, cor preferida, alergias…" />
            </div>
            {ficha && (
              <div className="form form-compacto">
                <h3>Ficha de saúde</h3>
                {ficha.ficha ? (
                  <>
                    <p className="ms-texto">Assinada por {ficha.ficha.assinatura} em {new Date(ficha.ficha.assinada_em).toLocaleDateString("pt-BR")}</p>
                    <ul className="ms-texto">
                      {ficha.modelo.perguntas.map((q) => (
                        <li key={q.id}><strong>{q.texto}</strong> {ficha.ficha.respostas[q.id] === "sim" ? "Sim" : ficha.ficha.respostas[q.id] === "nao" ? "Não" : ficha.ficha.respostas[q.id] || "—"}</li>
                      ))}
                    </ul>
                  </>
                ) : (
                  <p className="ms-texto">Ainda não preencheu. Ela faz isso no app, em "Ficha de saúde".</p>
                )}
              </div>
            )}
            {erro && <p className="erro">{erro}</p>}
            <button type="button" className="botao-ouro" disabled={!valido || enviando} onClick={salvar}>
              {enviando ? "Salvando…" : editando ? "Salvar alterações" : "Cadastrar cliente"}
            </button>
            <button type="button" className="folha-fechar" onClick={aoFechar}>Fechar</button>
          </>
        )}
      </div>
    </div>
  );
}
