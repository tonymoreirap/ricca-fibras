-- V5.1: preserve existing sessions and public API signatures; security and payments.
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
    and (c.papel = 'master' or (c.empresa_id is not null and c.empresa_id = interno.empresa_atual()));
  if not found then raise exception 'Sessão expirada. Entre novamente.'; end if;
  return v;
end;
$function$
;
CREATE OR REPLACE FUNCTION interno.nova_sessao(p_conta uuid, p_dias integer)
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_token text := encode(extensions.gen_random_bytes(32), 'hex');
begin
  delete from public.sessoes where expira_em < now();
  if exists(select 1 from public.contas where id=p_conta and papel='master') then p_dias:=least(p_dias,1);
  elsif exists(select 1 from public.contas where id=p_conta and papel in ('admin','profissional')) then p_dias:=least(p_dias,7); end if;
  insert into public.sessoes (token_hash, conta_id, expira_em)
  values (interno.hash(v_token), p_conta, now() + make_interval(days => p_dias));
  return v_token;
end;
$function$
;
create unique index if not exists cobrancas_mp_pagamento_unico_v51 on public.cobrancas(mp_pagamento) where mp_pagamento is not null;
CREATE OR REPLACE FUNCTION interno.cobranca_paga(p_id uuid, p_pagamento text, p_forma text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  c public.cobrancas; e public.empresas; v_hoje date := interno.hoje();
  v_base date; v_credito integer := 0; v_ate date; v_antigo numeric; v_novo numeric;
begin
  if p_pagamento is null and p_forma is distinct from 'manual' then return false; end if;
  if p_pagamento is not null and p_pagamento !~ '^[0-9]+$' then return false; end if;
  if p_pagamento is not null then perform pg_advisory_xact_lock(hashtextextended('mp-payment:'||p_pagamento,0)); end if;
  select * into c from public.cobrancas where id=p_id;
  if not found then return false; end if;
  select * into e from public.empresas where id=c.empresa_id for update;
  select * into c from public.cobrancas where id=p_id and estornada_em is null and status in ('pendente','cancelada') for update;
  if not found then return false; end if;
  if p_pagamento is not null and exists(select 1 from public.cobrancas where mp_pagamento=p_pagamento and id<>p_id) then return false; end if;

  if e.situacao = 'ativa' and e.vence_em is not null and e.vence_em > v_hoje and e.plano is distinct from c.plano then
    v_antigo := coalesce(interno.valor_mensal(e.id, e.plano), 0);
    v_novo := coalesce(interno.valor_mensal(e.id, c.plano), 0);
    if v_novo > 0 then v_credito := floor((e.vence_em - v_hoje) * v_antigo / v_novo); end if;
    v_base := v_hoje;
  elsif e.situacao = 'teste' then
    v_base := greatest(v_hoje, coalesce(e.teste_ate, v_hoje));
  elsif e.situacao in ('ativa', 'atrasada') and e.vence_em is not null and e.vence_em >= v_hoje - 7 then
    v_base := e.vence_em;
  else
    v_base := v_hoje;
  end if;
  v_ate := (v_base + make_interval(months => coalesce(c.meses, 1)))::date + v_credito;

  update public.cobrancas set status = 'paga', mp_pagamento = p_pagamento, forma = p_forma, pago_em = now(), valido_ate = v_ate
  where id = p_id;
  update public.empresas set plano = c.plano, situacao = 'ativa', ativa = true, vence_em = v_ate, atualizado_em = now(),
    ciclo = case when coalesce(c.meses, 1) = 12 then 'anual' else 'mensal' end,
    anual_promo_usado = anual_promo_usado or coalesce(c.meses, 1) = 12
  where id = c.empresa_id;
  update public.cobrancas set status = 'cancelada' where empresa_id = c.empresa_id and status = 'pendente' and id <> p_id;
  return true;
end;
$function$
;
CREATE OR REPLACE FUNCTION interno.mp_conferir(p_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare c public.cobrancas; j jsonb; x jsonb;
begin
  select * into c from public.cobrancas where id = p_id;
  if not found then return false; end if;
  if c.status = 'paga' then return true; end if;
  if c.estornada_em is not null then return false; end if;
  j := interno.mp('GET', '/v1/payments/search?sort=date_created&criteria=desc&external_reference=' || c.id::text);
  for x in select * from jsonb_array_elements(coalesce(j->'results', '[]'::jsonb)) loop
    if x->>'status' = 'approved'
       and x->>'currency_id' = 'BRL' and x->>'id' ~ '^[0-9]+$'
       and x->>'external_reference' = c.id::text
       and (x->>'transaction_amount')::numeric = c.valor and coalesce((x->>'transaction_amount_refunded')::numeric,0) = 0 then
      return interno.cobranca_paga(c.id, x->>'id', x->>'payment_type_id');
    end if;
  end loop;
  return false;
end;
$function$
;
CREATE OR REPLACE FUNCTION interno.mp_revisar_pagas()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare c record; j jsonb; n integer := 0; v_hoje date := interno.hoje(); e public.empresas;
begin
  if not exists (select 1 from interno.segredos where chave = 'mp_token' and valor <> '') then return 0; end if;
  for c in select * from public.cobrancas
           where status = 'paga' and mp_pagamento is not null and mp_pagamento ~ '^[0-9]+$' and pago_em > now() - interval '400 days'
           order by pago_em desc limit 300 loop
    begin
      e := null;
      j := interno.mp('GET', '/v1/payments/' || c.mp_pagamento);
      if j->>'status' in ('refunded', 'charged_back', 'cancelled')
         or (j->>'transaction_amount')::numeric - coalesce((j->>'transaction_amount_refunded')::numeric, 0) < c.valor - 0.01 then
        if j->>'external_reference' is distinct from c.id::text then continue; end if;
        perform 1 from public.empresas where id=c.empresa_id for update;
        update public.cobrancas set status = 'cancelada', estornada_em = now() where id = c.id and status='paga' and estornada_em is null;
        if not found then continue; end if;
        update public.empresas set vence_em = (vence_em - make_interval(months => c.meses))::date, atualizado_em = now()
        where id = c.empresa_id and vence_em is not null
        returning * into e;
        if e.id is not null then
          update public.empresas set situacao = case when e.vence_em < v_hoje - 7 then 'suspensa'
                                                     when e.vence_em < v_hoje then 'atrasada' else situacao end
          where id = e.id;
        end if;
        n := n + 1;
      end if;
    exception when others then null;
    end;
  end loop;
  return n;
end;
$function$
;
CREATE OR REPLACE FUNCTION public.admin_mensalidade_ciclo(p_token text, p_plano text, p_ciclo text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v public.contas; e public.empresas; c public.cobrancas; pl public.planos;
  v_meses integer := case when p_ciclo = 'anual' then 12 else 1 end;
  v_valor numeric; v_site text; j jsonb;
begin
  v := interno.dona_atual(p_token);
  if p_ciclo is null or p_ciclo not in ('mensal','anual') then return jsonb_build_object('ok',false,'erro','Ciclo inválido.'); end if;
  select * into e from public.empresas where id = interno.empresa_atual();
  if not found then return jsonb_build_object('ok',false,'erro','Empresa inválida.'); end if;
  perform pg_advisory_xact_lock(hashtextextended('checkout:'||e.id::text,0));
  select * into pl from public.planos where codigo = coalesce(nullif(p_plano, ''), e.plano) and visivel;
  if not found then return jsonb_build_object('ok', false, 'erro', 'Plano inválido.'); end if;
  if not exists (select 1 from interno.segredos where chave = 'mp_token' and valor <> '') then
    return jsonb_build_object('ok', false, 'erro', 'Pagamento pelo app ainda não está disponível. Fale com a Tons Dellas.');
  end if;
  v_valor := case when v_meses = 12 then interno.valor_anual(e.id, pl.codigo) else interno.valor_mensal(e.id, pl.codigo) end;
  if v_valor is null or v_valor <= 0 then return jsonb_build_object('ok', false, 'erro', 'Valor do plano não configurado.'); end if;

  select * into c from public.cobrancas x
  where x.empresa_id = e.id and x.status = 'pendente' and x.plano = pl.codigo and x.valor = v_valor and x.meses = v_meses
    and x.link is not null and x.criado_em > now() - interval '24 hours'
  order by x.criado_em desc limit 1;
  if found then return jsonb_build_object('ok', true, 'link', c.link, 'id', c.id, 'valor', c.valor, 'meses', c.meses); end if;

  insert into public.cobrancas (empresa_id, plano, valor, meses) values (e.id, pl.codigo, v_valor, v_meses) returning * into c;
  v_site := 'https://' || coalesce(e.dominio, e.slug || '.tonsdellas.com.br');
  j := interno.mp('POST', '/checkout/preferences', jsonb_strip_nulls(jsonb_build_object(
    'items', jsonb_build_array(jsonb_build_object(
      'id', 'plano-' || pl.codigo || case when v_meses = 12 then '-anual' else '' end,
      'title', 'Tons Dellas · Plano ' || pl.nome || case when v_meses = 12 then ' · anual (12 meses)' else ' · 1 mês' end,
      'description', 'Assinatura do app ' || e.nome, 'quantity', 1, 'currency_id', 'BRL', 'unit_price', v_valor)),
    'external_reference', c.id::text,
    'payer', case when v.email is not null then jsonb_build_object('email', v.email, 'name', v.nome) else null end,
    'payment_methods', jsonb_build_object('installments', case when v_meses = 12 then 12 else 1 end),
    'back_urls', jsonb_build_object(
      'success', v_site || '/admin/plano?pagamento=' || c.id,
      'pending', v_site || '/admin/plano?pagamento=' || c.id,
      'failure', v_site || '/admin/plano?pagamento=' || c.id),
    'auto_return', 'approved',
    'statement_descriptor', 'TONSDELLAS',
    'expires', true,
    'expiration_date_to', to_char((now() + interval '3 days') at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.000"Z"'))));
  if coalesce(j->>'id','')='' or coalesce(j->>'init_point','') !~ '^https://([a-z0-9-]+[.])*mercadopago[.]com([.]br)?/' then raise exception 'Checkout inválido. Tente novamente.'; end if;
  update public.cobrancas set link = j->>'init_point', mp_preferencia = j->>'id' where id = c.id;
  return jsonb_build_object('ok', true, 'link', j->>'init_point', 'id', c.id, 'valor', v_valor, 'meses', v_meses);
end;
$function$
;
-- Checkout reads private billing tables and the gateway through the validated owner guard.
alter function public.admin_mensalidade_ciclo(text,text,text) owner to postgres;
revoke all on function public.admin_mensalidade_ciclo(text,text,text) from public,anon,authenticated;
grant execute on function public.admin_mensalidade_ciclo(text,text,text) to anon,authenticated;
-- Route the legacy monthly endpoint through the same protected implementation.
create or replace function public.admin_mensalidade(p_token text,p_plano text default null) returns jsonb
language sql security definer set search_path='' as $$
 select public.admin_mensalidade_ciclo(p_token,p_plano,'mensal');
$$;
-- Explicitly maintain ownership and grants of existing RPCs.
revoke execute on function interno.cobranca_paga(uuid,text,text),interno.mp_conferir(uuid),interno.mp_revisar_pagas(),interno.pagamento_manual(uuid,integer),interno.conciliar_cobrancas() from public,anon,authenticated;
grant execute on function interno.cobranca_paga(uuid,text,text),interno.mp_conferir(uuid),interno.mp_revisar_pagas(),interno.pagamento_manual(uuid,integer),interno.conciliar_cobrancas() to app_dono;
-- Minimal audit trail: never persist tokens, passwords, card data or raw headers.
create table if not exists interno.security_audit (
 id bigint generated always as identity primary key,
 criado timestamptz not null default now(), evento text not null,
 empresa_id uuid, conta_id uuid, referencia uuid, detalhe jsonb not null default '{}'::jsonb
);
alter table interno.security_audit enable row level security;
revoke all on interno.security_audit from public,anon,authenticated,app_dono,service_role;
create index if not exists security_audit_criado_v51 on interno.security_audit(criado desc);
create or replace function interno.security_audit_sessao() returns trigger
language plpgsql security definer set search_path='' as $$
declare c public.contas;
begin
 select * into c from public.contas where id=new.conta_id;
 if c.papel in ('admin','master','profissional') then
  insert into interno.security_audit(evento,empresa_id,conta_id,detalhe) values('sessao_criada',c.empresa_id,c.id,jsonb_build_object('perfil',c.papel,'expira_em',new.expira_em));
 end if;
 return new;
end $$;
create or replace function interno.security_audit_cobranca() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if tg_op='INSERT' then
  insert into interno.security_audit(evento,empresa_id,referencia,detalhe) values('cobranca_criada',new.empresa_id,new.id,jsonb_build_object('valor',new.valor,'meses',new.meses,'plano',new.plano));
 elsif new.status is distinct from old.status then
  insert into interno.security_audit(evento,empresa_id,referencia,detalhe) values('cobranca_status',new.empresa_id,new.id,jsonb_build_object('antes',old.status,'depois',new.status,'meses',new.meses));
 end if;
 return new;
end $$;
revoke all on function interno.security_audit_sessao(),interno.security_audit_cobranca() from public,anon,authenticated,app_dono,service_role;
drop trigger if exists security_audit_sessao_v51 on public.sessoes;
create trigger security_audit_sessao_v51 after insert on public.sessoes for each row execute function interno.security_audit_sessao();
drop trigger if exists security_audit_cobranca_v51 on public.cobrancas;
create trigger security_audit_cobranca_v51 after insert or update of status on public.cobrancas for each row execute function interno.security_audit_cobranca();
create or replace function public.master_security_status(p_token text) returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 perform interno.so_master(p_token);
 return jsonb_build_object('ok',true,
 'auditoria_7d',(select count(*) from interno.security_audit where criado>=now()-interval '7 days'),
 'sessoes_admin_7d',(select count(*) from interno.security_audit where evento='sessao_criada' and criado>=now()-interval '7 days'),
 'cobrancas_7d',(select count(*) from interno.security_audit where evento='cobranca_criada' and criado>=now()-interval '7 days'),
 'ultimos',coalesce((select jsonb_agg(to_jsonb(x) order by criado desc) from (select a.criado,a.evento,e.nome as empresa,a.detalhe from interno.security_audit a left join public.empresas e on e.id=a.empresa_id order by a.criado desc limit 30) x),'[]'::jsonb));
end $$;
revoke all on function public.master_security_status(text) from public,anon,authenticated;
grant execute on function public.master_security_status(text) to anon,authenticated;
notify pgrst,'reload schema';
