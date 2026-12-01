import { MASTER_MARKER, LOGIN_RPC } from "./masterSessionPolicy.mjs";
import { createClient } from "@supabase/supabase-js";

// Chave publicável: pode ficar no app. O banco só aceita as funções do app,
// e cada chamada enxerga apenas o salão do endereço (Origin no navegador,
// x-empresa quando a chamada sai do servidor).
const URL = "https://tgqtmklnnpgvitnbkjnt.supabase.co";
const CHAVE = "sb_publishable_ewEiX2NvbJMN4rF6flK0YQ_RtAQqXx8";

export const supabase = createClient(URL, CHAVE, {
  auth: { persistSession: false },
});

const porHost = new Map();
function clienteDoHost(host) {
  if (!host) return supabase;
  if (!porHost.has(host)) {
    porHost.set(host, createClient(URL, CHAVE, { auth: { persistSession: false }, global: { headers: { "x-empresa": host } } }));
  }
  return porHost.get(host);
}

export async function masterSessionRequest(body,keepalive=false){
 const response=await fetch("/api/master-session",{method:"POST",credentials:"same-origin",cache:"no-store",headers:{"Content-Type":"application/json"},body:JSON.stringify(body),keepalive});
 const result=await response.json().catch(()=>null);
 if(!response.ok||!result)throw new Error(result?.error||"Não foi possível falar com o servidor.");
 return result.data;
}
export async function rpc(nome, args, host) {
 if(typeof window!=="undefined"){
  if(LOGIN_RPC.has(nome)&&!host)return masterSessionRequest({action:"login",nome,args:args||{}});
  if(args?.p_token===MASTER_MARKER){
   if(host)throw new Error("Operação entre domínios não permitida.");
   if(nome==="sair")return masterSessionRequest({action:"logout"},true);
   const {p_token,...rest}=args;
   return masterSessionRequest({action:"rpc",nome,args:rest});
  }
 }
  const { data, error } = await clienteDoHost(host).rpc(nome, args);
  if (error) throw new Error(error.message || "Não foi possível falar com o servidor.");
  return data;
}
