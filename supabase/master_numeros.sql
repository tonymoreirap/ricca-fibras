-- Números do painel Master: receita mensal, salões parados e saídas.
-- Só lê dados; quem chama precisa ser master (interno.so_master).
create or replace function public.master_numeros(p_token text)
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_hoje date := interno.hoje();
  v_mrr numeric;
begin
  perform interno.so_master(p_token);

  -- receita mensal: salões ativos pagantes; o plano anual entra dividido por 12
  select coalesce(sum(case when e.ciclo = 'anual' then coalesce(p.preco_anual, p.preco * 12) / 12 else p.preco end), 0)
    into v_mrr
    from public.empresas e join public.planos p on p.codigo = e.plano
   where e.situacao = 'ativa' and e.ativa
     and exists (select 1 from public.cobrancas c where c.empresa_id = e.id and c.status = 'paga');

  return jsonb_build_object(
    'ok', true,
    'receita_mensal', round(v_mrr, 2),
    'pagantes', (select count(*) from public.empresas e where e.situacao = 'ativa' and e.ativa
                   and exists (select 1 from public.cobrancas c where c.empresa_id = e.id and c.status = 'paga')),
    'em_teste', (select count(*) from public.empresas where situacao = 'teste'),
    'atrasadas', (select count(*) from public.empresas where situacao = 'atrasada'),
    'novas_30d', (select count(*) from public.empresas where criado_em > now() - interval '30 days'),
    -- teste que termina em até 3 dias
    'testes_acabando', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'nome', e.nome, 'dias', e.teste_ate - v_hoje) order by e.teste_ate)
        from public.empresas e where e.situacao = 'teste' and e.teste_ate between v_hoje and v_hoje + 3), '[]'::jsonb),
    -- salão ativo ou em teste sem nenhum agendamento criado nos últimos 14 dias
    'parados', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'nome', e.nome,
          'ultimo', (select max(a.criado_em) from public.agendamentos a where a.empresa_id = e.id and not a.demo)) order by e.nome)
        from public.empresas e
        where e.ativa and e.situacao in ('ativa', 'teste')
          and not exists (select 1 from public.agendamentos a where a.empresa_id = e.id and not a.demo and a.criado_em > now() - interval '14 days')), '[]'::jsonb),
    -- saídas: pagamento atrasado, acesso suspenso ou teste vencido sem assinatura
    'saidas', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'nome', e.nome, 'situacao', e.situacao, 'vence_em', e.vence_em, 'teste_ate', e.teste_ate) order by e.nome)
        from public.empresas e where e.situacao in ('atrasada', 'suspensa') or (e.situacao = 'teste' and e.teste_ate < v_hoje)), '[]'::jsonb)
  );
end;
$$;

revoke all on function public.master_numeros(text) from public;
grant execute on function public.master_numeros(text) to anon, authenticated, app_dono;
alter function public.master_numeros(text) owner to app_dono;
