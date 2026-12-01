-- Experience V8: additive, private data. Existing appointment and billing rules unchanged.
create table interno.exp_perfil (
 conta_id uuid primary key references public.contas(id), empresa_id uuid not null references public.empresas(id),
 fotos boolean not null default false, favorita uuid references public.equipe(id), estilo text not null default '' check(length(estilo)<=200),
 atualizado timestamptz not null default now()
);
create table interno.exp_diario (
 agendamento_id uuid primary key references public.agendamentos(id), empresa_id uuid not null references public.empresas(id),
 conta_id uuid not null references public.contas(id), produtos text not null default '' check(length(produtos)<=500),
 cuidados text not null default '' check(length(cuidados)<=1000), estilo text not null default '' check(length(estilo)<=200),
 antes text check(length(antes)<=180000), depois text check(length(depois)<=180000),
 custo_material numeric(12,2) check(custo_material>=0),
 atualizado timestamptz not null default now()
);
create table interno.exp_clube (
 empresa_id uuid primary key references public.empresas(id), ativo boolean not null default false,
 inicio timestamptz not null default 'infinity', pontos int not null check(pontos between 1 and 1000),
 custo int not null check(custo between 1 and 100000), beneficio text not null check(length(beneficio) between 1 and 120),
 meta numeric(12,2) not null default 0 check(meta>=0)
);
create table interno.exp_resgates (
 id uuid primary key default gen_random_uuid(), empresa_id uuid not null references public.empresas(id), conta_id uuid not null references public.contas(id),
 pontos int not null check(pontos>0), beneficio text not null, estado text not null default 'solicitado' check(estado in ('solicitado','entregue','recusado')), criado timestamptz not null default now()
);
create table interno.exp_pedidos (
 id uuid primary key default gen_random_uuid(), empresa_id uuid not null references public.empresas(id), conta_id uuid not null references public.contas(id),
 tipo text not null check(tipo in ('encaixe','reagendar','inspiracao')), agendamento_id uuid references public.agendamentos(id),
 dia date, texto text not null check(length(texto) between 1 and 300), estado text not null default 'aberto' check(estado in ('aberto','respondido','encerrado')),
 resposta text not null default '' check(length(resposta)<=300), criado timestamptz not null default now()
);
alter table interno.exp_perfil enable row level security;
alter table interno.exp_diario enable row level security;
alter table interno.exp_clube enable row level security;
alter table interno.exp_resgates enable row level security;
alter table interno.exp_pedidos enable row level security;
revoke all on interno.exp_perfil,interno.exp_diario,interno.exp_clube,interno.exp_resgates,interno.exp_pedidos from public,anon,authenticated,app_dono,service_role;
create table interno.exp_indicadores (
 conta_id uuid primary key references public.contas(id), empresa_id uuid not null references public.empresas(id),
 codigo text not null unique default encode(extensions.gen_random_bytes(8),'hex'), criado timestamptz not null default now()
);
create table interno.exp_indicacoes (
 indicada uuid primary key references public.contas(id), indicador uuid not null references interno.exp_indicadores(conta_id),
 empresa_id uuid not null references public.empresas(id), criado timestamptz not null default now(), check(indicada<>indicador)
);
alter table interno.exp_indicadores enable row level security;
alter table interno.exp_indicacoes enable row level security;
revoke all on interno.exp_indicadores,interno.exp_indicacoes from public,anon,authenticated,app_dono,service_role;
create or replace function interno.exp_cliente(p_token text) returns public.contas
language plpgsql stable security definer set search_path='' as $$
declare c public.contas;
begin
 c:=interno.conta_da_sessao(p_token,array['cliente']);
 if c.demo or not c.verificado or not exists(select 1 from public.empresas where id=c.empresa_id and ativa and situacao in ('ativa','teste')) then raise exception 'Confirme seu cadastro com o salão para acessar Minha Beleza.';end if;
 return c;
end $$;
create or replace function interno.exp_saldo(e uuid,c uuid) returns bigint
language sql stable security definer set search_path='' as $$
 select coalesce((select count(*)*k.pontos from public.agendamentos a where a.empresa_id=e and a.conta_id=c and a.status='concluido' and not a.demo and a.fim>=k.inicio and a.fim<=now()),0)
