-- V5.2: opt-in TOTP for existing custom Master sessions. No external SMS/email service.
alter table public.sessoes add column if not exists mfa_verificada boolean not null default false;
create table if not exists interno.master_mfa (
 conta_id uuid primary key references public.contas(id) on delete cascade,
 segredo bytea not null, ativo boolean not null default false,
 expira timestamptz not null, ultimo_passo bigint not null default -1,
 tentativas int not null default 0, bloqueado_ate timestamptz
);
create table if not exists interno.master_mfa_desafios (
 id uuid primary key default gen_random_uuid(), conta_id uuid not null references public.contas(id) on delete cascade,
 expira timestamptz not null default now()+interval '5 minutes'
);
create table if not exists interno.master_mfa_recuperacao (
 conta_id uuid not null references public.contas(id) on delete cascade,
 codigo_hash text not null, primary key(conta_id,codigo_hash)
);
alter table interno.master_mfa enable row level security;
alter table interno.master_mfa_desafios enable row level security;
alter table interno.master_mfa_recuperacao enable row level security;
revoke all on interno.master_mfa,interno.master_mfa_desafios,interno.master_mfa_recuperacao from public,anon,authenticated,app_dono,service_role;
create or replace function interno.mfa_base32(b bytea) returns text language plpgsql immutable set search_path='' as $$
declare outp text:=''; acc integer:=0; bits integer:=0; alphabet text:='ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'; i int;
begin
 for i in 0..length(b)-1 loop
  acc:=(acc<<8)|get_byte(b,i); bits:=bits+8;
  while bits>=5 loop bits:=bits-5;outp:=outp||substr(alphabet,((acc>>bits)&31)+1,1);end loop;
  acc:=acc&((1<<bits)-1);
 end loop;
 if bits>0 then outp:=outp||substr(alphabet,((acc<<(5-bits))&31)+1,1);end if;
 return outp;
end $$;
create or replace function interno.mfa_totp(b bytea,p_passo bigint) returns text language plpgsql immutable set search_path='' as $$
declare h bytea; o integer; v bigint;
begin
 h:=extensions.hmac(decode(lpad(to_hex(p_passo),16,'0'),'hex'),b,'sha1');
 o:=get_byte(h,19)&15;
 v:=((get_byte(h,o)&127)::bigint<<24)|(get_byte(h,o+1)::bigint<<16)|(get_byte(h,o+2)::bigint<<8)|get_byte(h,o+3)::bigint;
 return lpad((v%1000000)::text,6,'0');
end $$;
create or replace function interno.mfa_ativo(p_conta uuid) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from interno.master_mfa where conta_id=p_conta and ativo);
$$;
create or replace function interno.mfa_desafio(p_conta uuid) returns jsonb language plpgsql security definer set search_path='' as $$
declare m interno.master_mfa; d uuid;
begin
 select * into m from interno.master_mfa where conta_id=p_conta and ativo for update;
 if not found or m.bloqueado_ate>now() then return jsonb_build_object('ok',false,'erro','Verificação temporariamente indisponível.');end if;
 delete from interno.master_mfa_desafios where conta_id=p_conta or expira<now();
 insert into interno.master_mfa_desafios(conta_id) values(p_conta) returning id into d;
 return jsonb_build_object('ok',true,'mfa',true,'desafio',d);
end $$;
-- Account row lock serializes attempts and prevents replay across challenges.
create or replace function interno.mfa_validar(p_conta uuid,p_codigo text,p_recuperacao boolean) returns boolean language plpgsql security definer set search_path='' as $$
declare m interno.master_mfa; passo bigint:=floor(extract(epoch from clock_timestamp())/30); i bigint; cod text:=upper(regexp_replace(coalesce(p_codigo,''),'[[:space:]-]','','g')); valido boolean:=false;
begin
 select * into m from interno.master_mfa where conta_id=p_conta for update;
 if not found or m.bloqueado_ate>now() or (not m.ativo and m.expira<now()) then return false;end if;
 if cod ~ '^[0-9]{6}$' then
  for i in passo-1..passo+1 loop
   if i>m.ultimo_passo and interno.mfa_totp(m.segredo,i)=cod then
    update interno.master_mfa set ultimo_passo=i,tentativas=0,bloqueado_ate=null where conta_id=p_conta;
    return true;
   end if;
  end loop;
 elsif p_recuperacao and m.ativo and cod ~ '^[A-F0-9]{32}$' then
  delete from interno.master_mfa_recuperacao where conta_id=p_conta and codigo_hash=interno.hash(cod);
  if found then update interno.master_mfa set tentativas=0,bloqueado_ate=null where conta_id=p_conta;return true;end if;
 end if;
 update interno.master_mfa set tentativas=case when tentativas+1>=5 then 0 else tentativas+1 end,
 bloqueado_ate=case when tentativas+1>=5 then now()+interval '15 minutes' else bloqueado_ate end where conta_id=p_conta;
 return false;
