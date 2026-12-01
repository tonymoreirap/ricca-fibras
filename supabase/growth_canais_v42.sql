-- V4.2: anonymous categories; no raw user-agent stored, no historical inference.
alter table interno.growth_eventos add column if not exists navegador text, add column if not exists dispositivo text, add column if not exists evidencia text;
create or replace function public.registrar_growth(p_sessao uuid,p_evento text,p_pagina text,p_origem text,p_campanha text,p_conteudo text,p_geo jsonb default '{}'::jsonb) returns void
language plpgsql security definer set search_path='' as $$
declare h jsonb; ua text; ip text; sal text; d date:=(now() at time zone 'America/Fortaleza')::date; k text; rede text; browser text; via text; canal text; dispositivo text;
begin
 if p_sessao is null or p_evento is null or p_evento not in ('pagina','ativo','novo','retorno','clicou_teste','clicou_planos','clicou_whatsapp','clicou_demo','cadastro_1','cadastro_2','cadastro_3','email_confirmado','cadastro_ok') or p_pagina is null or p_pagina not in ('/','/planos','/criar','/contato','/privacidade','/termos') then return; end if;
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
 -- Store only coarse categories derived from the actual request user-agent.
 browser:=case when ua ~* 'Instagram' then 'Instagram (interno)' when ua ~* 'FBAN|FBAV|FB_IAB|FB4A|FBIOS' then 'Facebook (interno)' when ua ~* 'WhatsApp' then 'WhatsApp (interno)' when ua ~* 'TikTok|BytedanceWebview' then 'TikTok (interno)' when ua ~* 'Edg(e|A|iOS)?/' then 'Edge' when ua ~* 'OPR/|Opera' then 'Opera' when ua ~* 'SamsungBrowser/' then 'Samsung Internet' when ua ~* 'Firefox/|FxiOS/' then 'Firefox' when ua ~* '; wv[)]|; wv;|Version/4[.]0.*Chrome' then 'Android WebView' when ua ~* 'Chrome/|CriOS/' then 'Chrome' when ua ~* 'Safari/' then 'Safari' else 'Outro / não identificado' end;
 dispositivo:=case when ua ~* 'iPad|Tablet' or (ua ~* 'Android' and ua !~* 'Mobile') then 'Tablet' when ua ~* 'Mobile|iPhone|Android' then 'Celular' when ua ~* 'Windows NT|Macintosh|X11|Linux' then 'Computador' else 'Não identificado' end;
 via:=case when p_geo->>'via' in ('utm','referencia','sem_referencia','historico') then p_geo->>'via' else 'historico' end;
 canal:=case when p_origem in ('instagram','facebook','whatsapp','google','tiktok','busca','direto','outros') then p_origem else 'outros' end;
 if canal='direto' and via in ('sem_referencia','historico') and browser in ('Instagram (interno)','Facebook (interno)','WhatsApp (interno)','TikTok (interno)') then
   canal:=case browser when 'Instagram (interno)' then 'instagram' when 'Facebook (interno)' then 'facebook' when 'WhatsApp (interno)' then 'whatsapp' else 'tiktok' end;
   via:='app_detectado';
 end if;
 -- Per-session events are deduplicated; no raw identifiers are returned.
 insert into interno.growth_eventos(dia,sessao,origem_rede,evento,pagina,origem,campanha,conteudo,pais,uf,cidade,navegador,dispositivo,evidencia)
 values(d,k,rede,p_evento,p_pagina,canal,
 case when p_campanha ~ '^[a-z0-9_-]{1,60}$' then p_campanha else 'sem-campanha' end,
 case when p_conteudo ~ '^[a-z0-9_-]{1,60}$' then p_conteudo else 'sem-conteudo' end,
 case when p_evento='pagina' and p_geo->>'pais' ~ '^[A-Z]{2}$' then p_geo->>'pais' end,
 case when p_evento='pagina' and p_geo->>'uf' ~ '^[A-Z0-9]{1,3}$' then p_geo->>'uf' end,
 case when p_evento='pagina' and p_geo->>'cidade' ~ '^[[:alpha:][:space:].''-]{1,80}$' then p_geo->>'cidade' end,browser,dispositivo,via)
 on conflict(dia,sessao,evento,pagina) do update set ultimo=now(),navegador=coalesce(growth_eventos.navegador,excluded.navegador),dispositivo=coalesce(growth_eventos.dispositivo,excluded.dispositivo),evidencia=coalesce(growth_eventos.evidencia,excluded.evidencia),pais=coalesce(excluded.pais,growth_eventos.pais),uf=coalesce(excluded.uf,growth_eventos.uf),cidade=coalesce(excluded.cidade,growth_eventos.cidade) where growth_eventos.ultimo < now()-interval '15 seconds' or (growth_eventos.pais is null and excluded.pais is not null);
end $$;

create or replace function public.master_growth_canais(p_token text,p_dias int default 30) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare hoje date:=(now() at time zone 'America/Fortaleza')::date; inicio date:=hoje-greatest(1,least(coalesce(p_dias,30),30))+1;
begin
 perform interno.so_master(p_token);
 return (with s as (
 select distinct on(dia,sessao) dia,sessao,origem,campanha,coalesce(navegador,'Histórico não coletado') navegador,coalesce(dispositivo,'Histórico não coletado') dispositivo,coalesce(evidencia,'historico') evidencia
 from interno.growth_eventos where dia between inicio and hoje order by dia,sessao,(evento='pagina') desc,primeiro
 ), real as (select * from s where campanha not in ('homologacao_v4','validacao_v41','validacao_v42'))
 select jsonb_build_object('ok',true,'total',(select count(*) from real),'testes',(select count(*) from s where campanha in ('homologacao_v4','validacao_v41','validacao_v42')),
 'canais',coalesce((select jsonb_agg(to_jsonb(x) order by n desc) from (select origem label,count(*) n from real group by origem) x),'[]'::jsonb),
 'navegadores',coalesce((select jsonb_agg(to_jsonb(x) order by n desc) from (select navegador label,count(*) n from real group by navegador) x),'[]'::jsonb),
 'dispositivos',coalesce((select jsonb_agg(to_jsonb(x) order by n desc) from (select dispositivo label,count(*) n from real group by dispositivo) x),'[]'::jsonb),
 'evidencias',coalesce((select jsonb_agg(to_jsonb(x) order by n desc) from (select evidencia label,count(*) n from real group by evidencia) x),'[]'::jsonb)
 ));
end $$;
revoke all on function public.master_growth_canais(text,int) from public,anon,authenticated,app_dono,service_role;
grant execute on function public.master_growth_canais(text,int) to anon,authenticated;
notify pgrst,'reload schema';
