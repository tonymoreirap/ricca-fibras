-- Tons Dellas V3: somente projeto tgqtmklnnpgvitnbkjnt. Aplicar depois da V1.
-- Gate desligado por padrao; ativar no Master apenas depois de homologar a entrega do e-mail.
begin;
create table if not exists interno.comercial_perfil (
 empresa_id uuid primary key references public.empresas(id) on delete cascade,
 dados jsonb not null, email_verificado_em timestamptz,
 termos_em timestamptz, contato_autorizado boolean not null default false, criado_em timestamptz not null default now()
);
create table if not exists interno.comercial_otp (
 id uuid primary key default extensions.gen_random_uuid(), canal text not null check(canal = 'email'),
 destino_hash text not null, ip_hash text not null, codigo_hash text,
 criado_em timestamptz not null default now(), expira_em timestamptz not null default now()+interval '5 minutes',
 tentativas int not null default 0, confirmado_em timestamptz, usado_em timestamptz, enviado boolean not null default false
);
create index if not exists comercial_otp_destino on interno.comercial_otp(destino_hash,criado_em);
create index if not exists comercial_otp_ip on interno.comercial_otp(ip_hash,criado_em);
create index if not exists comercial_otp_tempo on interno.comercial_otp(criado_em);
alter table interno.comercial_perfil enable row level security;
alter table interno.comercial_otp enable row level security;
revoke all on interno.comercial_perfil, interno.comercial_otp from public, anon, authenticated, app_dono, service_role;
insert into interno.segredos(chave,valor) values ('comercial_otp_ativo','false') on conflict(chave) do nothing;
insert into interno.segredos(chave,valor) values ('comercial_otp_sal',encode(extensions.gen_random_bytes(32),'hex')) on conflict(chave) do nothing;
create or replace function interno.comercial_segredo(k text) returns text language sql stable set search_path='' as $$ select valor from interno.segredos where chave=k $$;
create or replace function interno.comercial_destino(c text,d text) returns text language plpgsql immutable set search_path='' as $$
begin
 if c='email' then d:=lower(btrim(coalesce(d,''))); if length(d)>254 or d !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then return null; end if; return d; end if;
 if c='whatsapp' then d:=regexp_replace(coalesce(d,''),'\D','','g'); if length(d) in (10,11) then d:='55'||d; end if; if d !~ '^55[1-9][0-9]([2-5][0-9]{7}|9[0-9]{8})$' then return null; end if; return d; end if;
 return null;
end $$;
create or replace function interno.comercial_hash(v text) returns text language sql stable set search_path='' as $$ select interno.hash(interno.comercial_segredo('comercial_otp_sal')||'|'||v) $$;
create or replace function public.comercial_verificacao_status() returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('ok',true,'obrigatorio',coalesce(interno.comercial_segredo('comercial_otp_ativo'),'false')='true',
 'email',coalesce(interno.comercial_segredo('resend_chave'),'')<>'')
$$;
-- HTTP somente para URL fixa do serviço de e-mail.
create or replace function public.comercial_enviar_codigo(p_canal text,p_destino text) returns jsonb language plpgsql security definer set search_path='' as $$
declare d text:=interno.comercial_destino(p_canal,p_destino); ip text:=interno.ip_do_pedido(); dh text; ih text; idv uuid; b bytea; cod text; r record; st jsonb:=public.comercial_verificacao_status();
begin
 if p_canal is distinct from 'email' or d is null or ip is null or interno.empresa_atual() is not null then return jsonb_build_object('ok',false,'erro','Confira o contato e tente novamente.'); end if;
 if not coalesce((st->>p_canal)::boolean,false) then return jsonb_build_object('ok',false,'erro','Canal indisponível. Tente novamente mais tarde.'); end if;
 dh:=interno.comercial_hash(p_canal||'|'||d); ih:=interno.comercial_hash('ip|'||ip);
 -- Serializa apenas envio, para que limites não sejam ultrapassados por concorrência.
 perform pg_advisory_xact_lock(hashtextextended('tons-comercial-otp-envio',0));
 delete from interno.comercial_otp where criado_em < now()-interval '2 days';
 if exists(select 1 from interno.comercial_otp x where x.destino_hash=dh and x.criado_em>now()-interval '60 seconds')
 or (select count(*) from interno.comercial_otp x where x.destino_hash=dh and x.criado_em>now()-interval '1 hour')>=3
 or (select count(*) from interno.comercial_otp x where x.ip_hash=ih and x.criado_em>now()-interval '1 hour')>=8
 or (select count(*) from interno.comercial_otp x where x.criado_em>now()-interval '1 hour')>=20
 or (select count(*) from interno.comercial_otp x where x.criado_em>now()-interval '24 hours')>=60 then
 return jsonb_build_object('ok',false,'erro','Limite temporário de envio. Aguarde antes de tentar novamente.'); end if;
 insert into interno.comercial_otp(canal,destino_hash,ip_hash) values(p_canal,dh,ih) returning id into idv;
  b:=extensions.gen_random_bytes(4); cod:=lpad(((get_byte(b,0)::bigint*16777216+get_byte(b,1)*65536+get_byte(b,2)*256+get_byte(b,3))%1000000)::text,6,'0');
  update interno.comercial_otp set codigo_hash=interno.comercial_hash(idv::text||'|'||cod) where id=idv;
  begin
   perform extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS','10000');
   select status into r from extensions.http(('POST','https://api.resend.com/emails',array[extensions.http_header('Authorization','Bearer '||interno.comercial_segredo('resend_chave'))], 'application/json',jsonb_build_object('from',coalesce(interno.comercial_segredo('email_remetente'),'Tons Dellas <ola@tonsdellas.com.br>'),'to',jsonb_build_array(d),'subject','Tons Dellas: confirme seu e-mail','text','Seu código é '||cod||'. Válido por 5 minutos. Se não pediu, ignore.')::text)::extensions.http_request);
   if coalesce(r.status,0) not between 200 and 299 then return jsonb_build_object('ok',false,'erro','Não foi possível enviar o e-mail.'); end if;
  exception when others then return jsonb_build_object('ok',false,'erro','Não foi possível enviar o e-mail.'); end;
 update interno.comercial_otp set enviado=true where id=idv;
 return jsonb_build_object('ok',true,'id',idv,'validade',300);
