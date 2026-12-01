import { NextResponse } from "next/server";
import { rpc } from "../../../lib/supabase";
import { handleMasterSession } from "../../../lib/masterSessionHandler.mjs";
export const runtime="nodejs";
export const dynamic="force-dynamic";
export async function POST(req){
 return handleMasterSession(req,{rpc,respond:(data,options)=>NextResponse.json(data,options),development:process.env.NODE_ENV!=="production"});
}
