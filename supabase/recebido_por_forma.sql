-- Quanto entrou no mês por forma de pagamento (baixas dos atendimentos) e em sinais.
create or replace function public.admin_recebido_por_forma(p_token text, p_mes date)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_mes date := date_trunc('month', coalesce(p_mes, (now() at time zone 'America/Fortaleza')::date))::date;
  v_ini timestamptz := v_mes::timestamp at time zone 'America/Fortaleza';
  v_fim timestamptz := (v_mes + interval '1 month')::timestamp at time zone 'America/Fortaleza';
begin
  perform interno.conta_da_sessao(p_token, array['admin', 'master']);
  return jsonb_build_object('ok', true,
    'formas', coalesce((select jsonb_agg(jsonb_build_object('forma', forma_pagamento, 'valor', v, 'qtd', n) order by v desc)
        from (select forma_pagamento, sum(valor_pago) v, count(*) n from public.agendamentos
               where not demo and status = 'concluido' and forma_pagamento is not null
                 and inicio >= v_ini and inicio < v_fim group by 1) z), '[]'::jsonb),
    'sem_forma', (select count(*) from public.agendamentos
                   where not demo and status = 'concluido' and forma_pagamento is null and inicio >= v_ini and inicio < v_fim),
    'sinais', (select coalesce(sum(sinal), 0) from public.agendamentos
                where not demo and status in ('confirmado', 'concluido') and inicio >= v_ini and inicio < v_fim),
    'sinais_qtd', (select count(*) from public.agendamentos
                    where not demo and status in ('confirmado', 'concluido') and sinal > 0 and inicio >= v_ini and inicio < v_fim));
end;
$$;
revoke all on function public.admin_recebido_por_forma(text, date) from public;
grant execute on function public.admin_recebido_por_forma(text, date) to anon, authenticated, app_dono;
alter function public.admin_recebido_por_forma(text, date) owner to app_dono;
