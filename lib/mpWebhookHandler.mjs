// Only the signed URL payment ID and signature headers are used. Never trust body values.
export async function receiveMpWebhook(req,{rpc,respond}){
 const reply=(status)=>respond({ok:status===200},{status,headers:{"Cache-Control":"no-store","X-Content-Type-Options":"nosniff"}});
 const url=new URL(req.url);
 const ids=url.searchParams.getAll("data.id"), reqid=req.headers.get("x-request-id")||"", raw=req.headers.get("x-signature")||"";
 if(ids.length!==1||!/^[0-9]{1,30}$/.test(ids[0])||!/^[A-Za-z0-9._:-]{1,160}$/.test(reqid)||raw.length>512)return reply(400);
 const map=new Map();
 for(const item of raw.split(",")){
  const m=item.trim().match(/^(ts|v1)=([0-9a-fA-F]+)$/);
  if(!m||map.has(m[1]))return reply(400);
  map.set(m[1],m[2]);
 }
 const ts=map.get("ts"),v1=map.get("v1");
 if(!/^(\d{10}|\d{13})$/.test(ts||"")||!/^[0-9a-fA-F]{64}$/.test(v1||""))return reply(400);
 try{
  const r=await rpc("mp_webhook_receber",{p_id:ids[0],p_request:reqid,p_ts:ts,p_v1:v1});
  if(r?.estado==="recebido"||r?.estado==="duplicado")return reply(200);
  if(r?.estado==="invalido")return reply(401);
  return reply(503);
 }catch{return reply(503)}
}
