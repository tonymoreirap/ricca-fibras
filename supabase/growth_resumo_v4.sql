-- Optional executive digest: disabled by default, reuses existing Resend queue.
create table if not exists interno.growth_resumo_config (
 conta_id uuid primary key references public.contas(id) on delete cascade,
 ativo boolean not null default false, atualizado_em timestamptz not null default now()
);
alter table interno.growth_resumo_config enable row level security;
revoke all on interno.growth_resumo_config from public,anon,authenticated,app_dono,service_role;
create unique index if not exists growth_resumo_email_unico on public.emails(tipo,referencia) where tipo='growth_resumo';
create or replace function public.master_growth_resumo(p_token text,p_ativo boolean default null) returns jsonb
language plpgsql security definer set search_path='' as $$
declare m public.contas; cfg boolean; pronto boolean; ultima text; ultimo timestamptz;
begin
 m:=interno.so_master(p_token);
 select exists(select 1 from interno.segredos where chave='resend_chave' and coalesce(valor,'')<>'') into pronto;
 if p_ativo is not null then
  if p_ativo and (not pronto or coalesce(m.email,'') !~ '^[^@[:space:]]+@[^@[:space:]]+[.][^@[:space:]]+$') then return jsonb_build_object('ok',false,'erro','Configure o e-mail do Master e o Resend antes de ativar.'); end if;
  insert into interno.growth_resumo_config(conta_id,ativo) values(m.id,p_ativo) on conflict(conta_id) do update set ativo=excluded.ativo,atualizado_em=now();
  if not p_ativo then update public.emails set status='expirado' where tipo='growth_resumo' and referencia like m.id::text||':%' and status='pendente';end if;
 end if;
 select ativo into cfg from interno.growth_resumo_config where conta_id=m.id;
 select status,criado_em into ultima,ultimo from public.emails where tipo='growth_resumo' and referencia like m.id::text||':%' order by criado_em desc limit 1;
 return jsonb_build_object('ok',true,'ativo',coalesce(cfg,false),'resend',pronto,'email',m.email,'ultimo_status',ultima,'ultimo_em',ultimo);
end $$;
revoke all on function public.master_growth_resumo(text,boolean) from public,anon,authenticated,app_dono,service_role;
grant execute on function public.master_growth_resumo(text,boolean) to anon,authenticated;
create or replace function interno.growth_enfileirar_resumo() returns integer
language plpgsql security definer set search_path='' as $$
declare fim date:=(now() at time zone 'America/Fortaleza')::date; ini date:=fim-7; inicio timestamptz; final timestamptz; visitas bigint; sessoes bigint; leads bigint; cadastros bigint; pagantes bigint; receita numeric; html text; n integer;
begin
 if not exists(select 1 from interno.growth_resumo_config where ativo) then return 0;end if;
 if not exists(select 1 from interno.segredos where chave='resend_chave' and coalesce(valor,'')<>'') then return 0;end if;
 inicio:=ini::timestamp at time zone 'America/Fortaleza'; final:=fim::timestamp at time zone 'America/Fortaleza';
 select count(*) into visitas from public.visitas where empresa_id is null and dia>=ini and dia<fim;
 select count(distinct (dia,sessao)) into sessoes from interno.growth_eventos where dia>=ini and dia<fim and evento='pagina';
 select count(*) into leads from public.contatos where criado_em>=inicio and criado_em<final;
 select count(*) into cadastros from public.empresas where origem='cadastro' and criado_em>=inicio and criado_em<final;
 select count(distinct empresa_id),coalesce(sum(valor),0) into pagantes,receita from public.cobrancas where status='paga' and estornada_em is null and pago_em>=inicio and pago_em<final;
 html:=format('<div style="font-family:Arial,sans-serif;color:#302219;max-width:600px;margin:auto"><h1>TONS DELLAS | Growth</h1><p>Resumo executivo de %s a %s (Fortaleza)</p><ul><li>Visitas históricas (visitantes-dia): %s</li><li>Sessões-dia V4: %s</li><li>Contatos recebidos: %s</li><li>Salões criados: %s</li><li>Salões com pagamentos no período: %s</li><li>Pagamentos não estornados no período: R$ %s</li></ul><p><a href="https://ricafibras.tonsdellas.com.br/master/inteligencia-comercial">Abrir Inteligência Comercial</a></p><p>Você pode desativar este resumo na aba Alertas do Master.</p></div>',to_char(ini,'DD/MM/YYYY'),to_char(fim-1,'DD/MM/YYYY'),visitas,sessoes,leads,cadastros,pagantes,to_char(receita,'FM999999999999990D00'));
 insert into public.emails(empresa_id,tipo,referencia,para,assunto,html)
 select null,'growth_resumo',c.id::text||':'||fim::text,c.email,'Tons Dellas | Resumo comercial semanal',html
 from interno.growth_resumo_config cfg join public.contas c on c.id=cfg.conta_id
 where cfg.ativo and c.papel='master' and coalesce(c.email,'') ~ '^[^@[:space:]]+@[^@[:space:]]+[.][^@[:space:]]+$'
 on conflict do nothing;
 get diagnostics n=row_count;
 return n;
end $$;
revoke all on function interno.growth_enfileirar_resumo() from public,anon,authenticated,app_dono,service_role;
-- pg_cron runs weekly; no mail is sent unless an authenticated Master opts in.
select cron.schedule('growth-resumo-semanal','0 11 * * 1','select interno.growth_enfileirar_resumo()');
notify pgrst,'reload schema';
