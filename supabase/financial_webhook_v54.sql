-- V5.4: authenticated Mercado Pago payment notifications. Existing reconciliation stays active.
create table if not exists interno.mp_webhook_fila (
 id bigint generated always as identity primary key,
 recibo text not null unique, pagamento text not null,
 recebido timestamptz not null default now(), proxima timestamptz not null default now(),
 tentativas int not null default 0, estado text not null default 'pendente'
 check(estado in ('pendente','processado','ignorado','falha')), resultado text, concluido timestamptz
);
alter table interno.mp_webhook_fila enable row level security;
revoke all on interno.mp_webhook_fila from public,anon,authenticated,app_dono,service_role;
create index if not exists mp_webhook_fila_pendente on interno.mp_webhook_fila(proxima,id) where estado='pendente';
create or replace function public.mp_webhook_receber(p_id text,p_request text,p_ts text,p_v1 text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare segredo text; manifesto text; esperado bytea; recebido bytea; diferenca int:=0; i int; t numeric; n int;
begin
 if p_id is null or p_id !~ '^[0-9]{1,30}$' or p_request is null or p_request !~ '^[A-Za-z0-9._:-]{1,160}$'
 or p_ts is null or p_ts !~ '^([0-9]{10}|[0-9]{13})$' or p_v1 is null or p_v1 !~ '^[a-fA-F0-9]{64}$' then
 return jsonb_build_object('estado','invalido');end if;
 t:=p_ts::numeric/case when length(p_ts)=13 then 1000 else 1 end;
 if abs(extract(epoch from clock_timestamp())-t)>600 then return jsonb_build_object('estado','invalido');end if;
 select valor into segredo from interno.segredos where chave='mp_webhook_secret';
 if coalesce(segredo,'')='' then return jsonb_build_object('estado','indisponivel');end if;
 manifesto:='id:'||p_id||';request-id:'||p_request||';ts:'||p_ts||';';
 esperado:=extensions.hmac(convert_to(manifesto,'UTF8'),convert_to(segredo,'UTF8'),'sha256');
 recebido:=decode(p_v1,'hex');
 for i in 0..31 loop diferenca:=diferenca|(get_byte(esperado,i)#get_byte(recebido,i));end loop;
 if diferenca<>0 then return jsonb_build_object('estado','invalido');end if;
 insert into interno.mp_webhook_fila(recibo,pagamento)
 values(encode(extensions.digest(convert_to(manifesto,'UTF8'),'sha256'),'hex'),p_id) on conflict(recibo) do nothing;
 get diagnostics n=row_count;
 return jsonb_build_object('estado',case when n=0 then 'duplicado' else 'recebido' end);
end $$;
-- Only the worker supplies JSON obtained directly from the official authenticated API.
create or replace function interno.mp_webhook_aplicar(p_id text,j jsonb) returns text
language plpgsql security definer set search_path='' as $$
declare c public.cobrancas; e public.empresas; v_hoje date:=interno.hoje();
begin
 if p_id is null or p_id !~ '^[0-9]{1,30}$' or j->>'id' is distinct from p_id
 or j->'live_mode' is distinct from 'true'::jsonb or j->>'currency_id' is distinct from 'BRL'
 or coalesce(j->>'external_reference','') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
 then return 'nao_corresponde';end if;
 select * into c from public.cobrancas where id=(j->>'external_reference')::uuid;
 if not found or c.mp_preferencia is null or c.estornada_em is not null then return 'nao_corresponde';end if;
 if (j->>'transaction_amount')::numeric is distinct from c.valor then return 'valor_divergente';end if;
 if j->>'status'='approved' and coalesce((j->>'transaction_amount_refunded')::numeric,0)=0 then
  if c.status='paga' then return case when c.mp_pagamento=p_id then 'ja_confirmado' else 'pagamento_adicional' end;end if;
  if interno.cobranca_paga(c.id,p_id,j->>'payment_type_id') then return 'confirmado';end if;
  return 'ja_processado';
 end if;
 -- Match the current refund policy, but only for the original payment and charge.
 if c.status='paga' and c.mp_pagamento=p_id and (j->>'status' in ('refunded','charged_back','cancelled')
 or coalesce((j->>'transaction_amount_refunded')::numeric,0)>0.01) then
  perform 1 from public.empresas where id=c.empresa_id for update;
  update public.cobrancas set status='cancelada',estornada_em=now()
  where id=c.id and status='paga' and estornada_em is null and mp_pagamento=p_id;
  if not found then return 'ja_processado';end if;
  update public.empresas set vence_em=(vence_em-make_interval(months=>c.meses))::date,atualizado_em=now()
   where id=c.empresa_id and vence_em is not null returning * into e;
  if e.id is not null then
   update public.empresas set situacao=case when e.vence_em<v_hoje-7 then 'suspensa' when e.vence_em<v_hoje then 'atrasada' else situacao end where id=e.id;
  end if;
  return 'estornado';
 end if;
 return 'sem_alteracao';
end $$;
create or replace function interno.mp_webhook_processar() returns integer
language plpgsql security definer set search_path='' as $$
declare f interno.mp_webhook_fila; j jsonb; r text; n int:=0;
begin
 if not pg_try_advisory_xact_lock(hashtextextended('mp-webhook-worker-v54',0)) then return 0;end if;
 if not exists(select 1 from interno.segredos where chave='mp_webhook_secret' and valor<>'')
 or not exists(select 1 from interno.segredos where chave='mp_token' and valor<>'') then return 0;end if;
 for f in select * from interno.mp_webhook_fila where estado='pendente' and proxima<=now() order by proxima,id limit 3 for update skip locked loop
  begin
   j:=interno.mp('GET','/v1/payments/'||f.pagamento);
   r:=interno.mp_webhook_aplicar(f.pagamento,j);
   update interno.mp_webhook_fila set estado=case when r in ('nao_corresponde','valor_divergente','pagamento_adicional') then 'ignorado' else 'processado' end,
    resultado=r,concluido=now(),tentativas=tentativas+1 where id=f.id;
   n:=n+1;
  exception when others then
   update interno.mp_webhook_fila set tentativas=tentativas+1,estado=case when tentativas+1>=8 then 'falha' else 'pendente' end,
   proxima=now()+make_interval(mins=>least(60,2*(tentativas+1))),resultado='consulta_indisponivel',
   concluido=case when tentativas+1>=8 then now() else null end where id=f.id;
  end;
 end loop;
 delete from interno.mp_webhook_fila where concluido<now()-interval '90 days';
 return n;
end $$;
create or replace function public.master_mp_webhook_status(p_token text) returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 perform interno.so_master(p_token);
 return jsonb_build_object('ok',true,
 'configurado',exists(select 1 from interno.segredos where chave='mp_webhook_secret' and valor<>''),
 'worker',exists(select 1 from cron.job where jobname='mp-webhook-v54' and active),
 'recebidos',(select count(*) from interno.mp_webhook_fila where recebido>=now()-interval '7 days'),
 'pendentes',(select count(*) from interno.mp_webhook_fila where estado='pendente'),
 'falhas',(select count(*) from interno.mp_webhook_fila where estado='falha' and recebido>=now()-interval '7 days'),
 'processados',(select count(*) from interno.mp_webhook_fila where estado='processado' and recebido>=now()-interval '7 days'),
 'ignorados',(select count(*) from interno.mp_webhook_fila where estado='ignorado' and recebido>=now()-interval '7 days'),
 'ultimo',(select max(recebido) from interno.mp_webhook_fila));
end $$;
create or replace function public.master_mp_webhook_config(p_token text,p_senha text,p_segredo text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare c public.contas; erro text; v_chave text:=btrim(coalesce(p_segredo,''));
begin
 c:=interno.so_master(p_token);
 erro:=interno.senha_ok(c,p_senha);
 if erro is not null then return jsonb_build_object('ok',false,'erro',erro);end if;
 if v_chave !~ '^[A-Za-z0-9_-]{16,256}$' or v_chave ~ '^(APP_USR|TEST)-' then
  return jsonb_build_object('ok',false,'erro','Informe a assinatura secreta do webhook, não o Access Token.');end if;
 insert into interno.segredos(chave,valor) values('mp_webhook_secret',v_chave) on conflict(chave) do update set valor=excluded.valor;
 insert into interno.security_audit(evento,conta_id) values('mp_webhook_configurado',c.id);
 return public.master_mp_webhook_status(p_token);
end $$;
revoke all on function public.mp_webhook_receber(text,text,text,text),public.master_mp_webhook_status(text),public.master_mp_webhook_config(text,text,text) from public,anon,authenticated,app_dono,service_role;
grant execute on function public.mp_webhook_receber(text,text,text,text),public.master_mp_webhook_status(text),public.master_mp_webhook_config(text,text,text) to anon,authenticated;
revoke all on function interno.mp_webhook_aplicar(text,jsonb),interno.mp_webhook_processar() from public,anon,authenticated,app_dono,service_role;
select cron.schedule('mp-webhook-v54','* * * * *','select interno.mp_webhook_processar()');
notify pgrst,'reload schema';
