import { empresaDoPedido, plataformaDoPedido, rpcDoPedido } from "../lib/empresaServidor";
import Site from "../components/site/Site";
import PremiumWelcome from "../components/premium/PremiumWelcome";
export default async function Entrada() {
 if(await plataformaDoPedido()){const d=await rpcDoPedido("planos_publicos").catch(()=>({planos:[]}));return <Site planos={d.planos||[]}/>}
 const s=await empresaDoPedido();return s?<PremiumWelcome salao={s}/>:null;
}
