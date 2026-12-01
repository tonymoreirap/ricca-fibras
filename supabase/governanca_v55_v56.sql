-- V5.5 / V5.6: governance only. No backup contents, client records or secrets copied.
create table if not exists interno.governanca_privacidade (
 id uuid primary key default gen_random_uuid(),
 criado_em timestamptz not null default now(),
 atualizado_em timestamptz not null default now(),
 categoria text not null check(categoria in ('acesso','correcao','exclusao','portabilidade','consentimento','outros','incidente')),
 canal text not null check(canal in ('email','whatsapp','salao','outro')),
 referencia text not null check(length(referencia) between 1 and 80),
 estado text not null default 'recebido' check(estado in ('recebido','identidade_verificada','em_analise','concluido','indeferido')),
 prazo date,
 unique(referencia)
);
alter table interno.governanca_privacidade enable row level security;
revoke all on interno.governanca_privacidade from public,anon,authenticated,app_dono,service_role;
create table if not exists interno.governanca_recuperacao (
 id bigint generated always as identity primary key,
 criado_em timestamptz not null default now(),
 tipo text not null check(tipo in ('backup_banco','backup_arquivos','restauracao_isolada')),
 evidencia text not null check(length(evidencia) between 1 and 100),
 data_verificada date not null check(data_verificada<=current_date),
 resultado text not null check(resultado in ('confirmado','falhou'))
);
alter table interno.governanca_recuperacao enable row level security;
revoke all on interno.governanca_recuperacao from public,anon,authenticated,app_dono,service_role;

create or replace function public.master_governanca_status(p_token text) returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 perform interno.so_master(p_token);
 return jsonb_build_object('ok',true,'verificado_em',now(),
 'integridade',jsonb_build_object(
 'tabelas_publicas_sem_rls',(select count(*) from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and not c.relrowsecurity),
 'fks_nao_validadas',(select count(*) from pg_catalog.pg_constraint where contype='f' and not convalidated and connamespace in ('public'::regnamespace,'interno'::regnamespace)),
 'objetos_storage',(select count(*) from storage.objects),
 'arquivos_banco',(select count(*) from public.arquivos)),
 'recuperacao',coalesce((select jsonb_agg(to_jsonb(x) order by criado_em desc) from (select distinct on(tipo) tipo,evidencia,data_verificada,resultado,criado_em from interno.governanca_recuperacao order by tipo,criado_em desc,id desc) x),'[]'::jsonb),
 'privacidade',jsonb_build_object('abertos',(select count(*) from interno.governanca_privacidade where estado not in ('concluido','indeferido')),
 'vencidos',(select count(*) from interno.governanca_privacidade where estado not in ('concluido','indeferido') and prazo<interno.hoje()),
 'concluidos',(select count(*) from interno.governanca_privacidade where estado='concluido'),
 'casos',coalesce((select jsonb_agg(to_jsonb(x) order by criado_em desc) from (select id,categoria,canal,referencia,estado,prazo,criado_em from interno.governanca_privacidade order by (estado not in ('concluido','indeferido')) desc,criado_em desc limit 100) x),'[]'::jsonb)));
end $$;

create or replace function public.master_governanca_recuperacao(p_token text,p_tipo text,p_evidencia text,p_data date,p_resultado text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare c public.contas;
begin
 c:=interno.so_master(p_token);
 if p_tipo is null or p_tipo not in ('backup_banco','backup_arquivos','restauracao_isolada') or p_resultado is null or p_resultado not in ('confirmado','falhou')
 or p_data is null or p_data>current_date or p_evidencia is null or length(btrim(p_evidencia)) not between 1 and 100 or btrim(p_evidencia) !~ '^[A-Za-z0-9 ._:/-]+$'
 then return jsonb_build_object('ok',false,'erro','Informe tipo, data e identificador de evidência válido, sem credenciais.');end if;
 insert into interno.governanca_recuperacao(tipo,evidencia,data_verificada,resultado) values(p_tipo,btrim(p_evidencia),p_data,p_resultado);
 insert into interno.security_audit(evento,conta_id,detalhe) values('recuperacao_evidencia',c.id,jsonb_build_object('tipo',p_tipo,'resultado',p_resultado));
 return jsonb_build_object('ok',true);
end $$;

create or replace function public.master_governanca_caso(p_token text,p_categoria text,p_canal text,p_referencia text,p_prazo date default null) returns jsonb
language plpgsql security definer set search_path='' as $$
declare c public.contas; v_id uuid;
begin
 c:=interno.so_master(p_token);
 if p_categoria is null or p_categoria not in ('acesso','correcao','exclusao','portabilidade','consentimento','outros','incidente')
 or p_canal is null or p_canal not in ('email','whatsapp','salao','outro')
 or p_referencia is null or length(btrim(p_referencia)) not between 1 and 80 or btrim(p_referencia) !~ '^[A-Za-z0-9._-]+$'
 then return jsonb_build_object('ok',false,'erro','Informe uma referência interna sem nomes, e-mails ou outros dados pessoais.');end if;
 insert into interno.governanca_privacidade(categoria,canal,referencia,prazo) values(p_categoria,p_canal,btrim(p_referencia),p_prazo) on conflict(referencia) do nothing returning id into v_id;
 if v_id is null then return jsonb_build_object('ok',false,'erro','Referência já registrada.');end if;
 insert into interno.security_audit(evento,conta_id,referencia,detalhe) values('lgpd_caso_criado',c.id,v_id,jsonb_build_object('categoria',p_categoria));
 return jsonb_build_object('ok',true,'id',v_id);
end $$;

create or replace function public.master_governanca_caso_status(p_token text,p_id uuid,p_estado text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare c public.contas; anterior text;
begin
 c:=interno.so_master(p_token);
 select estado into anterior from interno.governanca_privacidade where id=p_id for update;
 if not found then return jsonb_build_object('ok',false,'erro','Protocolo inexistente.');end if;
 if p_estado is null or not ((anterior='recebido' and p_estado='identidade_verificada') or (anterior='identidade_verificada' and p_estado='em_analise') or (anterior='em_analise' and p_estado in ('concluido','indeferido'))) then return jsonb_build_object('ok',false,'erro','Transição não permitida. Verifique a identidade e analise a solicitação antes de concluir.');end if;
 update interno.governanca_privacidade set estado=p_estado,atualizado_em=now() where id=p_id;
 insert into interno.security_audit(evento,conta_id,referencia,detalhe) values('lgpd_caso_status',c.id,p_id,jsonb_build_object('antes',anterior,'depois',p_estado));
 return jsonb_build_object('ok',true);
end $$;
revoke all on function public.master_governanca_status(text),public.master_governanca_recuperacao(text,text,text,date,text),public.master_governanca_caso(text,text,text,text,date),public.master_governanca_caso_status(text,uuid,text) from public,anon,authenticated,app_dono,service_role;
grant execute on function public.master_governanca_status(text),public.master_governanca_recuperacao(text,text,text,date,text),public.master_governanca_caso(text,text,text,text,date),public.master_governanca_caso_status(text,uuid,text) to anon,authenticated;
notify pgrst,'reload schema';
