-- Agenda interna (painel do salão): lista TODOS os serviços cadastrados e visíveis, com preço.
-- A opção "Agenda no app" (coluna ativo) vale só para o agendamento online da cliente;
-- quem marca pelo painel (admin) pode usar qualquer serviço visível com preço.

-- 1) lista para o painel: igual a servicos_agendaveis, sem exigir "Agenda no app"
create or replace function public.admin_servicos_agendar(p_token text)
returns table(codigo text, nome text, valor numeric, duracao_min integer, sinal_pct numeric, sinal numeric, valor_cheio numeric, promocao text)
language plpgsql stable security definer set search_path = '' as $f$
begin
  perform interno.conta_da_sessao(p_token, array['admin', 'master']);
  return query
  select s.codigo, s.nome, coalesce(pr.preco_promo, s.valor), s.duracao_min,
         case when interno.cobra_sinal() then s.sinal_pct else 0 end,
         case when interno.cobra_sinal() then round(coalesce(pr.preco_promo, s.valor) * s.sinal_pct / 100, 2) else 0 end,
         case when pr.id is not null then s.valor end, pr.titulo
  from public.servicos_agenda s
  left join lateral (select * from interno.promo_do_servico(s.codigo)) pr on pr.id is not null
  where s.visivel and s.valor is not null
  order by s.ordem, s.nome;
end $f$;
alter function public.admin_servicos_agendar(text) owner to app_dono;
revoke all on function public.admin_servicos_agendar(text) from public;
grant execute on function public.admin_servicos_agendar(text) to anon, authenticated, service_role;

-- 2) a gravação aceita serviço sem "Agenda no app" quando quem marca é o painel (admin)
create or replace function pg_temp.trocar(p_fn regprocedure, p_de text, p_para text)
returns void language plpgsql as $$
declare d text := pg_get_functiondef(p_fn);
begin
  if position(p_de in d) = 0 then raise exception 'trecho não encontrado em %: %', p_fn, left(p_de, 80); end if;
  execute replace(d, p_de, p_para);
end;
$$;

select pg_temp.trocar(
  'interno.inserir_agendamento_eq(text, timestamptz, text, text, uuid, text, text, uuid)'::regprocedure,
  $x$s.codigo = p_servico and s.ativo and s.visivel and s.valor is not null$x$,
  $x$s.codigo = p_servico and (s.ativo or v_admin) and s.visivel and s.valor is not null$x$);
