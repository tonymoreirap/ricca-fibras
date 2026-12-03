"use client";

import { hora } from "../lib/formato";

// Faixa discreta: a tela abaixo é a última que carregou.
export default function AvisoOffline({ desde, aoTentar }) {
  if (!desde) return null;
  return (
    <div className="aviso-offline" role="status">
      <span>Sem conexão. Mostrando a última atualização, às {hora(desde)}.</span>
      <button type="button" onClick={aoTentar}>Tentar de novo</button>
    </div>
  );
}
