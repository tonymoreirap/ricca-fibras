-- Growth V4: additive, no changes to subscriptions, signup or legacy counters.
create table if not exists interno.growth_eventos (
 dia date not null, sessao text not null, origem_rede text not null, evento text not null,
 pagina text not null, origem text not null, campanha text not null, conteudo text not null,
 primeiro timestamptz not null default now(), ultimo timestamptz not null default now(),
 primary key(dia,sessao,evento,pagina)
);
create table if not exists interno.growth_crm (
 lead text primary key, etapa text not null check(etapa in ('novo','contato','negociacao','teste','convertido','perdido')),
 nota text not null default '', retorno date, atualizado timestamptz not null default now()
);
create table if not exists interno.growth_historico (
 id bigint generated always as identity primary key, lead text not null, etapa text not null, nota text not null, retorno date, criado timestamptz not null default now()
);
alter table interno.growth_eventos enable row level security;
alter table interno.growth_crm enable row level security;
alter table interno.growth_historico enable row level security;
revoke all on interno.growth_eventos,interno.growth_crm,interno.growth_historico from public,anon,authenticated,app_dono,service_role;
create index if not exists growth_eventos_rede on interno.growth_eventos(dia,origem_rede,sessao);
create index if not exists growth_eventos_ultimo on interno.growth_eventos(ultimo);
create index if not exists growth_historico_lead on interno.growth_historico(lead,criado desc);
create or replace function public.registrar_growth(p_sessao uuid,p_evento text,p_pagina text,p_origem text,p_campanha text,p_conteudo text) returns void
language plpgsql security definer set search_path='' as $$
declare h jsonb; ua text; ip text; sal text; d date:=(now() at time zone 'America/Fortaleza')::date; k text; rede text;
begin
 if p_sessao is null or p_evento is null or p_evento not in ('pagina','ativo','clicou_teste','clicou_planos','clicou_whatsapp','clicou_demo','cadastro_1','cadastro_2','cadastro_3','email_confirmado','cadastro_ok') or p_pagina is null or p_pagina not in ('/','/planos','/criar','/contato','/privacidade','/termos') then return; end if;
 if interno.empresa_atual() is not null then return; end if;
 begin h:=nullif(current_setting('request.headers',true),'')::jsonb; exception when others then return; end;
 ua:=left(coalesce(h->>'user-agent',''),300); ip:=interno.ip_do_pedido();
 if ip is null or ua='' or ua ~* '(bot|crawl|spider|slurp|preview|facebookexternalhit|headless|lighthouse|vercel|curl|wget|python|node-fetch|axios)' then return; end if;
 select valor into sal from interno.segredos where chave='visitas_sal';
 if coalesce(sal,'')='' then return; end if;
 k:=interno.hash(p_sessao::text||'|'||d::text||'|'||sal);
 rede:=interno.hash(ip||'|'||ua||'|'||d::text||'|'||sal);
 if not exists(select 1 from interno.growth_eventos where dia=d and origem_rede=rede and sessao=k) then
  perform pg_advisory_xact_lock(hashtextextended('growth:'||rede,0));
  if (select count(distinct sessao) from interno.growth_eventos where dia=d and origem_rede=rede)>=40 then return; end if;
 end if;
 -- Per-session events are deduplicated; no raw identifiers are returned.
 insert into interno.growth_eventos(dia,sessao,origem_rede,evento,pagina,origem,campanha,conteudo)
 values(d,k,rede,p_evento,p_pagina,case when p_origem in ('instagram','facebook','whatsapp','google','tiktok','busca','direto','outros') then p_origem else 'outros' end,
 case when p_campanha ~ '^[a-z0-9_-]{1,60}$' then p_campanha else 'sem-campanha' end,
 case when p_conteudo ~ '^[a-z0-9_-]{1,60}$' then p_conteudo else 'sem-conteudo' end)
 on conflict(dia,sessao,evento,pagina) do update set ultimo=now() where growth_eventos.ultimo < now()-interval '15 seconds';
