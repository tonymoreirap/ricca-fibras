-- Business suite complement: manual prepaid-package register and verified private feedback.
create table interno.suite_pacotes (
 id uuid primary key default gen_random_uuid(), empresa_id uuid not null references public.empresas(id),
 celular text not null, nome text not null check(length(nome) between 1 and 100),
 sessoes integer not null check(sessoes between 1 and 100), usadas integer not null default 0 check(usadas>=0 and usadas<=sessoes),
 valor numeric(12,2) not null check(valor>=0), validade date not null, criado timestamptz not null default now()
);
create table interno.suite_resgates (
 pacote_id uuid not null references interno.suite_pacotes(id), agendamento_id uuid not null references public.agendamentos(id),
 criado timestamptz not null default now(), primary key(pacote_id,agendamento_id),unique(agendamento_id)
);
create table interno.suite_avaliacoes (
 agendamento_id uuid primary key references public.agendamentos(id), empresa_id uuid not null references public.empresas(id),
 nota smallint not null check(nota between 1 and 5), criado timestamptz not null default now()
);
alter table interno.suite_pacotes enable row level security;
alter table interno.suite_resgates enable row level security;
alter table interno.suite_avaliacoes enable row level security;
revoke all on interno.suite_pacotes,interno.suite_resgates,interno.suite_avaliacoes from public,anon,authenticated,app_dono,service_role;
create or replace function public.admin_suite_extras(p_token text) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare e uuid:=interno.suite_empresa(p_token);
begin
 return jsonb_build_object('ok',true,
 'pacotes',coalesce((select jsonb_agg(to_jsonb(t)) from (select id,celular,nome,sessoes,usadas,valor,validade from interno.suite_pacotes where empresa_id=e order by criado desc limit 200)t),'[]'),
 'avaliacoes',(select jsonb_build_object('total',count(*),'media',round(avg(nota),2)) from interno.suite_avaliacoes where empresa_id=e),
 'atendimentos',coalesce((select jsonb_agg(to_jsonb(t)) from (select id,codigo,cliente_nome,cliente_celular,servico_nome,inicio from public.agendamentos a where empresa_id=e and status='concluido' and not demo and not exists(select 1 from interno.suite_resgates where agendamento_id=a.id) order by inicio desc limit 200)t),'[]'));
end $$;
create or replace function public.admin_suite_pacote(p_token text,p_acao text,p jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare e uuid:=interno.suite_empresa(p_token); v interno.suite_pacotes; a public.agendamentos; cel text:=p->>'celular';
begin
 if p_acao='criar' then
 if not (exists(select 1 from public.contas where empresa_id=e and papel='cliente' and not demo and celular=cel) or exists(select 1 from public.agendamentos where empresa_id=e and not demo and cliente_celular=cel)) or (p->>'validade')::date<interno.hoje() then return jsonb_build_object('ok',false,'erro','Cliente ou validade inválida.');end if;
 insert into interno.suite_pacotes(empresa_id,celular,nome,sessoes,valor,validade) values(e,cel,btrim(p->>'nome'),(p->>'sessoes')::int,(p->>'valor')::numeric,(p->>'validade')::date);
 elsif p_acao='resgatar' then
 select * into v from interno.suite_pacotes where id=(p->>'id')::uuid and empresa_id=e for update;
 if not found or v.usadas>=v.sessoes then return jsonb_build_object('ok',false,'erro','Pacote sem saldo ou inexistente.');end if;
 select * into a from public.agendamentos where id=(p->>'agendamento')::uuid and empresa_id=e and cliente_celular=v.celular and status='concluido' and not demo and (inicio at time zone 'America/Fortaleza')::date between (v.criado at time zone 'America/Fortaleza')::date and v.validade;
 if not found then return jsonb_build_object('ok',false,'erro','Atendimento não elegível para este pacote.');end if;
 insert into interno.suite_resgates(pacote_id,agendamento_id) values(v.id,a.id) on conflict(agendamento_id) do nothing;
 if not found then return jsonb_build_object('ok',false,'erro','Atendimento já vinculado.');end if;
 update interno.suite_pacotes set usadas=usadas+1 where id=v.id;
 else return jsonb_build_object('ok',false,'erro','Operação inválida.');end if;
 return jsonb_build_object('ok',true);
end $$;
create or replace function public.cliente_suite_avaliacoes(p_token text) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare c public.contas:=interno.conta_da_sessao(p_token,array['cliente']);
begin
 return jsonb_build_object('ok',true,'itens',coalesce((select jsonb_agg(to_jsonb(t)) from (select a.id,a.servico_nome,a.inicio,v.nota from public.agendamentos a left join interno.suite_avaliacoes v on v.agendamento_id=a.id where a.empresa_id=c.empresa_id and a.cliente_celular=c.celular and (c.verificado or a.conta_id=c.id) and a.status='concluido' and not a.demo and not c.demo order by a.inicio desc limit 50)t),'[]'));
end $$;
create or replace function public.cliente_suite_avaliar(p_token text,p_id uuid,p_nota integer) returns jsonb
language plpgsql security definer set search_path='' as $$
declare c public.contas:=interno.conta_da_sessao(p_token,array['cliente']);
begin
 if p_nota is null or p_nota not between 1 and 5 or c.demo or not exists(select 1 from public.agendamentos where id=p_id and empresa_id=c.empresa_id and cliente_celular=c.celular and (c.verificado or conta_id=c.id) and status='concluido' and not demo) then return jsonb_build_object('ok',false,'erro','Atendimento ou avaliação inválidos.');end if;
 insert into interno.suite_avaliacoes(agendamento_id,empresa_id,nota) values(p_id,c.empresa_id,p_nota) on conflict(agendamento_id) do nothing;
 if not found then return jsonb_build_object('ok',false,'erro','Atendimento já avaliado.');end if;
 return jsonb_build_object('ok',true);
end $$;
revoke all on function public.admin_suite_extras(text),public.admin_suite_pacote(text,text,jsonb),public.cliente_suite_avaliacoes(text),public.cliente_suite_avaliar(text,uuid,integer) from public,anon,authenticated,app_dono,service_role;
grant execute on function public.admin_suite_extras(text),public.admin_suite_pacote(text,text,jsonb),public.cliente_suite_avaliacoes(text),public.cliente_suite_avaliar(text,uuid,integer) to anon,authenticated;
notify pgrst,'reload schema';
