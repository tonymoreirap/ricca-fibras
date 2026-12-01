-- Additive business suite. No changes to appointment/payment semantics.
create table interno.suite_clientes (
 empresa_id uuid not null references public.empresas(id),
 celular text not null, marketing boolean not null default false,
 atualizado timestamptz not null default now(), primary key(empresa_id,celular)
);
create table interno.suite_insumos (
 id uuid primary key default gen_random_uuid(), empresa_id uuid not null references public.empresas(id),
 nome text not null check(length(nome) between 1 and 100), unidade text not null check(length(unidade) between 1 and 20),
 saldo numeric(12,3) not null check(saldo>=0), minimo numeric(12,3) not null check(minimo>=0),
 custo numeric(12,2) not null check(custo>=0), unique(empresa_id,nome)
);
create table interno.suite_movimentos (
 id uuid primary key default gen_random_uuid(), empresa_id uuid not null references public.empresas(id), insumo_id uuid not null references interno.suite_insumos(id),
 quantidade numeric(12,3) not null check(quantidade<>0), criado timestamptz not null default now(), conta_id uuid not null references public.contas(id)
);
create table interno.suite_espera (
 id uuid primary key default gen_random_uuid(), empresa_id uuid not null references public.empresas(id),
 celular text not null, servico text not null check(length(servico) between 1 and 100), dia date not null,
 estado text not null default 'aguardando' check(estado in ('aguardando','contatado','encerrado')), criado timestamptz not null default now()
);
create table interno.suite_vitrine (
 empresa_id uuid primary key references public.empresas(id), publicada boolean not null default false,
 cidade text not null check(length(cidade) between 1 and 80), uf text not null check(uf in ('AC','AL','AP','AM','BA','CE','DF','ES','GO','MA','MT','MS','MG','PA','PB','PR','PE','PI','RJ','RN','RS','RO','RR','SC','SP','SE','TO')),
 categoria text not null check(categoria in ('unhas','cilios','cabelos','estetica','maquiagem','outros'))
);
alter table interno.suite_clientes enable row level security;
alter table interno.suite_insumos enable row level security;
alter table interno.suite_movimentos enable row level security;
alter table interno.suite_espera enable row level security;
alter table interno.suite_vitrine enable row level security;
revoke all on interno.suite_clientes,interno.suite_insumos,interno.suite_movimentos,interno.suite_espera,interno.suite_vitrine from public,anon,authenticated,app_dono,service_role;
create or replace function interno.suite_empresa(p_token text) returns uuid
language plpgsql stable security definer set search_path='' as $$
declare c public.contas; e uuid;
begin
 c:=interno.conta_da_sessao(p_token,array['admin','master']);
 e:=interno.empresa_atual();
 if e is null or (c.papel<>'master' and c.empresa_id is distinct from e) or not exists(select 1 from public.empresas where id=e and ativa and situacao in ('ativa','teste')) then raise exception 'Salão indisponível.';end if;
 return e;
end $$;
create or replace function public.admin_suite(p_token text) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare e uuid:=interno.suite_empresa(p_token); r jsonb;
begin
 with a as (select * from public.agendamentos where empresa_id=e and not demo),
 cel as (select celular from public.contas where empresa_id=e and papel='cliente' and not demo and celular is not null union select cliente_celular from a),
 crm as (select x.celular,coalesce((select nome from public.contas where empresa_id=e and papel='cliente' and not demo and celular=x.celular limit 1), (select cliente_nome from a where cliente_celular=x.celular order by inicio desc limit 1)) nome,
 (select max(fim) from a where cliente_celular=x.celular and status='concluido') ultimo,
 (select count(*) from a where cliente_celular=x.celular and status='concluido') visitas,
 (select coalesce(sum(valor),0) from a where cliente_celular=x.celular and status='concluido') total,
 exists(select 1 from a where cliente_celular=x.celular and inicio>now() and status in ('confirmado','aguardando_sinal','aguardando_confirmacao')) futuro,
 coalesce((select marketing from interno.suite_clientes where empresa_id=e and celular=x.celular),false) marketing
 from cel x where x.celular<>'')
 select jsonb_build_object('ok',true,'clientes',coalesce((select jsonb_agg(to_jsonb(t)) from (select * from crm order by ultimo desc nulls last limit 500)t),'[]'),
 'total_clientes',(select count(*) from crm),
 'recuperar',(select count(*) from crm where ultimo<now()-interval '30 days' and not futuro),
 'faturado_mes',(select coalesce(sum(valor),0) from a where status='concluido' and inicio>=date_trunc('month',now() at time zone 'America/Fortaleza') at time zone 'America/Fortaleza' and inicio<=now()),
 'cancelados_30d',(select count(*) from a where status='cancelado' and inicio>=now()-interval '30 days' and inicio<=now()),
 'insumos',coalesce((select jsonb_agg(to_jsonb(t)) from (select id,nome,unidade,saldo,minimo,custo from interno.suite_insumos where empresa_id=e order by nome limit 500)t),'[]'),
 'espera',coalesce((select jsonb_agg(to_jsonb(t)) from (select w.id,w.celular,w.servico,w.dia,w.estado,c.nome from interno.suite_espera w left join crm c on c.celular=w.celular where w.empresa_id=e and w.estado<>'encerrado' order by w.dia,w.criado limit 200)t),'[]'),
 'vitrine',(select jsonb_build_object('publicada',publicada,'cidade',cidade,'uf',uf,'categoria',categoria) from interno.suite_vitrine where empresa_id=e)) into r;
 return r;
