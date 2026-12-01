import test from 'node:test';
import assert from 'node:assert/strict';
import {receiveMpWebhook} from '../lib/mpWebhookHandler.mjs';
const sig='a'.repeat(64), ts='1764567890', url='https://tonsdellas.com.br/api/mercadopago/webhook?data.id=123';
function fixture(estado='recebido'){
 const calls=[];return {calls,run:(options={})=>receiveMpWebhook({url:options.url||url,headers:new Headers({'x-request-id':'fixture-req','x-signature':'ts='+ts+',v1='+sig,...options.headers}),json:()=>{throw Error('body must not be read')}},{rpc:async(fn,args)=>{calls.push({fn,args});if(estado==='error')throw Error('upstream');return {estado}},respond:(data,opts)=>({data,...opts})})};
}
test('accepts signed metadata and does not read payment body',async()=>{const f=fixture(),r=await f.run();assert.equal(r.status,200);assert.deepEqual(f.calls,[{fn:'mp_webhook_receber',args:{p_id:'123',p_request:'fixture-req',p_ts:ts,p_v1:sig}}]);assert.equal(r.headers['Cache-Control'],'no-store')});
test('duplicate acknowledged, no additional processing in HTTP handler',async()=>{assert.equal((await fixture('duplicado').run()).status,200)});
test('invalid signature denied by database',async()=>{assert.equal((await fixture('invalido').run()).status,401)});
test('not configured or unavailable returns retryable response',async()=>{for(const s of ['indisponivel','error','unknown'])assert.equal((await fixture(s).run()).status,503)});
test('missing or repeated payment IDs rejected',async()=>{for(const u of [url.replace('?data.id=123',''),url+'&data.id=456',url.replace('123','abc')]){const f=fixture();assert.equal((await f.run({url:u})).status,400);assert.equal(f.calls.length,0)}});
test('signature missing, malformed or ambiguous rejected before SQL',async()=>{for(const v of ['', 'ts='+ts, 'ts='+ts+',v1=abc','ts='+ts+',v1='+sig+',v1='+sig,'ts=1,v1='+sig]){const f=fixture();assert.equal((await f.run({headers:{'x-signature':v}})).status,400);assert.equal(f.calls.length,0)}});
test('accepts millisecond timestamp without altering signed value',async()=>{const f=fixture();assert.equal((await f.run({headers:{'x-signature':'ts=1764567890000,v1='+sig}})).status,200);assert.equal(f.calls[0].args.p_ts,'1764567890000')});
test('missing or malformed request id rejected',async()=>{for(const v of ['', 'bad;id']){const f=fixture();assert.equal((await f.run({headers:{'x-request-id':v}})).status,400);assert.equal(f.calls.length,0)}});