end $$;
revoke all on function interno.mfa_base32(bytea),interno.mfa_totp(bytea,bigint),interno.mfa_ativo(uuid),interno.mfa_desafio(uuid),interno.mfa_validar(uuid,text,boolean) from public,anon,authenticated,app_dono,service_role;
grant execute on function interno.mfa_ativo(uuid),interno.mfa_desafio(uuid) to app_dono;
CREATE OR REPLACE FUNCTION interno.so_master(p_token text)
 RETURNS contas
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v public.contas;
begin
  select c.* into v from public.sessoes s join public.contas c on c.id = s.conta_id
  where s.token_hash = interno.hash(coalesce(p_token, '')) and s.expira_em > now() and c.papel = 'master' and (not interno.mfa_ativo(c.id) or s.mfa_verificada);
  if not found then raise exception 'Sessão expirada. Entre novamente.'; end if;
  return v;
end;
$function$

;
CREATE OR REPLACE FUNCTION interno.conta_da_sessao(p_token text, p_papeis text[])
 RETURNS contas
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare v public.contas;
begin
  select c.* into v from public.sessoes s join public.contas c on c.id = s.conta_id
  where s.token_hash = interno.hash(coalesce(p_token, '')) and s.expira_em > now() and c.papel = any(p_papeis)
    and ((c.papel = 'master' and (not interno.mfa_ativo(c.id) or s.mfa_verificada)) or (c.papel <> 'master' and c.empresa_id is not null and c.empresa_id = interno.empresa_atual()));
  if not found then raise exception 'Sessão expirada. Entre novamente.'; end if;
  return v;
end;
$function$

