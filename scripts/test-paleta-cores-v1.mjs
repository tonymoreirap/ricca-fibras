// Trava contra cor fixa e contraste ruim nas paletas (claras e escuras).
// Se este teste falhar: use var(--...) da paleta em vez de cor fixa, ou, se a cor
// precisa mesmo ser fixa (papel de recibo, botão do Google), aumente o limite abaixo com justificativa.
import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import { PALETAS, variaveisPaleta } from "../lib/paletas.js";

const HEX = /#(?:[0-9a-fA-F]{8}|[0-9a-fA-F]{6})(?![0-9a-fA-F])/g;
const semSombra = (css) => css.replace(/(box-shadow|text-shadow)\s*:[^;}]*/g, "");
const modulos = [
  "app/admin/crescimento/suite.module.css",
  "components/comercial/experience.module.css",
  "components/comercial/growth.module.css",
  "components/comercial/perfil.module.css",
  "app/master/inteligencia-comercial/central.module.css",
];
// globals.css e site.css têm peças de papel (recibo, certificado, Google) e selos que são fixos de propósito
const LIMITE = { "app/globals.css": 90, "app/site.css": 27 };

test("módulos de CSS não têm cor fixa (só sombras)", () => {
  for (const f of modulos) {
    const achadas = semSombra(fs.readFileSync(f, "utf8")).match(HEX) || [];
    assert.equal(achadas.length, 0, `${f} tem cor fixa: ${achadas.slice(0, 3).join(", ")} — use var(--...) da paleta`);
  }
});

test("globals.css e site.css não ganham cor fixa nova", () => {
  for (const [f, max] of Object.entries(LIMITE)) {
    const n = (semSombra(fs.readFileSync(f, "utf8")).match(HEX) || []).length;
    assert.ok(n <= max, `${f}: ${n} cores fixas (limite ${max}). Use as variáveis da paleta.`);
  }
});

const rgb = (h) => { const n = parseInt(h.slice(1), 16); return [n >> 16 & 255, n >> 8 & 255, n & 255]; };
const lum = (h) => { const [r, g, b] = rgb(h).map((v) => { v /= 255; return v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4; }); return 0.2126 * r + 0.7152 * g + 0.0722 * b; };
const contraste = (a, b) => { const x = lum(a), y = lum(b); return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05); };

test("toda paleta tem texto legível sobre fundo e superfície", () => {
  for (const k of Object.keys(PALETAS)) {
    const v = variaveisPaleta(k);
    for (const fundo of ["--cafe", "--superficie"]) {
      assert.ok(contraste(v["--champanhe"], v[fundo]) >= 7, `${k}: texto principal fraco sobre ${fundo}`);
      assert.ok(contraste(v["--claro-suave"], v[fundo]) >= 4.5, `${k}: texto suave fraco sobre ${fundo}`);
      assert.ok(contraste(v["--ouro-claro"], v[fundo]) >= 3, `${k}: destaque (ouro-claro) fraco sobre ${fundo}`);
      assert.ok(contraste(v["--rose-texto"], v[fundo]) >= 3, `${k}: rosé de texto fraco sobre ${fundo}`);
      assert.ok(contraste(v["--ok"], v[fundo]) >= 4.5, `${k}: verde fraco sobre ${fundo}`);
      assert.ok(contraste(v["--erro"], v[fundo]) >= 4.5, `${k}: vermelho fraco sobre ${fundo}`);
    }
  }
});
