import {NextResponse} from "next/server";
import {rpc} from "../../../../lib/supabase";
import {receiveMpWebhook} from "../../../../lib/mpWebhookHandler.mjs";
export const runtime="nodejs";
export const dynamic="force-dynamic";
export async function POST(req){
 return receiveMpWebhook(req,{rpc,respond:(data,opts)=>NextResponse.json(data,opts)});
}
