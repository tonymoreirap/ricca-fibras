import { limparCaches } from "./cacheOffline";
import { MASTER_MARKER } from "./masterSessionPolicy.mjs";
import { rpc, masterSessionRequest } from "./supabase";
// Sessões guardadas no aparelho. O token é aleatório e só o servidor sabe validá-lo.
const CHAVES = { cliente: "rica:sessao", admin: "rica:admin", profissional: "tons:equipe" };

export function lerSessao(tipo = "cliente") {
  try {
    const dados=JSON.parse(localStorage.getItem(CHAVES[tipo])||"null");
    if(tipo==="admin"&&dados?.papel==="master"&&dados.token!==MASTER_MARKER){
      localStorage.removeItem(CHAVES[tipo]);
      if(dados.token)rpc("sair",{p_token:dados.token}).catch(()=>{});
      return null;
    }
    return dados;
  } catch {
    return null;
  }
}

export function salvarSessao(tipo, dados) {
  if(tipo==="admin"&&dados?.papel==="master"&&dados.token!==MASTER_MARKER)throw new Error("Entre novamente pelo login protegido.");
  try {
    localStorage.setItem(CHAVES[tipo], JSON.stringify(dados));
    if (tipo === "cliente" && dados?.celular) {
      localStorage.setItem("rica:cliente", JSON.stringify({ nome: dados.nome, celular: dados.celular }));
    }
  } catch {}
}

export function limparSessao(tipo = "cliente") {
  limparCaches();
  try {
    const anterior=JSON.parse(localStorage.getItem(CHAVES[tipo])||"null");
    localStorage.removeItem(CHAVES[tipo]);
    if(tipo==="admin"&&anterior?.token===MASTER_MARKER)return masterSessionRequest({action:"logout"},true).catch(()=>{});
  } catch {}
}

export const sessaoExpirada = (e) => /sess[aã]o expirada/i.test(e?.message || "");
