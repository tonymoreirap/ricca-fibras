-- V9.1.1 — recuperação exclusiva para clientes com e-mail Google previamente verificado.
-- Não altera contas até confirmação válida. Não reutiliza códigos do cadastro comercial.
begin;
create table if not exists interno.cliente_recuperacao_v911(
 id uuid primary key default gen_random_uuid(),
 empresa_id uuid not null,
 conta_id uuid,
 identidade_hash text,
 destino_hash text not null,
 ip_hash text not null,
 codigo_hash text,
 criado_em timestamptz not null default now(),
 expira_em timestamptz not null default now()+interval '10 minutes',
 tentativas integer not null default 0,
 usado_em timestamptz,
 enviado boolean not null default false
);
alter table interno.cliente_recuperacao_v911 enable row level security;
revoke all on interno.cliente_recuperacao_v911 from public,anon,authenticated,app_dono,service_role;
create index if not exists cliente_rec_v911_destino on interno.cliente_recuperacao_v911(destino_hash,criado_em);
create index if not exists cliente_rec_v911_ip on interno.cliente_recuperacao_v911(ip_hash,criado_em);
create index if not exists cliente_rec_v911_tempo on interno.cliente_recuperacao_v911(criado_em);

create or replace function public.cliente_recuperar_solicitar_v911(p_celular text,p_email text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare emp uuid:=interno.empresa_atual(); cel text:=interno.celular(p_celular);
 em text:=interno.comercial_destino('email',p_email); ip text:=interno.ip_do_pedido();
 dh text; ih text; cid uuid; v public.contas; b bytea; cod text; r record;
begin
 if emp is null or cel is null or em is null or ip is null then
   return jsonb_build_object('ok',false,'erro','Confira os dados e tente novamente.');
 end if;
 if coalesce(interno.comercial_segredo('resend_chave'),'')='' or coalesce(interno.comercial_segredo('comercial_otp_sal'),'')='' then
   return jsonb_build_object('ok',false,'erro','Canal temporariamente indisponível.');
 end if;
 dh:=interno.comercial_hash('rec-v911|'||emp::text||'|'||cel);
 ih:=interno.comercial_hash('rec-v911-ip|'||ip);
 perform pg_advisory_xact_lock(hashtextextended('tons-cliente-recuperar-v911',0));
 delete from interno.cliente_recuperacao_v911 where criado_em<now()-interval '2 days';
 if exists(select 1 from interno.cliente_recuperacao_v911 x where x.destino_hash=dh and x.criado_em>now()-interval '60 seconds')
 or (select count(*) from interno.cliente_recuperacao_v911 x where x.destino_hash=dh and x.criado_em>now()-interval '1 hour')>=3
 or (select count(*) from interno.cliente_recuperacao_v911 x where x.ip_hash=ih and x.criado_em>now()-interval '1 hour')>=8
 or (select count(*) from interno.cliente_recuperacao_v911 x where x.criado_em>now()-interval '1 hour')>=30
 or (select count(*) from interno.cliente_recuperacao_v911 x where x.criado_em>now()-interval '24 hours')>=100 then
  return jsonb_build_object('ok',false,'erro','Limite temporário. Tente novamente mais tarde.');
 end if;
 -- O endereço digitado nunca cria vínculo. Só uma conta previamente associada ao Google pode receber.
 select * into v from public.contas where empresa_id=emp and papel='cliente' and celular=cel
 and not demo and google_sub is not null and lower(google_email)=em;
 insert into interno.cliente_recuperacao_v911(empresa_id,conta_id,destino_hash,ip_hash,identidade_hash)
 values(emp,v.id,dh,ih,case when v.id is not null then interno.comercial_hash('rec-v911-identidade|'||v.id::text||'|'||v.google_sub||'|'||lower(v.google_email)) end) returning id into cid;
 if v.id is not null then
   if not exists(select 1 from interno.cliente_recuperacao_v911 x where x.conta_id=v.id and x.id<>cid and x.criado_em>now()-interval '60 seconds')
    and (select count(*) from interno.cliente_recuperacao_v911 x where x.conta_id=v.id and x.criado_em>now()-interval '1 hour')<=3 then
    update interno.cliente_recuperacao_v911 set usado_em=now(),codigo_hash=null where conta_id=v.id and id<>cid and usado_em is null;
    b:=extensions.gen_random_bytes(4);
    cod:=lpad(((get_byte(b,0)::bigint*16777216+get_byte(b,1)*65536+get_byte(b,2)*256+get_byte(b,3))%1000000)::text,6,'0');
    update interno.cliente_recuperacao_v911 set codigo_hash=interno.comercial_hash('rec-v911|'||cid::text||'|'||cod) where id=cid;
    begin
     perform extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS','10000');
     select status into r from extensions.http(('POST','https://api.resend.com/emails',array[extensions.http_header('Authorization','Bearer '||interno.comercial_segredo('resend_chave'))], 'application/json',jsonb_build_object(
      'from',coalesce(interno.comercial_segredo('email_remetente'),'Tons Dellas <ola@tonsdellas.com.br>'),
      'to',jsonb_build_array(v.google_email),
      'subject','Tons Dellas | Seu código de recuperação',
      'text','Seu código de recuperação é '||cod||'. Válido por 10 minutos. Nunca compartilhe este código. Se você não solicitou, ignore.',
      'html','<div style="background:#1e1310;color:#f6e6d1;padding:32px;font-family:Arial,sans-serif;max-width:520px;margin:auto;border-radius:20px"><p style="color:#d2aa5e;letter-spacing:3px">TONS DELLAS</p><h1>Recupere seu acesso</h1><p>Use o código abaixo para redefinir sua senha.</p><div style="background:#332319;border:1px solid #b38b50;border-radius:12px;color:#f3d596;font-size:34px;letter-spacing:8px;text-align:center;padding:20px">'||cod||'</div><p>Válido por 10 minutos. Não compartilhe este código.</p><p>Se não solicitou, ignore esta mensagem.</p></div>')::text)::extensions.http_request);
     if coalesce(r.status,0) between 200 and 299 then
       update interno.cliente_recuperacao_v911 set enviado=true where id=cid;
     end if;
    exception when others then null;
    end;
   end if;
 end if;
 -- Resposta uniforme para impedir enumeração de contas pela resposta.
 return jsonb_build_object('ok',true,'id',cid,'validade',600);
end $$;

create or replace function public.cliente_recuperar_confirmar_v911(p_id uuid,p_codigo text,p_senha text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare emp uuid:=interno.empresa_atual(); x interno.cliente_recuperacao_v911; v public.contas;
begin
 if emp is null or p_id is null or coalesce(p_codigo,'') !~ '^[0-9]{6}$' or char_length(coalesce(p_senha,''))<8 or octet_length(p_senha)>72 then
 return jsonb_build_object('ok',false,'erro','Confira o código e a nova senha.'); end if;
 perform pg_advisory_xact_lock(hashtextextended('tons-cliente-recuperar-v911',0));
 select * into x from interno.cliente_recuperacao_v911 where id=p_id and empresa_id=emp for update;
 if not found or not x.enviado or x.codigo_hash is null or x.conta_id is null or x.expira_em<=now() or x.usado_em is not null or x.tentativas>=5 then
  return jsonb_build_object('ok',false,'erro','Código inválido ou expirado. Solicite outro.');
 end if;
 update interno.cliente_recuperacao_v911 set tentativas=tentativas+1 where id=x.id;
 if x.codigo_hash is distinct from interno.comercial_hash('rec-v911|'||x.id::text||'|'||p_codigo) then
  return jsonb_build_object('ok',false,'erro','Código inválido ou expirado.');
 end if;
 select * into v from public.contas where id=x.conta_id and empresa_id=emp and papel='cliente' and not demo and google_sub is not null and google_email is not null for update;
 if not found or x.destino_hash is distinct from interno.comercial_hash('rec-v911|'||emp::text||'|'||v.celular) or x.identidade_hash is distinct from interno.comercial_hash('rec-v911-identidade|'||v.id::text||'|'||v.google_sub||'|'||lower(v.google_email)) then
  return jsonb_build_object('ok',false,'erro','Código inválido ou expirado.');
 end if;
 update public.contas set senha_hash=interno.senha_hash(p_senha),tentativas=0,bloqueado_ate=null,convite_hash=null,convite_expira=null where id=v.id and empresa_id=emp and papel='cliente';
 update interno.cliente_recuperacao_v911 set usado_em=now(),codigo_hash=null where conta_id=v.id and empresa_id=emp and usado_em is null;
 delete from public.sessoes where conta_id=v.id;
 return jsonb_build_object('ok',true);
end $$;
revoke all on function public.cliente_recuperar_solicitar_v911(text,text),public.cliente_recuperar_confirmar_v911(uuid,text,text) from public,anon,authenticated,app_dono,service_role;
grant execute on function public.cliente_recuperar_solicitar_v911(text,text),public.cliente_recuperar_confirmar_v911(uuid,text,text) to anon,authenticated;
commit;
