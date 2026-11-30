-- Aditivo e idempotente. Não altera visitas, empresas, contas ou assinatura.
-- Rodar no projeto tgqtmklnnpgvitnbkjnt após revisão e antes de ativar a coleta.
begin;
create table if not exists interno.comercial_eventos (
  dia date not null,
  visitante text not null,
  evento text not null check (evento in ('visitou','clicou_teste','cadastro_1','cadastro_2','cadastro_3','cadastro_ok')),
  origem text not null check (origem in ('instagram','facebook','whatsapp','google','tiktok','busca','direto','outros')),
  campanha text not null check (campanha ~ '^[a-z0-9_-]{1,60}$'),
  criado_em timestamptz not null default now(),
  primary key (dia,visitante,evento)
);
alter table interno.comercial_eventos enable row level security;
revoke all on interno.comercial_eventos from public, anon, authenticated;
create or replace function public.registrar_evento_comercial(p_evento text,p_origem text default 'direto',p_campanha text default 'sem-campanha') returns void
language plpgsql security definer set search_path='' as $$
declare h jsonb; ua text; ip text; sal text; dia_local date := (now() at time zone 'America/Fortaleza')::date; ident text;
begin
  if p_evento is null or p_evento not in ('visitou','clicou_teste','cadastro_1','cadastro_2','cadastro_3','cadastro_ok') then return; end if;
  if interno.empresa_atual() is not null then return; end if;
  begin h := nullif(current_setting('request.headers',true),'')::jsonb; exception when others then return; end;
  ua:=left(coalesce(h->>'user-agent',''),300);
  if ua='' or ua ~* '(bot|crawl|spider|slurp|preview|facebookexternalhit|whatsapp|telegram|headless|lighthouse|vercel|curl|wget|python|node-fetch|axios)' then return; end if;
  ip:=interno.ip_do_pedido(); if ip is null then return; end if;
  select valor into sal from interno.segredos where chave='visitas_sal'; if sal is null or sal='' then return; end if;
  ident:=interno.hash(ip||'|'||ua||'|'||dia_local::text||'|'||sal);
  insert into interno.comercial_eventos(dia,visitante,evento,origem,campanha)
  values(dia_local,ident,p_evento,case when p_origem in ('instagram','facebook','whatsapp','google','tiktok','busca','direto','outros') then p_origem else 'outros' end,
    case when p_campanha ~ '^[a-z0-9_-]{1,60}$' then p_campanha else 'sem-campanha' end)
  on conflict(dia,visitante,evento) do nothing;
end; $$;
revoke all on function public.registrar_evento_comercial(text,text,text) from public;
grant execute on function public.registrar_evento_comercial(text,text,text) to anon,authenticated;
create or replace function public.master_comercial_eventos(p_token text,p_dias integer default 30) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare inicio date := (now() at time zone 'America/Fortaleza')::date - (greatest(1,least(coalesce(p_dias,30),30))-1);
begin
  perform interno.so_master(p_token);
  return jsonb_build_object('ok',true,
    'etapas',coalesce((select jsonb_object_agg(evento,n) from (select evento,count(*) n from interno.comercial_eventos where dia>=inicio group by evento) x),'{}'::jsonb),
    'campanhas',coalesce((select jsonb_agg(jsonb_build_object('origem',origem,'campanha',campanha,'visitas',n) order by n desc) from (select origem,campanha,count(*) n from interno.comercial_eventos where dia>=inicio and evento='visitou' group by origem,campanha order by n desc limit 100) x),'[]'::jsonb));
end; $$;
revoke all on function public.master_comercial_eventos(text,integer) from public;
grant execute on function public.master_comercial_eventos(text,integer) to anon,authenticated;
commit;