end $$;
create or replace function public.comercial_confirmar_codigo(p_id uuid,p_canal text,p_destino text,p_codigo text) returns jsonb language plpgsql security definer set search_path='' as $$
declare d text:=interno.comercial_destino(p_canal,p_destino); x interno.comercial_otp; ok boolean:=false;
begin
 if p_canal is distinct from 'email' or d is null or coalesce(p_codigo,'') !~ '^[0-9]{6}$' or interno.empresa_atual() is not null then return jsonb_build_object('ok',false,'erro','Código inválido.'); end if;
 select * into x from interno.comercial_otp where id=p_id and canal=p_canal and destino_hash=interno.comercial_hash(p_canal||'|'||d) for update;
 if not found or not x.enviado or x.expira_em<=now() or x.usado_em is not null or x.tentativas>=5 then return jsonb_build_object('ok',false,'erro','Código expirado ou inválido. Solicite outro.'); end if;
 if x.confirmado_em is not null then return jsonb_build_object('ok',false,'erro','Este código já foi confirmado. Se necessário, solicite outro.'); end if;
 update interno.comercial_otp set tentativas=tentativas+1 where id=x.id;
 ok:=x.codigo_hash=interno.comercial_hash(x.id::text||'|'||p_codigo);
 if ok is distinct from true then return jsonb_build_object('ok',false,'erro','Código incorreto ou expirado.'); end if;
 update interno.comercial_otp set confirmado_em=now(),expira_em=now()+interval '15 minutes',codigo_hash=null where id=x.id;
 return jsonb_build_object('ok',true,'id',x.id);
end $$;
-- O RPC legado conserva sua lógica real de teste, cobrança, criação de conta e passe.
-- Mover, não copiar uma versão antiga do GitHub; assim preserva a função efetivamente instalada.
do $$ begin
 if to_regprocedure('interno.criar_salao_comercial_legado(jsonb)') is null then
  alter function public.criar_salao(jsonb) set schema interno;
  alter function interno.criar_salao(jsonb) rename to criar_salao_comercial_legado;
 end if;
