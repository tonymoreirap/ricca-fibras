"use client";

import { useEffect, useRef } from "react";

// Cartão metálico que reage ao movimento: inclina o celular (ou arraste o dedo) e a luz desliza como num cartão de ouro de verdade.
export default function CartaoInclinavel({ children, className = "", ...resto }) {
  const ref = useRef(null);

  useEffect(() => {
    const el = ref.current;
    if (!el || window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    let alvo = { x: 0, y: 0 }, atual = { x: 0, y: 0 }, dedo = false, base = null, raf = 0, ativo = false;

    const pintar = () => {
      atual.x += (alvo.x - atual.x) * 0.12;
      atual.y += (alvo.y - atual.y) * 0.12;
      el.style.setProperty("--ry", `${(atual.x * 15).toFixed(2)}deg`);
      el.style.setProperty("--rx", `${(-atual.y * 12).toFixed(2)}deg`);
      el.style.setProperty("--gx", `${(50 + atual.x * 45).toFixed(1)}%`);
      el.style.setProperty("--gy", `${(50 + atual.y * 45).toFixed(1)}%`);
      el.style.setProperty("--ga", (0.55 + Math.min(1, Math.hypot(atual.x, atual.y)) * 0.45).toFixed(2));
      el.style.setProperty("--bx", `${(50 + atual.x * 70 + atual.y * 20).toFixed(1)}%`);
      const parado = Math.abs(alvo.x - atual.x) < 0.002 && Math.abs(alvo.y - atual.y) < 0.002;
      if (parado && !dedo) { ativo = false; return; }
      raf = requestAnimationFrame(pintar);
    };
    const acordar = () => { if (!ativo) { ativo = true; raf = requestAnimationFrame(pintar); } };

    const ponto = (e) => {
      const r = el.getBoundingClientRect();
      alvo = {
        x: Math.max(-1, Math.min(1, ((e.clientX - r.left) / r.width - 0.5) * 2)),
        y: Math.max(-1, Math.min(1, ((e.clientY - r.top) / r.height - 0.5) * 2)),
      };
      acordar();
    };
    const aoTocar = (e) => {
      dedo = true;
      el.classList.add("inclinando");
      ponto(e);
      // iPhone exige um toque para liberar o sensor de movimento
      if (typeof DeviceOrientationEvent !== "undefined" && typeof DeviceOrientationEvent.requestPermission === "function") {
        DeviceOrientationEvent.requestPermission().catch(() => {});
      }
    };
    const aoSoltar = () => { dedo = false; el.classList.remove("inclinando"); alvo = { x: 0, y: 0 }; base = null; acordar(); };
    const aoInclinar = (e) => {
      if (dedo || e.gamma == null || e.beta == null) return;
      if (!base) base = { g: e.gamma, b: e.beta };
      alvo = {
        x: Math.max(-1, Math.min(1, (e.gamma - base.g) / 18)),
        y: Math.max(-1, Math.min(1, (e.beta - base.b) / 18)),
      };
      acordar();
    };

    el.addEventListener("pointerdown", aoTocar);
    el.addEventListener("pointermove", (e) => dedo && ponto(e));
    el.addEventListener("pointerup", aoSoltar);
    el.addEventListener("pointercancel", aoSoltar);
    el.addEventListener("pointerleave", (e) => { if (e.pointerType === "mouse") { dedo = true; ponto(e); } });
    el.addEventListener("pointerenter", (e) => { if (e.pointerType === "mouse") { dedo = true; el.classList.add("inclinando"); } });
    el.addEventListener("pointerleave", (e) => { if (e.pointerType === "mouse") aoSoltar(); });
    window.addEventListener("deviceorientation", aoInclinar);
    return () => { cancelAnimationFrame(raf); window.removeEventListener("deviceorientation", aoInclinar); };
  }, []);

  return (
    <section ref={ref} className={`${className} cartao-inclinavel`} {...resto}>
      {children}
      <span className="cartao-reflexo" aria-hidden="true" />
    </section>
  );
}
