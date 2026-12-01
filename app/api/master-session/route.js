import { NextResponse } from "next/server";
import { rpc } from "../../../lib/supabase";
import { MASTER_MARKER, LOGIN_RPC, MASTER_RPC, allowedOrigin, sanitizeArgs } from "../../../lib/masterSessionPolicy.mjs";

export const runtime="nodejs";
export const dynamic="force-dynamic";
const LIMIT=4*1024*1024;
const HEADERS={"Cache-Control":"private, no-store, max-age=0","Pragma":"no-cache","X-Content-Type-Options":"nosniff"};
const json=(data,status=200)=>NextResponse.json(data,{status,headers:HEADERS});
const expired=()=>json({error:"Sessão expirada. Entre novamente."},401);
export async function POST(req){
 const host=(req.headers.get("host")||"").toLowerCase();
 const origin=req.headers.get("origin");
 const development=process.env.NODE_ENV!=="production";
 if(!allowedOrigin(origin,host,req.headers.get("sec-fetch-site"),development))return json({error:"Origem não autorizada."},403);
 if(!/^application\/json(?:\s*;|$)/i.test(req.headers.get("content-type")||""))return json({error:"Formato inválido."},415);
 if(Number(req.headers.get("content-length")||0)>LIMIT)return json({error:"Solicitação muito grande."},413);
 let body;
 try{const raw=await req.text();if(new TextEncoder().encode(raw).length>LIMIT)return json({error:"Solicitação muito grande."},413);body=JSON.parse(raw)}catch{return json({error:"Solicitação inválida."},400)}
 if(!body||typeof body!=="object"||Array.isArray(body))return json({error:"Solicitação inválida."},400);
 const secure=origin.startsWith("https://"),name=secure?"__Host-tons-master":"tons-master-dev";
 const options={httpOnly:true,secure,sameSite:"strict",path:"/",maxAge:86400};
 const token=req.cookies.get(name)?.value;
 const upstream=(fn,args)=>rpc(fn,args,host.replace(/:\d+$/,""));
 const clear=(response)=>{response.cookies.set(name,"",{...options,maxAge:0});return response};
 try{
  if(body.action==="logout"){
   if(token)await upstream("sair",{p_token:token});
   return clear(json({data:{ok:true}}));
  }
  const args=sanitizeArgs(body.args);
  if(!args||typeof body.nome!=="string")return json({error:"Solicitação inválida."},400);
  if(body.action==="login"){
   if(!LOGIN_RPC.has(body.nome))return json({error:"Operação não permitida."},403);
   const result=await upstream(body.nome,args);
   if(result?.ok&&result?.papel==="master"&&result?.token){
    // Master always uses the password flow and its configured second factor.
    if(body.nome==="google_entrar"){
     await upstream("sair",{p_token:result.token});
     return json({data:{ok:false,erro:"Para entrar como Master, use seu e-mail, senha e autenticador."}});
    }
    const verified=await upstream("master_mfa_status",{p_token:result.token}).catch(()=>null);
    if(!verified?.ok){await upstream("sair",{p_token:result.token}).catch(()=>{});return json({data:{ok:false,erro:"Não foi possível validar a sessão Master."}})}
    if(token&&token!==result.token)await upstream("sair",{p_token:token}).catch(()=>{});
    const response=json({data:{ok:true,papel:"master",nome:result.nome,token:MASTER_MARKER}});
    response.cookies.set(name,result.token,options);
    return response;
   }
   if(result?.ok&&result?.token){
    if(!["admin","cliente","profissional"].includes(result.papel))return json({error:"Resposta de login inválida."},502);
    if(token&&result.papel!=="cliente"){await upstream("sair",{p_token:token});return clear(json({data:result}))}
   }
   return json({data:result});
  }
  if(body.action!=="rpc"||!MASTER_RPC.has(body.nome))return json({error:"Operação não permitida."},403);
  if(!token)return expired();
  // Every exposed operation retains its database authorization and tenant checks.
  const result=await upstream(body.nome,{...args,p_token:token});
  return json({data:result});
 }catch(error){
  if(/sess[aã]o expirada/i.test(error?.message||""))return clear(expired());
  // Never echo upstream exception details or credentials to the browser/log.
  return json({error:"Não foi possível concluir a solicitação. Tente novamente."},502);
 }
}