+ coalesce((select count(*)*k.pontos from interno.exp_indicacoes i where i.empresa_id=e and i.indicador=c and i.criado>=k.inicio and exists(select 1 from public.agendamentos a where a.empresa_id=e and a.conta_id=i.indicada and a.status='concluido' and not a.demo and a.inicio>=i.criado and a.fim<=now())),0)
 - coalesce((select sum(r.pontos) from interno.exp_resgates r where r.empresa_id=e and r.conta_id=c and r.estado in ('solicitado','entregue')),0)
 from interno.exp_clube k where k.empresa_id=e
$$;
create or replace function public.cliente_experience(p_token text) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare c public.contas:=interno.exp_cliente(p_token); e uuid:=c.empresa_id;
begin
 return jsonb_build_object('ok',true,'nome',c.nome,
 'perfil',(select jsonb_build_object('fotos',fotos,'favorita',favorita,'estilo',estilo) from interno.exp_perfil where conta_id=c.id and empresa_id=e),
 'equipe',coalesce((select jsonb_agg(to_jsonb(t)) from (select id,nome from public.equipe where empresa_id=e and ativo order by nome)t),'[]'),
 'agenda',coalesce((select jsonb_agg(to_jsonb(t) order by inicio desc) from (select id,codigo,servico,servico_nome,profissional_nome,inicio,fim,valor,sinal,status from public.agendamentos where empresa_id=e and cliente_celular=c.celular and not demo order by inicio desc limit 100)t),'[]'),
 'diario',coalesce((select jsonb_agg(to_jsonb(t)) from (select d.agendamento_id,a.servico_nome,a.inicio,d.produtos,d.cuidados,d.estilo,(d.antes is not null and p.fotos) as tem_antes,(d.depois is not null and p.fotos) as tem_depois from interno.exp_diario d join public.agendamentos a on a.id=d.agendamento_id left join interno.exp_perfil p on p.conta_id=d.conta_id and p.empresa_id=e where d.empresa_id=e and d.conta_id=c.id order by a.inicio desc limit 50)t),'[]'),
 'pacotes',coalesce((select jsonb_agg(to_jsonb(t)) from (select nome,sessoes,usadas,validade from interno.suite_pacotes where empresa_id=e and celular=c.celular order by criado desc limit 50)t),'[]'),
 'clube',(select jsonb_build_object('ativo',ativo,'pontos',pontos,'custo',custo,'beneficio',beneficio,'saldo',greatest(0,interno.exp_saldo(e,c.id))) from interno.exp_clube where empresa_id=e),
 'indicacao',jsonb_build_object('codigo',(select codigo from interno.exp_indicadores where conta_id=c.id and empresa_id=e),'usou',exists(select 1 from interno.exp_indicacoes where indicada=c.id and empresa_id=e),'confirmadas',(select count(*) from interno.exp_indicacoes i where i.indicador=c.id and i.empresa_id=e and exists(select 1 from public.agendamentos a where a.empresa_id=e and a.conta_id=i.indicada and a.status='concluido' and not a.demo and a.inicio>=i.criado and a.fim<=now()))),
 'resgates',coalesce((select jsonb_agg(to_jsonb(t)) from (select id,pontos,beneficio,estado,criado from interno.exp_resgates where empresa_id=e and conta_id=c.id order by criado desc limit 50)t),'[]'),
 'pedidos',coalesce((select jsonb_agg(to_jsonb(t)) from (select id,tipo,dia,texto,estado,resposta,criado from interno.exp_pedidos where empresa_id=e and conta_id=c.id order by criado desc limit 50)t),'[]'));
