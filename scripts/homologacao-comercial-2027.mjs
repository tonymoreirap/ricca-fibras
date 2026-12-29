import {PGlite} from '@electric-sql/pglite';
import {readFileSync} from 'node:fs';
import assert from 'node:assert/strict';
const db = new PGlite();
await db.exec(`
create schema interno; create schema extensions;
create role anon; create role authenticated;
create table public.planos(codigo text primary key,nome text,descricao text,preco numeric,profissionais int,extra_profissional numeric,recursos text[],ordem int,visivel bool,preco_anual numeric,preco_anual_renova numeric);
insert into public.planos values ('essencial','Essencial','',59,1,null,'{}',1,true,590,649),('profissional','Profissional','',119,3,null,'{}',2,true,1190,1309),('salao','Salão','',229,10,20,'{}',3,true,2290,2519);
create table public.empresas(id uuid primary key default gen_random_uuid(), slug text unique, dominio text,nome text,ativa bool default true,modulos jsonb,config jsonb,paleta text,plano text,origem text,situacao text,teste_ate date,vence_em date,ciclo text default 'mensal',anual_promo_usado bool default false,profissionais_extra int default 0,atualizado_em timestamptz,cortesias text[] default '{}');
create table public.contas(id uuid default gen_random_uuid(),empresa_id uuid,papel text,nome text,email text,senha_hash text);
create table public.cobrancas(id uuid primary key default gen_random_uuid(),empresa_id uuid,plano text,valor numeric,meses int,status text default 'pendente',link text,mp_preferencia text,mp_pagamento text,forma text,pago_em timestamptz,valido_ate date,criado_em timestamptz default now(),estornada_em timestamptz);
create table public.horario_funcionamento(empresa_id uuid,dia_semana int,abre text,fecha text);
create table interno.cadastros(ip_hash text,criado_em timestamptz default now());
create table interno.passes(hash text,conta_id uuid,empresa_id uuid,expira timestamptz);
create table interno.segredos(chave text,valor text);
insert into interno.segredos values('mp_token','TEST-FAKE');
create table interno.requests(payload jsonb);
create function interno.hoje() returns date language sql stable as $$select current_setting('test.today')::date$$;
select set_config('test.today','2027-01-31',false);
create function interno.empresa_atual() returns uuid language sql stable as $$select current_setting('test.empresa')::uuid$$;
create function interno.dona_atual(text) returns public.contas language sql as $$select c from public.contas c where c.empresa_id=interno.empresa_atual() limit 1$$;
create function interno.mp(text,text,jsonb) returns jsonb language plpgsql as $$begin insert into interno.requests values($3); return '{"id":"mock","init_point":"https://www.mercadopago.com.br/mock"}';end$$;
create function interno.slug_de(text) returns text language sql as $$select $1$$;
create function interno.slug_reservado(text) returns bool language sql as $$select false$$;
create function interno.ip_do_pedido() returns text language sql as $$select null::text$$;
create function interno.hash(text) returns text language sql as $$select md5($1)$$;
create function interno.senha_hash(text) returns text language sql as $$select md5($1)$$;
create function extensions.gen_random_bytes(int) returns bytea language sql as $$select decode(repeat('ab',$1),'hex')$$;
create function interno.endereco_da_conta(text) returns text language sql as $$select ''::text$$;
create function interno.recursos_empresa(uuid) returns text[] language sql as $$select '{}'::text[]$$;
create function public.planos_publicos() returns jsonb language sql as $$select '{}'::jsonb$$;
insert into public.empresas(id,slug,nome,plano,situacao,vence_em) values ('00000000-0000-0000-0000-000000000001','old','Old','salao','ativa','2027-02-28');
`);
await db.exec(readFileSync(new URL('../supabase/comercial_precos_2027.sql',import.meta.url),'utf8'));
const row=async(q)=> (await db.query(q)).rows[0];
const val=async(q)=>Object.values(await row(q))[0];
const eq=async(q,w,label)=>{assert.equal(Number(await val(q)),Number(w),label);console.log('PASS '+label);};
await eq("select interno.valor_mensal('00000000-0000-0000-0000-000000000001','salao')",229,'existing salon retains 229');
await eq("select interno.preco_oferta_2027('essencial',59.90,date '2027-01-31')",49.90,'cutoff inclusive');
await eq("select interno.preco_oferta_2027('essencial',59.90,date '2027-02-01')",59.90,'new price after cutoff');
const signup=async(slug,plan,paid,annual)=> (await row("select interno.criar_salao_comercial_legado("+ "'"+JSON.stringify({nome:"Demo "+slug,slug,dona_nome:"Demo Test",email:slug+"@example.invalid",whatsapp:"8590000000"+slug.slice(-1),senha:"demo-only-secret",plano:plan,contratar_agora:paid,ciclo:annual?"anual":"mensal"})+"'::jsonb) r")).r;
const trial=await signup('trial1','essencial',false,false);assert.equal(trial.teste_ate,'2027-02-15');assert.equal(trial.pagar,false);console.log('PASS 15-day trial');
const direct=await signup('direct2','essencial',true,false);assert.equal(direct.pagar,true);assert.equal(direct.teste_ate,null);console.log('PASS immediate signup skips trial');
const id=await val("select id from public.empresas where slug='direct2'");await db.exec("select set_config('test.empresa','"+id+"',false)");
const checkout=async(pl,c)=> (await row("select public.admin_mensalidade_ciclo('fake','"+pl+"','"+c+"') r")).r;
const r=await checkout('essencial','mensal');assert.equal(r.valor,49.9);
await eq("select payload->'items'->0->>'unit_price' from interno.requests order by ctid desc limit 1",49.9,'checkout payload essential');
await eq("select payload->'payment_methods'->>'installments' from interno.requests order by ctid desc limit 1",1,'monthly card installments');
assert.equal((await checkout('profissional','mensal')).valor,119.9);assert.equal((await checkout('salao','mensal')).valor,199.9);console.log('PASS professional and salon checkout');
assert.equal((await checkout('essencial','anual')).valor,499);console.log('PASS essential annual checkout');
await db.exec("update public.cobrancas set criado_em='2027-01-31 15:00:00+00' where id='"+r.id+"'");
assert.equal(await val("select interno.cobranca_paga('"+r.id+"','123456','pix')"),true);
await db.exec("select set_config('test.today','2027-02-01',false)");
await eq("select interno.valor_mensal('"+id+"','essencial')",49.9,'active promotional renewal');
const newId=await val("select id from public.empresas where slug='trial1'");
await eq("select interno.valor_mensal('"+newId+"','essencial')",59.9,'trial without payment after cutoff');
await db.exec("update public.empresas set situacao='suspensa' where id='"+id+"'; select interno.atualizar_situacoes()");
await eq("select interno.valor_mensal('"+id+"','essencial')",59.9,'lapsed subscription loses promo');
await eq("select interno.valor_anual('"+newId+"','essencial')",599,'new annual after cutoff');
await eq("select interno.valor_anual('00000000-0000-0000-0000-000000000001','salao')",2290,'existing annual preserved');
await db.exec("select set_config('test.empresa','"+newId+"',false)");
assert.equal((await checkout('essencial','mensal')).valor,59.9);console.log('PASS new checkout after cutoff');
const annualSignup=await signup('annual3','profissional',true,true);
assert.equal(annualSignup.pagar,true);
await eq("select case when ciclo='anual' then 1 else 0 end from public.empresas where slug='annual3'",1,'annual signup cycle persisted');
console.log('All checks passed (isolated PostgreSQL, fake gateway, no real charges)');
if (process.env.MP_TEST_TOKEN_TEMP_2027) {
  // Only create preferences. No payment endpoint, no card details, no real charges.
  const token = process.env.MP_TEST_TOKEN_TEMP_2027;
  const request = async (path, body) => {
    const r = await fetch('https://api.mercadopago.com'+path, {
      method: body ? 'POST' : 'GET',
      headers: {'Authorization':'Bearer '+token,'Content-Type':'application/json'},
      ...(body ? {body:JSON.stringify(body)} : {}),
      signal:AbortSignal.timeout(20000),
    });
    if (!r.ok) {const j=await r.json().catch(()=>({})); throw Error('MP '+path.split('?')[0]+' HTTP '+r.status+' code '+String(j.error??j.code??'unknown').replace(/[^a-zA-Z0-9_-]/g,'').slice(0,60));}
    return r.json();
  };
  const me=await request('/users/me');
  assert.equal(String(me.id),'3928221516','sandbox seller identity must match developer console');
  console.log('PASS seller test identity (no production token)');
  const methods=await request('/v1/payment_methods');
  const pix=methods.some(m=>m.id==='pix' && m.status==='active');
  const card=methods.some(m=>m.payment_type_id==='credit_card' && m.status==='active');
  console.log('Gateway active methods: Pix='+pix+'; credit_card='+card);
  console.log('Gateway methods (ids/types/status): '+JSON.stringify(methods.map(m=>({id:m.id,type:m.payment_type_id,status:m.status}))));
  const requests=(await db.query('select payload from interno.requests order by ctid')).rows;
  const expected=[49.9,119.9,199.9,499,59.9];
  assert.deepEqual(requests.map(x=>x.payload.items[0].unit_price),expected);
  for (const {payload} of requests) {
    // Prevent callbacks to any real tenant; only mock tenant data sent.
    payload.back_urls={success:'https://example.com/td-test/success',pending:'https://example.com/td-test/pending',failure:'https://example.com/td-test/failure'};
    payload.notification_url='https://example.com/td-test/webhook';
    delete payload.payer;
    payload.expiration_date_to=new Date(Date.now()+3600000).toISOString();
    const pref=await request('/checkout/preferences',payload);
    assert.equal(Number(pref.items?.[0]?.unit_price),payload.items[0].unit_price);
    assert.equal(pref.items?.[0]?.currency_id,'BRL');
    assert.equal(pref.external_reference,payload.external_reference);
    assert.ok(pref.id && pref.sandbox_init_point,'sandbox preference missing');
    console.log('PASS real sandbox preference: '+payload.items[0].id+' BRL '+payload.items[0].unit_price.toFixed(2)+'; id='+pref.id);
    if(payload.items[0].id==='plano-essencial' && payload.items[0].unit_price===49.9) console.log('SANDBOX_CHECKOUT '+pref.sandbox_init_point);
  }
  console.log('All external preference checks passed. No payment submitted.');
  assert.ok(card,'test seller must expose credit card');
  if(!pix) console.log('Sandbox seller does not list Pix; production read-only payment-methods and real checkout UI verified separately. No payment submitted.');
}
await db.close();
