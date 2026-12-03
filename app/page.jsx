import Link from "next/link";
import AccessHub from "../components/AccessHub";
import { SoNoTema } from "../components/TemaSazonal";
import { LogoDe } from "../components/Empresa";
import { empresaDoPedido, plataformaDoPedido, rpcDoPedido } from "../lib/empresaServidor";
import Site from "../components/site/Site";

export default async function Entrada() {
  if (await plataformaDoPedido()) {
    const d = await rpcDoPedido("planos_publicos").catch(() => ({ planos: [] }));
    return <Site planos={d.planos || []} />;
  }
  const s = await empresaDoPedido();
  const rica = s.slug === "rica";
  return (
    <main className={`entrada ${s.fotoCapa ? "" : "entrada-sem-foto"}`}>
      {s.fotoCapa ? (
        <img
          className="entrada-foto"
          src={s.fotoCapa}
          alt={rica ? "Luana, da Rica Fibras, no salão com o logo dourado ao fundo" : `${s.contato}, da ${s.nome}`}
          width="720"
          height="1080"
          fetchPriority="high"
        />
      ) : (
        <div className="entrada-marca" aria-hidden="true">
          <LogoDe salao={s} tamanho={168} />
        </div>
      )}
      <span className="entrada-luz" aria-hidden="true" />
      <div className="entrada-painel">
        <SoNoTema>
          <p className="entrada-natal">Edição de Natal</p>
        </SoNoTema>
        <h1>{rica ? "Bem-vinda à Rica Fibras" : s.nome}</h1>
        <p>Acompanhe suas manutenções, seus horários e fale direto com a gente.</p>
        <AccessHub />
      </div>
    </main>
  );
}
