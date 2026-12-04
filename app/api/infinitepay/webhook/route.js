// Aviso de pagamento da InfinitePay. O aviso não tem assinatura, então nada do corpo é
// confiado: o banco pergunta à InfinitePay se o pagamento aconteceu antes de confirmar.
import { rpc } from "../../../../lib/supabase";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

const resposta = (status) =>
  Response.json({ ok: status === 200 }, { status, headers: { "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff" } });

export async function POST(req) {
  let b;
  try {
    b = await req.json();
  } catch {
    return resposta(400);
  }
  const codigo = String(b?.order_nsu || "");
  const nsu = String(b?.transaction_nsu || "");
  const slug = String(b?.invoice_slug || b?.slug || "");
  if (!/^[A-Za-z0-9]{4,20}$/.test(codigo) || !nsu || !slug) return resposta(400);
  try {
    const r = await rpc("infinitepay_receber", { p_codigo: codigo, p_transaction_nsu: nsu, p_slug: slug });
    if (r?.estado === "erro") return resposta(503);
    return resposta(200);
  } catch {
    return resposta(503);
  }
}