end $$;
revoke all on function interno.criar_salao_comercial_legado(jsonb) from public,anon,authenticated,app_dono,service_role;
create or replace function public.criar_salao(p jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare st jsonb:=public.comercial_verificacao_status(); perfil jsonb:=p->'perfil_comercial'; email text:=interno.comercial_destino('email',p->>'email'); whats text:=interno.comercial_destino('whatsapp',p->>'whatsapp'); ev interno.comercial_otp; r jsonb; eid uuid; obrig boolean:=coalesce((st->>'obrigatorio')::boolean,false);
begin
 if (perfil is not null or obrig) and interno.empresa_atual() is not null then return jsonb_build_object('ok',false,'erro','Use o site oficial para criar seu salão.'); end if;
 if whats is not null then perform pg_advisory_xact_lock(hashtextextended('tons-comercial-teste:'||whats,0)); end if;
 if perfil is not null or obrig then
  if jsonb_typeof(perfil) is distinct from 'object' or coalesce(perfil->>'segmento','') not in ('nail','salao','lash','estetica','outros') or coalesce(perfil->>'uf','') !~ '^(AC|AL|AP|AM|BA|CE|DF|ES|GO|MA|MT|MS|MG|PA|PB|PR|PE|PI|RJ|RN|RS|RO|RR|SC|SP|SE|TO)$' or length(btrim(coalesce(perfil->>'cidade',''))) not between 2 and 80 or coalesce(perfil->>'porte','') not in ('1','2-3','4-5','6-10','11+') or coalesce(p->>'aceite_termos','false')<>'true' then return jsonb_build_object('ok',false,'campo','nome','erro','Preencha os dados do negócio e aceite os termos.'); end if;
 end if;
 if (perfil is not null or obrig) and length(btrim(coalesce(p->>'dona_nome','')))<3 then return jsonb_build_object('ok',false,'campo','dona_nome','erro','Informe o nome da responsável.'); end if;
 if email is not null and coalesce(p->>'prova_email','') ~ '^[0-9a-fA-F-]{36}$' then
  begin select * into ev from interno.comercial_otp where id=(p->>'prova_email')::uuid and canal='email' and destino_hash=interno.comercial_hash('email|'||email) and confirmado_em is not null and expira_em>now() and usado_em is null for update; exception when invalid_text_representation then null; end;
 end if;
 if (perfil is not null or obrig) and whats is null then return jsonb_build_object('ok',false,'campo','whatsapp','erro','Informe um WhatsApp com DDD válido.'); end if;
 if obrig and ev.id is null then return jsonb_build_object('ok',false,'campo','email','erro','Confirme o e-mail antes de criar o salão.'); end if;
 r:=interno.criar_salao_comercial_legado(p);
 if coalesce((r->>'ok')::boolean,false) then
  select id into eid from public.empresas where slug=r->>'slug';
  if eid is null then raise exception 'Cadastro sem empresa'; end if;
  if perfil is not null or ev.id is not null then
   insert into interno.comercial_perfil(empresa_id,dados,email_verificado_em,termos_em,contato_autorizado)
   values(eid,jsonb_build_object('segmento',perfil->>'segmento','uf',perfil->>'uf','cidade',left(btrim(perfil->>'cidade'),80),'porte',perfil->>'porte','instagram',left(coalesce(perfil->>'instagram',''),60),'origem',left(coalesce(perfil->>'origem',''),30),'sistema',left(coalesce(perfil->>'sistema',''),80),'dificuldade',left(coalesce(perfil->>'dificuldade',''),160)),ev.confirmado_em,case when p->>'aceite_termos'='true' then now() end,coalesce(p->>'contato_autorizado','false')='true');
  end if;
  update interno.comercial_otp set usado_em=now() where id=ev.id;
 end if;
 return r;
end $$;
create or replace function public.master_comercial_perfis(p_token text) returns jsonb language plpgsql stable security definer set search_path='' as $$ begin
 perform interno.so_master(p_token);
 return jsonb_build_object('ok',true,'perfis',coalesce((select jsonb_agg(jsonb_build_object('empresa_id',empresa_id,'dados',dados,'email_verificado_em',email_verificado_em,'contato_autorizado',contato_autorizado,'termos_em',termos_em)) from interno.comercial_perfil),'[]'::jsonb),
 'alertas',jsonb_build_object('novos_hoje',(select count(*) from interno.comercial_perfil where criado_em >= date_trunc('day',now() at time zone 'America/Fortaleza') at time zone 'America/Fortaleza'),'destinos_limite',(select count(*) from (select destino_hash from interno.comercial_otp where criado_em>now()-interval '1 hour' group by destino_hash having count(*)>=3) z),'codigos_esgotados',(select count(*) from interno.comercial_otp where criado_em>now()-interval '24 hours' and tentativas>=5 and confirmado_em is null)));
end $$;
create or replace function public.master_comercial_verificacao(p_token text,p jsonb default '{}'::jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare st jsonb;
begin
 perform interno.so_master(p_token);
 st:=public.comercial_verificacao_status();
 if p ? 'obrigatorio' then
  if p->>'obrigatorio'='true' and (not (st->>'email')::boolean or not exists(select 1 from interno.comercial_otp where canal='email' and enviado and confirmado_em>now()-interval '1 day')) then return jsonb_build_object('ok',false,'erro','Confirme um código real por e-mail antes de ativar.'); end if;
  update interno.segredos set valor=case when p->>'obrigatorio'='true' then 'true' else 'false' end where chave='comercial_otp_ativo';
 end if;
 return public.comercial_verificacao_status();
end $$;
revoke all on function interno.comercial_segredo(text),interno.comercial_destino(text,text),interno.comercial_hash(text) from public,anon,authenticated,app_dono,service_role;
revoke all on function public.comercial_verificacao_status(),public.comercial_enviar_codigo(text,text),public.comercial_confirmar_codigo(uuid,text,text,text),public.criar_salao(jsonb),public.master_comercial_perfis(text),public.master_comercial_verificacao(text,jsonb) from public,anon,authenticated,app_dono,service_role;
grant execute on function public.comercial_verificacao_status(),public.comercial_enviar_codigo(text,text),public.comercial_confirmar_codigo(uuid,text,text,text),public.criar_salao(jsonb),public.master_comercial_perfis(text),public.master_comercial_verificacao(text,jsonb) to anon,authenticated;
grant execute on function public.criar_salao(jsonb) to service_role;
notify pgrst,'reload schema';
commit;
