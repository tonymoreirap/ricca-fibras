"use client";

import { useEffect, useRef, useState } from "react";
import { rpc } from "../lib/supabase";
import { lerSessao } from "../lib/sessao";
import { prepararImagem } from "../lib/imagem";

// Círculo de perfil da dona, da profissional e da cliente.
// Sem foto: mostra a inicial. Tocando, abre a escolha de foto (trocar ou remover).
// sessao: "admin" | "profissional" | "cliente". editavel=false só mostra.
export default function FotoPerfil({ sessao, nome = "", tamanho = 56, editavel = true, className = "" }) {
  const token = typeof window === "undefined" ? null : lerSessao(sessao)?.token;
  const [url, setUrl] = useState(null);
  const [aberta, setAberta] = useState(false);
  const [msg, setMsg] = useState("");
  const [ocupado, setOcupado] = useState(false);
  const entrada = useRef(null);
  const inicial = (nome.trim()[0] || "·").toUpperCase();
  const usaFoto = Boolean(token) && token !== "master";

  useEffect(() => {
    if (!usaFoto) return;
    let vivo = true;
    rpc("minha_foto", { p_token: token })
      .then((r) => vivo && r?.ok && setUrl(r.url || null))
      .catch(() => {});
    return () => { vivo = false; };
  }, [token, usaFoto]);

  async function escolher(e) {
    const arq = e.target.files?.[0];
    e.target.value = "";
    if (!arq) return;
    setOcupado(true);
    setMsg("Enviando…");
    try {
      const img = await prepararImagem(arq, "perfil");
      const r = await rpc("conta_foto_salvar", { p_token: token, p_mime: img.mime, p_base64: img.base64 });
      if (!r?.ok) throw new Error(r?.erro || "Não foi possível enviar.");
      setUrl(r.url);
      setMsg("");
      setAberta(false);
    } catch (err) {
      setMsg(err.message || "Não foi possível enviar.");
    } finally {
      setOcupado(false);
    }
  }

  async function remover() {
    setOcupado(true);
    try {
      await rpc("conta_foto_remover", { p_token: token });
      setUrl(null);
      setAberta(false);
    } catch {
      setMsg("Não foi possível remover.");
    } finally {
      setOcupado(false);
    }
  }

  const miolo = url ? <img src={url} alt="" /> : <span style={{ fontSize: tamanho * 0.4 }}>{inicial}</span>;
  const estilo = { width: tamanho, height: tamanho };
  if (!editavel || !usaFoto) {
    return <span className={`foto-perfil ${className}`} style={estilo} aria-hidden="true">{miolo}</span>;
  }
  return (
    <>
      <button type="button" className={`foto-perfil foto-perfil-botao ${className}`} style={estilo} onClick={() => { setMsg(""); setAberta(true); }} aria-label={url ? "Trocar minha foto" : "Adicionar minha foto"}>
        {miolo}
        <i className="foto-perfil-cam" aria-hidden="true"><svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M4 8h3l1.6-2.5h6.8L17 8h3a1 1 0 0 1 1 1v9a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V9a1 1 0 0 1 1-1Z" /><circle cx="12" cy="13" r="3.4" /></svg></i>
      </button>
      {aberta && (
        <div className="foto-folha-fundo" onClick={() => !ocupado && setAberta(false)} role="presentation">
          <div className="foto-folha" role="dialog" aria-modal="true" aria-label="Minha foto" onClick={(e) => e.stopPropagation()}>
            <span className="foto-folha-alca" aria-hidden="true" />
            <span className="foto-perfil foto-perfil-grande" aria-hidden="true">{url ? <img src={url} alt="" /> : <span>{inicial}</span>}</span>
            <h2>Minha foto</h2>
            <p>{url ? "Troque ou remova a foto que aparece no seu perfil." : "Escolha uma foto para aparecer no seu perfil."}</p>
            <input ref={entrada} type="file" accept="image/*" hidden onChange={escolher} />
            <button type="button" className="botao-ouro" disabled={ocupado} onClick={() => entrada.current?.click()}>
              {url ? "Escolher outra foto" : "Escolher foto"}
            </button>
            {url && <button type="button" className="botao-linha" disabled={ocupado} onClick={remover}>Remover foto</button>}
            <button type="button" className="acao acao-sutil" disabled={ocupado} onClick={() => setAberta(false)}>Fechar</button>
            {msg && <p role="status" className="foto-folha-msg">{msg}</p>}
          </div>
        </div>
      )}
    </>
  );
}
