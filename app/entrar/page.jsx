"use client";

import { Suspense, useEffect, useState } from "react";
import Link from "next/link";
import { useRouter, useSearchParams } from "next/navigation";
import BarraTopo from "../../components/BarraTopo";
import CampoSenha from "../../components/CampoSenha";
import { rpc } from "../../lib/supabase";
import { mascaraCelular } from "../../lib/formato";
import { lerSessao, salvarSessao } from "../../lib/sessao";
import { useSalao, LogoDe } from "../../components/Empresa";
import BotaoGoogle from "../../components/BotaoGoogle";
import Assinatura from "../../components/Assinatura";
import { aContato, AContato, linkWhats } from "../../lib/empresa";

function Formulario() {
  const salao = useSalao();
  const router = useRouter();
  const busca = useSearchParams();
  const soCliente = busca.get("perfil") === "cliente";
  const [modo, setModo] = useState(busca.get("nova") === "1" ? "criar" : "entrar");
  const convite = (busca.get("convite") || "").toUpperCase().replace(/[^A-Z0-9]/g, "").slice(0, 12);
  const [nome, setNome] = useState("");
  const [celular, setCelular] = useState("");
  const [senha, setSenha] = useState("");
  const [erro, setErro] = useState("");
  const [recuperar, setRecuperar] = useState(false);
  const [enviando, setEnviando] = useState(false);
  const pedidoVolta = busca.get("volta") || "";
  const volta = /^\/(?!\/)[\w\-/]*$/.test(pedidoVolta) ? pedidoVolta : "/cliente";

  useEffect(() => {
    if (!soCliente && lerSessao("admin")?.token) return router.replace("/admin");
    if (lerSessao("cliente")?.token) return router.replace(volta);
    try {
      const salvo = JSON.parse(localStorage.getItem("rica:cliente") || "null");
      if (salvo) {
        setNome(salvo.nome || "");
        setCelular(salvo.celular ? mascaraCelular(salvo.celular) : "");
      }
    } catch {}
    const c = (busca.get("c") || "").replace(/\D/g, "");
    if (c) setCelular(mascaraCelular(c));
  }, [router, busca, volta, soCliente]);

  // no "Já tenho conta" o mesmo campo aceita celular (cliente) ou e-mail (dona e equipe)
  const ehEmail = !soCliente && modo === "entrar" && /[a-z@]/i.test(celular);
  const digitos = celular.replace(/\D/g, "");
  const valido = ehEmail
    ? /^\S+@\S+\.\S+$/.test(celular.trim()) && senha.length > 0
    : digitos.length >= 10 && senha.length >= 6 && (modo === "entrar" || convite || nome.trim().length >= 2);

  async function enviar(e) {
    e.preventDefault();
    if (!valido || enviando) return;
    setEnviando(true);
    setErro("");
    try {
      if (ehEmail) {
        const r = await rpc("admin_entrar", { p_email: celular.trim(), p_senha: senha });
        if (!r.ok) {
          if (r.primeiro_acesso) return router.push(`/admin/entrar?primeiro=1&email=${encodeURIComponent(celular.trim())}`);
          setErro(r.erro);
          setEnviando(false);
          return;
        }
        salvarSessao("admin", { token: r.token, nome: r.nome, papel: r.papel });
        return router.replace("/admin");
      }
      const r =
        modo === "entrar"
          ? await rpc("cliente_entrar", { p_celular: digitos, p_senha: senha })
          : await rpc("cliente_criar_conta", { p_nome: nome.trim(), p_celular: digitos, p_senha: senha, p_convite: convite || null });
      if (!r.ok) {
        setErro(r.erro);
        if (r.sem_conta) { setModo("criar"); setSenha(""); setRecuperar(false); setErro("Crie sua conta para continuar. Informe seu nome e escolha uma senha."); }
        if (r.tem_conta) { setModo("entrar"); setSenha(""); setRecuperar(false); }
        setEnviando(false);
        return;
      }
      salvarSessao("cliente", { token: r.token, nome: r.nome, celular: digitos });
      router.replace(volta);
    } catch (e) {
      setErro("Não foi possível conectar. Verifique a internet e tente de novo.");
      setEnviando(false);
    }
  }

  const trocar = (m) => {
    setModo(m);
    setErro("");
    setSenha("");
    setRecuperar(false);
  };

  return (
    <main className="tela tela-entrar">
      <LogoDe salao={salao} tamanho={112} className="entrar-monograma" />
      <h1>{modo === "entrar" ? (soCliente ? "Entrar como cliente" : "Entrar") : "Criar sua conta"}</h1>
      <p className="tela-sub">
        {modo === "entrar"
          ? (soCliente ? "Acesse sua conta pessoal com seu celular. Sua sessão administrativa permanece separada." : "Clientes entram com o celular. A equipe do salão, com o e-mail.")
          : "Seus horários, recibos e manutenções em um só lugar."}
      </p>

      <div className="alternar" role="tablist" aria-label="Escolha">
        <button type="button" role="tab" aria-selected={modo === "entrar"} onClick={() => trocar("entrar")}>
          Já tenho conta
        </button>
        <button type="button" role="tab" aria-selected={modo === "criar"} onClick={() => trocar("criar")}>
          Criar conta
        </button>
      </div>

      <Link className="botao-linha" href="/admin/entrar">Sou empresária ou profissional · acesso com e-mail</Link>
      <BotaoGoogle convite={convite} perfil={soCliente ? "cliente" : ""} destino={volta} texto={convite ? "Ativar meu acesso com Google" : "Continuar com Google"} />

      <form className="form" onSubmit={enviar}>
        {modo === "criar" && convite && (
          <p className="convite-ok">{AContato(salao)} já fez o seu cadastro. Só falta criar a sua senha.</p>
        )}
        {modo === "criar" && !convite && (
          <>
            <label htmlFor="nome">Seu nome</label>
            <input id="nome" autoComplete="name" value={nome} onChange={(e) => setNome(e.target.value)} placeholder="Como você gosta de ser chamada" />
          </>
        )}
        <label htmlFor="celular">{modo === "entrar" && !soCliente ? "Celular ou e-mail" : "Celular com WhatsApp"}</label>
        <input
          id="celular"
          inputMode={modo === "entrar" && !soCliente ? "email" : "numeric"}
          autoComplete={modo === "entrar" ? "username" : "tel"}
          autoCapitalize="none"
          placeholder={modo === "entrar" && !soCliente ? "(85) 90000-0000 ou seu@email.com" : "(85) 90000-0000"}
          value={celular}
          onChange={(e) => {
            const v = e.target.value;
            setCelular(!soCliente && modo === "entrar" && /[a-z@]/i.test(v) ? v.replace(/\s/g, "") : mascaraCelular(v));
          }}
        />
        <label htmlFor="senha">{modo === "entrar" ? "Senha" : "Crie uma senha"}</label>
        <CampoSenha
          id="senha"
          valor={senha}
          aoMudar={setSenha}
          nova={modo === "criar"}
          placeholder={modo === "entrar" ? "Sua senha" : "Pelo menos 6 caracteres"}
        />
        {erro && <p className="erro">{erro}</p>}
        <button className="botao-ouro" type="submit" disabled={!valido || enviando}>
          {enviando ? "Aguarde…" : modo === "entrar" ? "Entrar" : "Criar conta e entrar"}
        </button>
      </form>

      {modo === "entrar" && (
        <p className="nota-senha">
          Ainda não tem conta? <button type="button" className="link-botao" onClick={() => trocar("criar")}>Cadastre-se gratuitamente</button>.
          {" · "}<button type="button" className="link-botao" aria-expanded={recuperar} onClick={() => setRecuperar(v => !v)}>Esqueci minha senha</button>
        </p>
      )}

      {modo === "entrar" && recuperar && (
        <section className="vazio vidro" aria-label="Ajuda para recuperar acesso">
          <h2>Recuperar acesso</h2>
          <p>Se sua conta já está vinculada ao Google, use o botão Continuar com Google acima. Se nunca se cadastrou, escolha Criar conta.</p>
          <p>Para contas sem acesso pelo Google, a redefinição ainda exige confirmação pelo salão para proteger seu histórico.</p>
          {linkWhats(salao, `Oi, ${salao.contato}! Preciso recuperar o acesso à minha conta da ${salao.nome}.`) && <a className="botao-linha" href={linkWhats(salao, `Oi, ${salao.contato}! Preciso recuperar o acesso à minha conta da ${salao.nome}.`)} target="_blank" rel="noopener noreferrer">Solicitar ajuda ao salão</a>}
        </section>
      )}
      <p className="tela-rodape">
        Só quer conhecer? <Link href="/visitante">Continuar como visitante</Link>
      </p>
      <p className="tela-equipe">
        {soCliente ? <Link href="/admin/entrar">Acessar painel da empresa</Link> : <Link href="/equipe/entrar">Profissional do salão? Entre por aqui</Link>}
      </p>
      <Assinatura />
    </main>
  );
}

export default function Entrar() {
  return (
    <div className="app">
      <BarraTopo voltar="/" />
      <Suspense>
        <Formulario />
      </Suspense>
    </div>
  );
}