end $$;
create or replace function public.master_growth(p_token text,p_dias int default 30) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare d date:=(now() at time zone 'America/Fortaleza')::date; v_dias int:=greatest(1,least(coalesce(p_dias,30),30)); ini date;
begin
 perform interno.so_master(p_token); ini:=d-v_dias+1;
 return (with ev as (select * from interno.growth_eventos where dia between ini and d),
 ses as (select dia,sessao,min(primeiro) inicio,max(ultimo) fim,count(*) filter(where evento='pagina') paginas from ev group by dia,sessao),
 campanhas as (select distinct on(dia,sessao) dia,sessao,origem,campanha,conteudo from ev order by dia,sessao,primeiro),
 est as (select dia,sessao,min(primeiro) filter(where evento='pagina') v,min(primeiro) filter(where evento='clicou_teste') c,min(primeiro) filter(where evento='cadastro_1') a,min(primeiro) filter(where evento='cadastro_2') b,min(primeiro) filter(where evento='cadastro_3') f,min(primeiro) filter(where evento='email_confirmado') e,min(primeiro) filter(where evento='cadastro_ok') z from ev group by dia,sessao)
 select jsonb_build_object('ok',true,
 'online',(select count(distinct sessao) from interno.growth_eventos where ultimo>=now()-interval '5 minutes'),
 'sessoes',(select count(*) from ses),'paginas',(select coalesce(sum(paginas),0) from ses),
 'duracao',(select round(avg(least(extract(epoch from fim-inicio),1800))) from ses where fim>inicio),
 'origens',coalesce((select jsonb_agg(jsonb_build_object('origem',origem,'visitas',n) order by n desc) from (select coalesce(origem,'direto') origem,count(*) n from public.visitas where empresa_id is null and dia between ini and d group by 1) x),'[]'::jsonb),
 'serie',coalesce((select jsonb_agg(jsonb_build_object('dia',g::date,'visitas',(select count(*) from public.visitas where empresa_id is null and dia=g::date)) order by g) from generate_series(ini::timestamp,d::timestamp,interval '1 day') g),'[]'::jsonb),
 'horas',coalesce((select jsonb_agg(jsonb_build_object('hora',g,'visitas',(select count(*) from public.visitas where empresa_id is null and dia between ini and d and extract(hour from primeiro_em at time zone 'America/Fortaleza')=g)) order by g) from generate_series(0,23) g),'[]'::jsonb),
 'rotas',coalesce((select jsonb_agg(jsonb_build_object('label',pagina,'n',n) order by n desc) from (select pagina,count(*) n from ev where evento='pagina' group by pagina) x),'[]'::jsonb),
 'cliques',coalesce((select jsonb_agg(jsonb_build_object('label',evento,'n',n) order by n desc) from (select evento,count(distinct (dia,sessao)) n from ev where evento like 'clicou_%' group by evento) x),'[]'::jsonb),
 'funil',(select jsonb_build_object('visitou',count(*) filter(where v is not null),'clicou',count(*) filter(where c>=v),'iniciou',count(*) filter(where a is not null and v is not null),'etapa2',count(*) filter(where b>=a and a is not null and v is not null),'etapa3',count(*) filter(where f>=b and b>=a and a is not null and v is not null),'email',count(*) filter(where e>=f and f>=b and b>=a and a is not null and v is not null),'concluiu',count(*) filter(where z>=f and f>=b and b>=a and a is not null and v is not null)) from est),
 'campanhas',coalesce((select jsonb_agg(to_jsonb(x) order by sessoes desc) from (select c.origem,c.campanha,c.conteudo,count(*) sessoes,count(*) filter(where e.z is not null) cadastros from campanhas c join est e using(dia,sessao) group by 1,2,3 order by 4 desc limit 100) x),'[]'::jsonb),
 'regioes',coalesce((select jsonb_agg(to_jsonb(x) order by saloes desc) from (select dados->>'uf' uf,dados->>'cidade' cidade,count(*) saloes from interno.comercial_perfil where criado_em >= (ini::timestamp at time zone 'America/Fortaleza') group by 1,2 order by 3 desc limit 50) x),'[]'::jsonb),
 'crm',coalesce((select jsonb_object_agg(lead,jsonb_build_object('etapa',etapa,'nota',nota,'retorno',retorno,'atualizado',atualizado)) from interno.growth_crm),'{}'::jsonb)
 ));
end $$;
create or replace function public.master_growth_crm(p_token text,p_lead text,p_etapa text,p_nota text,p_retorno date default null) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
 perform interno.so_master(p_token);
 if p_etapa is null or p_etapa not in ('novo','contato','negociacao','teste','convertido','perdido') or p_lead is null then raise exception 'Dados inválidos'; end if;
 if not (case when p_lead ~ '^c:[0-9]{1,18}$' then exists(select 1 from public.contatos where id=substring(p_lead from 3)::bigint) when p_lead ~ '^e:[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then exists(select 1 from public.empresas where id=substring(p_lead from 3)::uuid) else false end) then raise exception 'Oportunidade não encontrada'; end if;
 insert into interno.growth_crm(lead,etapa,nota,retorno) values(p_lead,p_etapa,left(coalesce(p_nota,''),1000),p_retorno)
 on conflict(lead) do update set etapa=excluded.etapa,nota=excluded.nota,retorno=excluded.retorno,atualizado=now();
 insert into interno.growth_historico(lead,etapa,nota,retorno) values(p_lead,p_etapa,left(coalesce(p_nota,''),1000),p_retorno);
 return jsonb_build_object('ok',true);
end $$;
create or replace function public.master_growth_historico(p_token text,p_lead text) returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 perform interno.so_master(p_token);
 return coalesce((select jsonb_agg(to_jsonb(x) order by criado desc) from (select etapa,nota,retorno,criado from interno.growth_historico where lead=p_lead order by criado desc limit 30) x),'[]'::jsonb);
end $$;
revoke all on function public.registrar_growth(uuid,text,text,text,text,text),public.master_growth(text,int),public.master_growth_crm(text,text,text,text,date),public.master_growth_historico(text,text) from public,anon,authenticated,app_dono,service_role;
grant execute on function public.registrar_growth(uuid,text,text,text,text,text),public.master_growth(text,int),public.master_growth_crm(text,text,text,text,date),public.master_growth_historico(text,text) to anon,authenticated;
notify pgrst,'reload schema';
