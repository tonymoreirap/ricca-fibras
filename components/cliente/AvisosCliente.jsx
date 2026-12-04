"use client";

import { useEffect, useState } from "react";
import { estadoPush, ativarPush, desativarPush } from "../../lib/push";
import { temRecurso } from "../../lib/planos";
import { useSalao } from "../Empresa";
import { IconeSino } from "../Icones";

// Cartão para a cliente ligar o lembrete do horário no celular
export default function AvisosCliente({ token }) {
  const salao = useSalao();
  const [estado, setEstado] = useState("carregando");
  const [ocupado, setOcupado] = useState(false);
  const [msg, setMsg] = useState("");
  useEffect(() => { estadoPush().then(setEstado).catch(() => setEstado("indisponivel")); }, []);
  if (!token || !temRecurso(salao, "push") || estado === "carregando" || estado === "indisponivel") return null;

  const agir = async (fn) => {
    setOcupado(true);
    setMsg("");
    try {
      await fn();
      setEstado(await estadoPush());
    } catch (e) {
      setMsg(e.message);
    }
    setOcupado(false);
  };

  return (
    <div className="aviso-demo convite-avisos">
      {estado === "ativo" ? (
        <>
          <p><strong>Lembrete ligado neste celular.</strong> Você recebe um aviso um dia antes do seu horário.</p>
          <div className="avisos-botoes"><button type="button" className="acao" disabled={ocupado} onClick={() => agir(() => desativarPush(token, "cliente"))}>Desligar</button></div>
        </>
      ) : estado === "inativo" ? (
        <>
          <p><strong>Lembrete do seu horário.</strong> Receba um aviso no celular um dia antes, mesmo com o app fechado.</p>
          <div className="avisos-botoes"><button type="button" className="botao-ouro" disabled={ocupado} onClick={() => agir(() => ativarPush(token, "cliente"))}><IconeSino stroke="currentColor" /> Ligar lembrete</button></div>
        </>
      ) : estado === "instalar-ios" ? (
        <p><strong>No iPhone, instale o app primeiro:</strong> no Safari toque em Compartilhar → “Adicionar à Tela de Início”, abra pelo ícone e volte aqui para ligar o lembrete.</p>
      ) : estado === "negado" ? (
        <p><strong>As notificações estão bloqueadas.</strong> Libere nas configurações do navegador e volte aqui.</p>
      ) : null}
      {msg && <p className="avisos-msg">{msg}</p>}
    </div>
  );
}