;
CREATE OR REPLACE FUNCTION public.admin_entrar(p_email text, p_senha text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v public.contas; v_erro text; v_outro text;
begin
  select * into v from public.contas where papel in ('admin', 'master') and email = lower(btrim(p_email));
  if not found then
    v_outro := interno.endereco_da_conta(p_email);
    if v_outro is not null then
      return jsonb_build_object('ok', false, 'outro_endereco', v_outro, 'erro', 'Seu painel fica em ' || v_outro || '. Entre por lá.');
    end if;
    return jsonb_build_object('ok', false, 'erro', 'E-mail ou senha incorretos.');
  end if;
  if v.senha_hash is null then
    return jsonb_build_object('ok', false, 'primeiro_acesso', true, 'erro', 'Primeiro acesso: use o código que você recebeu para criar sua senha.');
  end if;
  v_erro := interno.senha_ok(v, p_senha);
  if v_erro is not null then
    if v_erro like 'Muitas%' then return jsonb_build_object('ok', false, 'erro', v_erro); end if;
    return jsonb_build_object('ok', false, 'erro', 'E-mail ou senha incorretos.');
  end if;
  if v.papel='master' and interno.mfa_ativo(v.id) then return interno.mfa_desafio(v.id); end if;
  return jsonb_build_object('ok', true, 'papel', v.papel, 'nome', v.nome, 'token', interno.nova_sessao(v.id, 30));
end;
$function$

;
CREATE OR REPLACE FUNCTION public.admin_primeiro_acesso(p_email text, p_codigo text, p_senha text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v public.contas;
begin
  select * into v from public.contas where papel in ('admin', 'master') and email = lower(btrim(p_email));
  if not found or v.codigo_acesso_hash is null or v.codigo_expira < now()
     or v.codigo_acesso_hash <> interno.hash(upper(btrim(coalesce(p_codigo, '')))) then
    return jsonb_build_object('ok', false, 'erro', 'Código inválido ou expirado.');
  end if;
  if char_length(coalesce(p_senha, '')) < 8 then
    return jsonb_build_object('ok', false, 'erro', 'A senha precisa ter pelo menos 8 caracteres.');
  end if;
  if v.papel='master' and interno.mfa_ativo(v.id) then return jsonb_build_object('ok',false,'erro','Use sua senha e o autenticador para entrar.'); end if;
  update public.contas set senha_hash = interno.senha_hash(p_senha), codigo_acesso_hash = null, codigo_expira = null,
    tentativas = 0, bloqueado_ate = null where id = v.id;
  return jsonb_build_object('ok', true, 'papel', v.papel, 'nome', v.nome, 'token', interno.nova_sessao(v.id, 30));
end;
$function$

;
CREATE OR REPLACE FUNCTION public.admin_entrar_passe(p_passe text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare x interno.passes; c public.contas;
begin
  delete from interno.passes where hash = interno.hash(coalesce(p_passe, '')) returning * into x;
  if x.hash is null or x.expira < now() or x.empresa_id is distinct from interno.empresa_atual() then
    return jsonb_build_object('ok', false, 'erro', 'Link de entrada expirado. Entre com seu e-mail e senha.');
  end if;
  select * into c from public.contas where id = x.conta_id;
  if c.papel is distinct from 'admin' or c.empresa_id is distinct from x.empresa_id then return jsonb_build_object('ok',false,'erro','Link inválido.'); end if;
  return jsonb_build_object('ok', true, 'papel', c.papel, 'nome', c.nome, 'token', interno.nova_sessao(c.id, 30));
end;
$function$
;
create or replace function public.master_mfa_status(p_token text) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare c public.contas;
begin c:=interno.so_master(p_token);
 return jsonb_build_object('ok',true,'ativo',interno.mfa_ativo(c.id),'recuperacao',(select count(*) from interno.master_mfa_recuperacao where conta_id=c.id));
end $$;
create or replace function public.master_mfa_iniciar(p_token text,p_senha text) returns jsonb language plpgsql security definer set search_path='' as $$
declare c public.contas; b bytea; err text; m interno.master_mfa;
begin c:=interno.so_master(p_token);
 perform pg_advisory_xact_lock(hashtextextended('mfa-enroll:'||c.id::text,0));
 select * into m from interno.master_mfa where conta_id=c.id for update;
 if m.ativo then return jsonb_build_object('ok',false,'erro','Autenticador já ativado.');end if;
 err:=interno.senha_ok(c,p_senha);if err is not null then return jsonb_build_object('ok',false,'erro',err);end if;
 if m.bloqueado_ate>now() then return jsonb_build_object('ok',false,'erro','Aguarde 15 minutos.');end if;
 b:=extensions.gen_random_bytes(20);
 insert into interno.master_mfa(conta_id,segredo,expira) values(c.id,b,now()+interval '10 minutes')
 on conflict(conta_id) do update set segredo=excluded.segredo,expira=excluded.expira,ultimo_passo=-1;
 return jsonb_build_object('ok',true,'chave',interno.mfa_base32(b));
end $$;
create or replace function public.master_mfa_ativar(p_token text,p_codigo text) returns jsonb language plpgsql security definer set search_path='' as $$
declare c public.contas; m interno.master_mfa; cod text; codes text[]:='{}'; i int;
begin c:=interno.so_master(p_token);
 select * into m from interno.master_mfa where conta_id=c.id for update;
 if not found or m.ativo or m.expira<now() then return jsonb_build_object('ok',false,'erro','Inicie a configuração novamente.');end if;
 if not interno.mfa_validar(c.id,p_codigo,false) then return jsonb_build_object('ok',false,'erro','Código inválido, repetido ou bloqueado temporariamente.');end if;
 update interno.master_mfa set ativo=true where conta_id=c.id;
 delete from interno.master_mfa_recuperacao where conta_id=c.id;
 for i in 1..8 loop
  cod:=upper(encode(extensions.gen_random_bytes(16),'hex'));codes:=array_append(codes,cod);
  insert into interno.master_mfa_recuperacao values(c.id,interno.hash(cod));
 end loop;
 update public.sessoes set mfa_verificada=true where conta_id=c.id and token_hash=interno.hash(p_token);
 delete from public.sessoes where conta_id=c.id and token_hash<>interno.hash(p_token);
 insert into interno.security_audit(evento,conta_id) values('mfa_ativada',c.id);
 return jsonb_build_object('ok',true,'recuperacao',to_jsonb(codes));
end $$;
create or replace function public.admin_mfa_confirmar(p_desafio uuid,p_codigo text) returns jsonb language plpgsql security definer set search_path='' as $$
declare d interno.master_mfa_desafios; c public.contas; tok text;
begin
 select * into d from interno.master_mfa_desafios where id=p_desafio and expira>now();
 if not found then return jsonb_build_object('ok',false,'erro','Verificação expirada. Entre novamente.');end if;
 -- Same lock order as challenge creation.
 perform 1 from interno.master_mfa where conta_id=d.conta_id and ativo for update;
 if not found then return jsonb_build_object('ok',false,'erro','Verificação indisponível.');end if;
 select * into d from interno.master_mfa_desafios where id=p_desafio and expira>now() for update;
 if not found then return jsonb_build_object('ok',false,'erro','Verificação expirada. Entre novamente.');end if;
 select * into c from public.contas where id=d.conta_id and papel='master';
 if not found or not interno.mfa_validar(c.id,p_codigo,true) then return jsonb_build_object('ok',false,'erro','Código inválido, repetido ou bloqueado temporariamente.');end if;
 delete from interno.master_mfa_desafios where conta_id=c.id;
 tok:=interno.nova_sessao(c.id,1);
 update public.sessoes set mfa_verificada=true where token_hash=interno.hash(tok);
 insert into interno.security_audit(evento,conta_id) values('mfa_confirmada',c.id);
 return jsonb_build_object('ok',true,'papel','master','nome',c.nome,'token',tok);
end $$;
revoke all on function public.master_mfa_status(text),public.master_mfa_iniciar(text,text),public.master_mfa_ativar(text,text),public.admin_mfa_confirmar(uuid,text) from public,anon,authenticated,app_dono,service_role;
grant execute on function public.master_mfa_status(text),public.master_mfa_iniciar(text,text),public.master_mfa_ativar(text,text),public.admin_mfa_confirmar(uuid,text) to anon,authenticated;
notify pgrst,'reload schema';
