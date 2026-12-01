"use client";

import { useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import BarraTopo from "../../../components/BarraTopo";
import CampoSenha from "../../../components/CampoSenha";
import { rpc } from "../../../lib/supabase";
import { lerSessao, salvarSessao } from "../../../lib/sessao";
import { useSalao, LogoDe } from "../../../components/Empresa";
import BotaoGoogle from "../../../components/BotaoGoogle";

export default function EntrarEquipe() {
  const salao = useSalao();
  const router = useRouter();
  const [modo, setModo] = useState("entrar");
  const [desafio,setDesafio]=useState(null);
  const [otp,setOtp]=useState("");
  const [email, setEmail] = useState("");
  const [senha, setSenha] = useState("");
  const [codigo, setCodigo] = useState("");
  const [nova, setNova] = useState("");
  const [repetir, setRepetir] = useState("");
  const [erro, setErro] = useState("");
  const [enviando, setEnviando] = useState(false);

  // vindo do cadastro (tonsdellas.com.br/criar): entra direto com o passe de uso único
  const [abrindo, setAbrindo] = useState(false);
  useEffect(() => {
    const hash = new URLSearchParams(window.location.hash.slice(1));
    const passe = hash.get("passe");
    const pagar = hash.get("pagar") === "1";
    if (!passe) return;
    window.history.replaceState(null, "", "/admin/entrar");
    setAbrindo(true);
    rpc("admin_entrar_passe", { p_passe: passe })
      .then((r) => {
        if (!r.ok) throw new Error(r.erro);
        salvarSessao("admin", { token: r.token, nome: r.nome, papel: r.papel });
        router.replace(pagar ? "/admin/plano?pagar=1" : "/admin?bemvinda=1");
      })
      .catch((e) => {
        setErro(e.message || "Entre com seu e-mail e senha.");
        setAbrindo(false);
      });
  }, [router]);

  useEffect(() => {
    if (window.location.hash.includes("passe=")) return;
    const q = new URLSearchParams(window.location.search);
    const atual = lerSessao("admin");
    if (atual?.token) return router.replace(atual.papel === "master" && q.get("destino") === "master" ? "/master" : "/admin");
    if (q.get("primeiro") === "1") setModo("primeiro");
    if (q.get("email")) setEmail(q.get("email"));
  }, [router]);

  const emailOk = /^\S+@\S+\.\S+$/.test(email.trim());
  const valido =
    desafio ? otp.replace(/[\s-]/g,"").length >= 6 : modo === "entrar"
      ? emailOk && senha.length > 0
      : emailOk && codigo.replace(/[^a-z0-9]/gi, "").length === 8 && nova.length >= 8 && nova === repetir;

  async function enviar(e) {
    e.preventDefault();
    if (!valido || enviando) return;
    setEnviando(true);
    setErro("");
    try {
      const limpo = codigo.toUpperCase().replace(/[^A-Z0-9]/g, "");
      const r =
        desafio ? await rpc("admin_mfa_confirmar",{p_desafio:desafio,p_codigo:otp}) : modo === "entrar"
          ? await rpc("admin_entrar", { p_email: email.trim(), p_senha: senha })
          : await rpc("admin_primeiro_acesso", {
              p_email: email.trim(),
              p_codigo: `${limpo.slice(0, 4)}-${limpo.slice(4)}`,
              p_senha: nova,
            });
      if (!r.ok) {
        setErro(r.erro);
        if (r.primeiro_acesso) setModo("primeiro");
        setEnviando(false);
        return;
      }
      if(r.mfa){setDesafio(r.desafio);setSenha("");setNova("");setOtp("");setEnviando(false);return;}
      salvarSessao("admin", { token: r.token, nome: r.nome, papel: r.papel });
      router.replace(r.papel === "master" && new URLSearchParams(window.location.search).get("destino") === "master" ? "/master" : "/admin");
    } catch {
      setErro("Não foi possível conectar. Verifique a internet e tente de novo.");
      setEnviando(false);
    }
  }

  if(desafio) return <div className="app p9-surface p9-login"><BarraTopo voltar="/entrar"/><main className="tela tela-entrar"><LogoDe salao={salao} tamanho={90} className="entrar-monograma"/><h1>Verificação em duas etapas</h1><p className="tela-sub">Abra seu aplicativo autenticador e informe o código atual de 6 dígitos. Se perdeu o aparelho, use um código de recuperação.</p><form className="form" onSubmit={enviar}><label htmlFor="otp">Código do autenticador ou recuperação</label><input id="otp" autoComplete="one-time-code" autoCapitalize="characters" maxLength={40} value={otp} onChange={e=>setOtp(e.target.value)} required/>{erro&&<p role="alert" className="erro">{erro}</p>}<button type="submit" className="botao-ouro" disabled={!valido||enviando}>{enviando?"Verificando…":"Confirmar e entrar"}</button><button type="button" className="link-botao" onClick={()=>{setDesafio(null);setOtp("");setErro("");setModo("entrar")}}>Voltar ao login</button></form></main></div>;
  if (abrindo) {
    return (
      <div className="app">
        <main className="tela tela-entrar">
          <LogoDe salao={salao} tamanho={112} className="entrar-monograma" />
        <p className="p9-login-label">EMPRESA · ACESSO ADMINISTRATIVO</p>
          <h1>Abrindo o seu painel…</h1>
        </main>
      </div>
    );
  }

  return (
    <div className="app">
      <BarraTopo voltar="/entrar" />
      <main className="tela tela-entrar">
        <LogoDe salao={salao} tamanho={112} className="entrar-monograma" />
        <p className="p9-login-label">EMPRESA · ACESSO ADMINISTRATIVO</p>
        <h1>{modo === "entrar" ? "Painel da equipe" : "Primeiro acesso"}</h1>
        <p className="tela-sub">
          {modo === "entrar"
            ? "Agenda, sinais, clientes e manutenções."
            : "Use o código que você recebeu e crie a sua senha."}
        </p>

        {modo === "entrar" && <BotaoGoogle texto="Entrar com Google" />}

        <form className="form" onSubmit={enviar}>
          <label htmlFor="email">E-mail</label>
          <input
            id="email"
            type="email"
            inputMode="email"
            autoComplete="username"
            value={email}
            onChange={(e) => setEmail(e.target.value)}
            placeholder="seu@email.com"
          />
          {modo === "entrar" ? (
            <>
              <label htmlFor="senha">Senha</label>
              <CampoSenha id="senha" valor={senha} aoMudar={setSenha} />
            </>
          ) : (
            <>
              <label htmlFor="codigo">Código de acesso</label>
              <input
                id="codigo"
                autoComplete="one-time-code"
                autoCapitalize="characters"
                value={codigo}
                onChange={(e) => setCodigo(e.target.value.toUpperCase().slice(0, 9))}
                placeholder="XXXX-XXXX"
                className="campo-codigo"
              />
              <label htmlFor="nova">Nova senha</label>
              <CampoSenha id="nova" valor={nova} aoMudar={setNova} nova placeholder="Pelo menos 8 caracteres" />
              <label htmlFor="repetir">Repita a senha</label>
              <CampoSenha id="repetir" valor={repetir} aoMudar={setRepetir} nova placeholder="Igual à de cima" />
              {repetir && nova !== repetir && <p className="dica-erro">As senhas não são iguais.</p>}
            </>
          )}
          {erro && <p className="erro">{erro}</p>}
          <button className="botao-ouro" type="submit" disabled={!valido || enviando}>
            {enviando ? "Aguarde…" : modo === "entrar" ? "Entrar no painel" : "Criar senha e entrar"}
          </button>
        </form>

        <p className="tela-rodape">
          {modo === "entrar" ? (
            <>
              Recebeu um código?{" "}
              <button type="button" className="link-botao" onClick={() => { setModo("primeiro"); setErro(""); }}>
                Fazer primeiro acesso
              </button>
            </>
          ) : (
            <>
              Já criou sua senha?{" "}
              <button type="button" className="link-botao" onClick={() => { setModo("entrar"); setErro(""); }}>
                Entrar
              </button>
            </>
          )}
        </p>
      </main>
    </div>
  );
}