end $$;
create or replace function public.admin_suite_acao(p_token text,p_acao text,p jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare e uuid:=interno.suite_empresa(p_token); c public.contas:=interno.conta_da_sessao(p_token,array['admin','master']); cel text:=p->>'celular'; iid uuid; qtd numeric; v_saldo numeric;
begin
 if p_acao in ('marketing','espera') then
  if cel is null or not (exists(select 1 from public.contas where empresa_id=e and papel='cliente' and not demo and celular=cel) or exists(select 1 from public.agendamentos where empresa_id=e and not demo and cliente_celular=cel)) then return jsonb_build_object('ok',false,'erro','Cliente não encontrado no salão.');end if;
 end if;
 case p_acao
 when 'marketing' then
 if jsonb_typeof(p->'autorizado') is distinct from 'boolean' then raise exception 'Autorização inválida.';end if;
 insert into interno.suite_clientes(empresa_id,celular,marketing) values(e,cel,(p->>'autorizado')::boolean) on conflict(empresa_id,celular) do update set marketing=excluded.marketing,atualizado=now();
 when 'insumo' then
 insert into interno.suite_insumos(empresa_id,nome,unidade,saldo,minimo,custo) values(e,btrim(p->>'nome'),btrim(p->>'unidade'),0,(p->>'minimo')::numeric,(p->>'custo')::numeric);
 when 'movimento' then
 iid:=(p->>'id')::uuid;qtd:=(p->>'quantidade')::numeric;
 if qtd is null or qtd=0 or abs(qtd)>100000 or qtd<>round(qtd,3) then raise exception 'Quantidade inválida.';end if;
 update interno.suite_insumos set saldo=saldo+qtd where id=iid and empresa_id=e and saldo+qtd>=0 returning saldo into v_saldo;
 if not found then return jsonb_build_object('ok',false,'erro','Insumo não encontrado ou saldo insuficiente.');end if;
 insert into interno.suite_movimentos(empresa_id,insumo_id,quantidade,conta_id) values(e,iid,qtd,c.id);
 when 'espera' then
 if (p->>'dia')::date<interno.hoje() then raise exception 'Data anterior à atual.';end if;
 insert into interno.suite_espera(empresa_id,celular,servico,dia) values(e,cel,btrim(p->>'servico'),(p->>'dia')::date);
 when 'espera_status' then
 update interno.suite_espera set estado=p->>'estado' where id=(p->>'id')::uuid and empresa_id=e and ((estado='aguardando' and p->>'estado' in ('contatado','encerrado')) or (estado='contatado' and p->>'estado'='encerrado'));
 if not found then return jsonb_build_object('ok',false,'erro','Registro ou transição inválida.');end if;
 when 'vitrine' then
 if jsonb_typeof(p->'publicada') is distinct from 'boolean' then raise exception 'Escolha publicação ou ocultação.';end if;
 insert into interno.suite_vitrine(empresa_id,publicada,cidade,uf,categoria) values(e,(p->>'publicada')::boolean,btrim(p->>'cidade'),p->>'uf',p->>'categoria') on conflict(empresa_id) do update set publicada=excluded.publicada,cidade=excluded.cidade,uf=excluded.uf,categoria=excluded.categoria;
 else return jsonb_build_object('ok',false,'erro','Operação inválida.');
 end case;
 return jsonb_build_object('ok',true);
end $$;
create or replace function public.suite_vitrine_publica() returns jsonb
language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(to_jsonb(t)),'[]') from (select e.nome,e.slug,interno.host_empresa(e) as host,v.cidade,v.uf,v.categoria from interno.suite_vitrine v join public.empresas e on e.id=v.empresa_id where v.publicada and e.ativa and e.situacao in ('ativa','teste') and e.slug ~ '^[a-z0-9-]+$' order by e.nome limit 500)t
$$;
create or replace function public.master_suite_status(p_token text) returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 perform interno.so_master(p_token);
 return jsonb_build_object('ok',true,'saloes_publicados',(select count(*) from interno.suite_vitrine v join public.empresas e on e.id=v.empresa_id where v.publicada and e.ativa and e.situacao in ('ativa','teste')),
 'webhook_pendentes',(select count(*) from interno.mp_webhook_fila where estado='pendente'),
 'webhook_falhas',(select count(*) from interno.mp_webhook_fila where estado='falha'),
 'saloes_sem_atividade_30d',(select count(*) from public.empresas e where e.ativa and not exists(select 1 from public.agendamentos a where a.empresa_id=e.id and not a.demo and a.criado_em>=now()-interval '30 days')),
 'geografia',coalesce((select jsonb_agg(to_jsonb(t)) from (select v.uf,count(*) total from interno.suite_vitrine v join public.empresas e on e.id=v.empresa_id where v.publicada and e.ativa and e.situacao in ('ativa','teste') group by v.uf order by count(*) desc)t),'[]'));
end $$;
revoke all on function interno.suite_empresa(text),public.admin_suite(text),public.admin_suite_acao(text,text,jsonb),public.suite_vitrine_publica(),public.master_suite_status(text) from public,anon,authenticated,app_dono,service_role;
grant execute on function public.admin_suite(text),public.admin_suite_acao(text,text,jsonb),public.suite_vitrine_publica(),public.master_suite_status(text) to anon,authenticated;
notify pgrst,'reload schema';