end $$;
create or replace function public.cliente_experience_acao(p_token text,p_acao text,p jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare c public.contas:=interno.exp_cliente(p_token); e uuid:=c.empresa_id; k interno.exp_clube; aid uuid; fav uuid; indicador_id uuid;
begin
 perform pg_advisory_xact_lock(hashtextextended('exp-client:'||c.id::text,0));
 case p_acao
 when 'perfil' then
 fav:=nullif(p->>'favorita','')::uuid;
 if fav is not null and not exists(select 1 from public.equipe where id=fav and empresa_id=e and ativo) then raise exception 'Profissional inválida.';end if;
 if jsonb_typeof(p->'fotos') is distinct from 'boolean' then raise exception 'Escolha a autorização de fotos.';end if;
 insert into interno.exp_perfil(conta_id,empresa_id,fotos,favorita,estilo) values(c.id,e,(p->>'fotos')::boolean,fav,coalesce(p->>'estilo','')) on conflict(conta_id) do update set fotos=excluded.fotos,favorita=excluded.favorita,estilo=excluded.estilo,atualizado=now() where interno.exp_perfil.empresa_id=e;
 if not (p->>'fotos')::boolean then update interno.exp_diario set antes=null,depois=null where empresa_id=e and conta_id=c.id;end if;
 when 'pedido' then
 if (select count(*) from interno.exp_pedidos where empresa_id=e and conta_id=c.id and estado='aberto')>=5 then raise exception 'Limite de pedidos em aberto.';end if;
 aid:=nullif(p->>'agendamento','')::uuid;
 if p->>'tipo'='reagendar' and (aid is null or not exists(select 1 from public.agendamentos where id=aid and empresa_id=e and cliente_celular=c.celular and not demo and inicio>now() and status in ('confirmado','aguardando_sinal','aguardando_confirmacao'))) then raise exception 'Horário não elegível.';end if;
 if aid is not null and not exists(select 1 from public.agendamentos where id=aid and empresa_id=e and cliente_celular=c.celular and not demo) then raise exception 'Atendimento inválido.';end if;
 if p->>'tipo' in ('encaixe','reagendar') and (nullif(p->>'dia','') is null or (p->>'dia')::date<interno.hoje() or (p->>'dia')::date>interno.hoje()+120) then raise exception 'Data inválida.';end if;
 insert into interno.exp_pedidos(empresa_id,conta_id,tipo,agendamento_id,dia,texto) values(e,c.id,p->>'tipo',aid,nullif(p->>'dia','')::date,btrim(p->>'texto'));
 when 'gerar_indicacao' then
 if not exists(select 1 from interno.exp_clube where empresa_id=e and ativo) then raise exception 'Clube indisponível.';end if;
 insert into interno.exp_indicadores(conta_id,empresa_id) values(c.id,e) on conflict(conta_id) do nothing;
 when 'usar_indicacao' then
 if not exists(select 1 from interno.exp_clube where empresa_id=e and ativo) then raise exception 'Clube indisponível.';end if;
 select conta_id into indicador_id from interno.exp_indicadores where empresa_id=e and codigo=lower(btrim(p->>'codigo'));
 if indicador_id is null or indicador_id=c.id or exists(select 1 from public.agendamentos where empresa_id=e and cliente_celular=c.celular and not demo and status='concluido') then raise exception 'Código inválido ou cliente já atendida.';end if;
 insert into interno.exp_indicacoes(indicada,indicador,empresa_id) values(c.id,indicador_id,e) on conflict(indicada) do nothing;
 if not found then raise exception 'Indicação já registrada.';end if;
 when 'resgate' then
 select * into k from interno.exp_clube where empresa_id=e and ativo for share;
 if not found or coalesce(interno.exp_saldo(e,c.id),0)<k.custo then raise exception 'Saldo insuficiente ou clube indisponível.';end if;
 if exists(select 1 from interno.exp_resgates where empresa_id=e and conta_id=c.id and estado='solicitado') then raise exception 'Já existe um resgate em análise.';end if;
 insert into interno.exp_resgates(empresa_id,conta_id,pontos,beneficio) values(e,c.id,k.custo,k.beneficio);
 else raise exception 'Operação inválida.';end case;
 return jsonb_build_object('ok',true);
end $$;
create or replace function public.cliente_experience_foto(p_token text,p_id uuid,p_lado text) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare c public.contas:=interno.exp_cliente(p_token); v text;
begin
 if p_lado is null or p_lado not in ('antes','depois') then raise exception 'Foto inválida.';end if;
 select case when p_lado='antes' then d.antes else d.depois end into v from interno.exp_diario d join interno.exp_perfil p on p.conta_id=d.conta_id and p.empresa_id=d.empresa_id and p.fotos where d.agendamento_id=p_id and d.empresa_id=c.empresa_id and d.conta_id=c.id;
 return jsonb_build_object('ok',v is not null,'base64',v);
end $$;
create or replace function public.admin_experience(p_token text) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare e uuid:=interno.suite_empresa(p_token); m timestamptz:=date_trunc('month',now() at time zone 'America/Fortaleza') at time zone 'America/Fortaleza';
begin
 return jsonb_build_object('ok',true,
 'agenda',coalesce((select jsonb_agg(to_jsonb(t)) from (select a.id,a.cliente_nome,a.servico_nome,a.inicio,c.id conta_id,coalesce(p.fotos,false) fotos,d.produtos,d.cuidados,d.estilo,d.custo_material,(d.antes is not null) tem_antes,(d.depois is not null) tem_depois from public.agendamentos a join public.contas c on c.id=a.conta_id and c.celular=a.cliente_celular and c.empresa_id=e and c.papel='cliente' and c.verificado and not c.demo left join interno.exp_perfil p on p.conta_id=c.id and p.empresa_id=e left join interno.exp_diario d on d.agendamento_id=a.id and d.empresa_id=e where a.empresa_id=e and a.status='concluido' and not a.demo order by a.inicio desc limit 100)t),'[]'),
 'pedidos',coalesce((select jsonb_agg(to_jsonb(t)) from (select p.id,p.tipo,p.dia,p.texto,p.estado,p.resposta,p.criado,c.nome from interno.exp_pedidos p join public.contas c on c.id=p.conta_id and c.empresa_id=e where p.empresa_id=e order by (p.estado='aberto') desc,p.criado desc limit 100)t),'[]'),
 'resgates',coalesce((select jsonb_agg(to_jsonb(t)) from (select r.id,r.pontos,r.beneficio,r.estado,r.criado,c.nome from interno.exp_resgates r join public.contas c on c.id=r.conta_id and c.empresa_id=e where r.empresa_id=e order by (r.estado='solicitado') desc,r.criado desc limit 100)t),'[]'),
 'clube',(select to_jsonb(k)-'empresa_id' from interno.exp_clube k where empresa_id=e),
 'serie',coalesce((select jsonb_agg(to_jsonb(t) order by mes) from (select g::date mes,coalesce((select sum(a.valor) from public.agendamentos a where a.empresa_id=e and not a.demo and a.status='concluido' and a.inicio>=g and a.inicio<g+interval '1 month' and a.inicio<=now()),0) valor from generate_series(m-interval '5 months',m,interval '1 month') g)t),'[]'),
 'servicos',coalesce((select jsonb_agg(to_jsonb(t)) from (select a.servico_nome, count(*) qtd,sum(a.valor) faturado,count(d.custo_material) custos_informados,coalesce(sum(d.custo_material),0) custo_material,coalesce(sum(a.valor*coalesce(q.comissao_pct,0)/100),0) comissao_estimada from public.agendamentos a left join interno.exp_diario d on d.agendamento_id=a.id and d.empresa_id=e left join public.equipe q on q.id=a.profissional_id and q.empresa_id=e where a.empresa_id=e and a.status='concluido' and not a.demo and a.inicio>=m and a.inicio<=now() group by a.servico_nome order by sum(a.valor) desc limit 50)t),'[]'),
 'metricas',jsonb_build_object('faturado',(select coalesce(sum(valor),0) from public.agendamentos where empresa_id=e and status='concluido' and not demo and inicio>=m and inicio<=now()),
 'anterior',(select coalesce(sum(valor),0) from public.agendamentos where empresa_id=e and status='concluido' and not demo and inicio>=m-interval '1 month' and inicio<m),
 'atendimentos',(select count(*) from public.agendamentos where empresa_id=e and status='concluido' and not demo and inicio>=m and inicio<=now()),
 'ticket',(select coalesce(round(avg(valor),2),0) from public.agendamentos where empresa_id=e and status='concluido' and not demo and inicio>=m and inicio<=now()),
 'avaliacao',(select round(avg(nota),2) from interno.suite_avaliacoes where empresa_id=e),
 'cancelados',(select count(*) from public.agendamentos where empresa_id=e and status='cancelado' and not demo and inicio>=m and inicio<=now())));
end $$;
create or replace function public.admin_experience_acao(p_token text,p_acao text,p jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare e uuid:=interno.suite_empresa(p_token); a public.agendamentos; cid uuid; foto text; lado text;
begin
 case p_acao
 when 'clube' then
 if jsonb_typeof(p->'ativo') is distinct from 'boolean' then raise exception 'Configuração inválida.';end if;
 -- Rate cannot be retroactively altered once configured; benefit and target can change.
 insert into interno.exp_clube(empresa_id,ativo,inicio,pontos,custo,beneficio,meta) values(e,(p->>'ativo')::boolean,case when (p->>'ativo')::boolean then now() else 'infinity'::timestamptz end,(p->>'pontos')::int,(p->>'custo')::int,btrim(p->>'beneficio'),(p->>'meta')::numeric) on conflict(empresa_id) do update set ativo=excluded.ativo,inicio=least(interno.exp_clube.inicio,excluded.inicio),custo=excluded.custo,beneficio=excluded.beneficio,meta=excluded.meta;
 when 'diario','foto' then
 select * into a from public.agendamentos where id=(p->>'id')::uuid and empresa_id=e and status='concluido' and not demo;
 if not found then raise exception 'Atendimento inválido.';end if;
 select id into cid from public.contas where id=a.conta_id and celular=a.cliente_celular and empresa_id=e and papel='cliente' and verificado and not demo;
 if cid is null then raise exception 'Cliente precisa ter conta confirmada e vinculada.';end if;
 perform pg_advisory_xact_lock(hashtextextended('exp-client:'||cid::text,0));
 if p_acao='diario' then
 insert into interno.exp_diario(agendamento_id,empresa_id,conta_id,produtos,cuidados,estilo,custo_material) values(a.id,e,cid,coalesce(p->>'produtos',''),coalesce(p->>'cuidados',''),coalesce(p->>'estilo',''),nullif(p->>'custo_material','')::numeric) on conflict(agendamento_id) do update set produtos=excluded.produtos,cuidados=excluded.cuidados,estilo=excluded.estilo,custo_material=excluded.custo_material,atualizado=now() where interno.exp_diario.empresa_id=e and interno.exp_diario.conta_id=cid;
 else
 if not exists(select 1 from interno.exp_perfil where conta_id=cid and empresa_id=e and fotos) then raise exception 'Cliente ainda não autorizou fotos privadas.';end if;
 lado:=p->>'lado';foto:=p->>'base64';
 if lado is null or lado not in ('antes','depois') or foto is null or length(foto) not between 20 and 180000 or foto !~ '^[A-Za-z0-9+/]+={0,2}$' or substring(decode(foto,'base64') from 1 for 3)<>decode('ffd8ff','hex') then raise exception 'Imagem JPEG inválida ou muito grande.';end if;
 insert into interno.exp_diario(agendamento_id,empresa_id,conta_id) values(a.id,e,cid) on conflict(agendamento_id) do nothing;
 update interno.exp_diario set antes=case when lado='antes' then foto else antes end,depois=case when lado='depois' then foto else depois end,atualizado=now() where agendamento_id=a.id and empresa_id=e and conta_id=cid;
 end if;
 when 'pedido' then
 update interno.exp_pedidos set estado=p->>'estado',resposta=coalesce(p->>'resposta','') where id=(p->>'id')::uuid and empresa_id=e and ((estado='aberto' and p->>'estado' in ('respondido','encerrado')) or (estado='respondido' and p->>'estado'='encerrado'));
 if not found then raise exception 'Pedido inválido.';end if;
 when 'resgate' then
 update interno.exp_resgates set estado=p->>'estado' where id=(p->>'id')::uuid and empresa_id=e and estado='solicitado' and p->>'estado' in ('entregue','recusado');
 if not found then raise exception 'Resgate inválido.';end if;
 else raise exception 'Operação inválida.';end case;
 return jsonb_build_object('ok',true);
end $$;
create or replace function public.admin_experience_foto(p_token text,p_id uuid,p_lado text) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare e uuid:=interno.suite_empresa(p_token); v text;
begin
 if p_lado is null or p_lado not in ('antes','depois') then raise exception 'Foto inválida.';end if;
 select case when p_lado='antes' then d.antes else d.depois end into v from interno.exp_diario d join interno.exp_perfil p on p.conta_id=d.conta_id and p.empresa_id=d.empresa_id and p.fotos where d.agendamento_id=p_id and d.empresa_id=e;
 return jsonb_build_object('ok',v is not null,'base64',v);
end $$;
revoke all on function interno.exp_cliente(text),interno.exp_saldo(uuid,uuid),public.cliente_experience(text),public.cliente_experience_acao(text,text,jsonb),public.cliente_experience_foto(text,uuid,text),public.admin_experience(text),public.admin_experience_foto(text,uuid,text),public.admin_experience_acao(text,text,jsonb) from public,anon,authenticated,app_dono,service_role;
grant execute on function public.cliente_experience(text),public.cliente_experience_acao(text,text,jsonb),public.cliente_experience_foto(text,uuid,text),public.admin_experience(text),public.admin_experience_foto(text,uuid,text),public.admin_experience_acao(text,text,jsonb) to anon,authenticated;
notify pgrst,'reload schema';
