"use client";

import { useEffect, useRef, useState } from "react";
import { createPortal } from "react-dom";
import { rpc } from "../lib/supabase";
import { lerSessao } from "../lib/sessao";
import { abrirImagem, recortarPerfil } from "../lib/imagem";


// Enquadramento da foto: arrastar para mover, pinça ou barra para aproximar.
function Enquadrar({ foto, ocupado, aoSalvar, aoCancelar }) {
  const { img, url } = foto;
  const [lado, setLado] = useState(280);
  const [zoom, setZoom] = useState(1);
  const [centro, setCentro] = useState({ x: img.width / 2, y: img.height / 2 });
  const dedos = useRef(new Map());
  const ultimo = useRef(null);

  useEffect(() => {
    setLado(Math.min(300, window.innerWidth - 48));
    const antes = document.body.style.overflow;
    document.body.style.overflow = "hidden";
    return () => { document.body.style.overflow = antes; };
  }, []);

  const base = Math.min(img.width, img.height);
  const corte = base / zoom;
  const ajustar = (c, z) => {
    const k = base / z;
    return { x: Math.min(img.width - k / 2, Math.max(k / 2, c.x)), y: Math.min(img.height - k / 2, Math.max(k / 2, c.y)) };
  };
  const c = ajustar(centro, zoom);
  const sx = c.x - corte / 2, sy = c.y - corte / 2;
  const escala = lado / corte;

  function mudarZoom(z) {
    const nz = Math.min(5, Math.max(1, z));
    setZoom(nz);
    setCentro((o) => ajustar(o, nz));
  }
  function abaixo(e) {
    e.currentTarget.setPointerCapture(e.pointerId);
    dedos.current.set(e.pointerId, { x: e.clientX, y: e.clientY });
    ultimo.current = null;
  }
  function mexe(e) {
    const m = dedos.current;
    if (!m.has(e.pointerId)) return;
    const ant = m.get(e.pointerId);
    if (m.size === 1) {
      const dx = e.clientX - ant.x, dy = e.clientY - ant.y;
      setCentro((o) => ajustar({ x: o.x - dx / escala, y: o.y - dy / escala }, zoom));
    } else if (m.size === 2) {
      const antes = [...m.values()];
      const d0 = Math.hypot(antes[0].x - antes[1].x, antes[0].y - antes[1].y);
      m.set(e.pointerId, { x: e.clientX, y: e.clientY });
      const agora = [...m.values()];
      const d1 = Math.hypot(agora[0].x - agora[1].x, agora[0].y - agora[1].y);
      if (d0 > 0) mudarZoom(zoom * (d1 / d0));
      return;
    }
    m.set(e.pointerId, { x: e.clientX, y: e.clientY });
  }
  function solta(e) { dedos.current.delete(e.pointerId); }

  return createPortal(
    <div className="foto-enq" role="dialog" aria-modal="true" aria-label="Ajustar foto">
      <h2>Ajuste sua foto</h2>
      <p>Arraste a imagem e aproxime para deixar o rosto no centro do círculo.</p>
      <div
        className="foto-enq-area" style={{ width: lado, height: lado }}
        onPointerDown={abaixo} onPointerMove={mexe} onPointerUp={solta} onPointerCancel={solta}
        onWheel={(e) => mudarZoom(zoom * (e.deltaY < 0 ? 1.08 : 0.92))}
      >
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img src={url} alt="" draggable={false} style={{ width: img.width * escala, height: img.height * escala, left: -sx * escala, top: -sy * escala }} />
        <i className="foto-enq-mascara" aria-hidden="true" />
      </div>
      <label className="foto-enq-zoom">
        <span>Zoom</span>
        <input type="range" min="1" max="5" step="0.01" value={zoom} onChange={(e) => mudarZoom(Number(e.target.value))} />
      </label>
      <button type="button" className="botao-ouro" disabled={ocupado} onClick={() => aoSalvar(sx, sy, corte)}>{ocupado ? "Salvando…" : "Salvar foto"}</button>
      <button type="button" className="acao acao-sutil" disabled={ocupado} onClick={aoCancelar}>Cancelar</button>
    </div>,
    document.body,
  );
}

// Círculo de perfil da dona, da profissional e da cliente.
// Sem foto: mostra a inicial. Tocando, abre a escolha de foto (trocar ou remover).
// sessao: "admin" | "profissional" | "cliente". editavel=false só mostra.
export default function FotoPerfil({ sessao, nome = "", tamanho = 56, editavel = true, className = "" }) {
  const token = typeof window === "undefined" ? null : lerSessao(sessao)?.token;
  const [url, setUrl] = useState(null);
  const [aberta, setAberta] = useState(false);
  const [msg, setMsg] = useState("");
  const [ocupado, setOcupado] = useState(false);
  const [foto, setFoto] = useState(null);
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
    try {
      setFoto(await abrirImagem(arq));
      setAberta(false);
    } catch (err) {
      setMsg(err.message || "Não consegui abrir essa imagem.");
    }
  }

  function fecharEnquadro() {
    if (foto?.url) URL.revokeObjectURL(foto.url);
    setFoto(null);
  }

  async function salvar(sx, sy, lado) {
    setOcupado(true);
    try {
      const img = await recortarPerfil(foto.img, sx, sy, lado);
      const r = await rpc("conta_foto_salvar", { p_token: token, p_mime: img.mime, p_base64: img.base64 });
      if (!r?.ok) throw new Error(r?.erro || "Não foi possível enviar.");
      setUrl(r.url);
      fecharEnquadro();
    } catch (err) {
      fecharEnquadro();
      setMsg(err.message || "Não foi possível enviar.");
      setAberta(true);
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
      {foto && <Enquadrar foto={foto} ocupado={ocupado} aoSalvar={salvar} aoCancelar={fecharEnquadro} />}
      {aberta && createPortal(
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
        </div>,
        document.body,
      )}
    </>
  );
}
