-- Recebimentos: como o salão recebe o sinal e como a cliente pagou o atendimento.

alter table public.agendamentos
  add column if not exists forma_pagamento text check (forma_pagamento in ('dinheiro', 'pix', 'credito', 'debito', 'outra')),
  add column if not exists valor_pago numeric(10, 2) check (valor_pago >= 0),
  add column if not exists pago_em timestamptz;

-- lê as escolhas de recebimento do salão (sem nenhum segredo)
create or replace function public.admin_recebimentos(p_token text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare e public.empresas;
begin
  perform interno.conta_da_sessao(p_token, array['admin', 'master']);
  select * into e from public.empresas where id = interno.empresa_atual();
  if not found then return jsonb_build_object('ok', false, 'erro', 'Empresa não encontrada.'); end if;
  return jsonb_build_object('ok', true, 'recebimentos',
    jsonb_build_object('sinal', 'manual', 'formas', jsonb_build_array('dinheiro', 'pix', 'credito', 'debito'), 'maquininha', '')
    || coalesce(e.config->'recebimentos', '{}'::jsonb));
end;
$$;

create or replace function public.admin_recebimentos_salvar(p_token text, p jsonb)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare e public.empresas; v_formas jsonb; v_sinal text := coalesce(p->>'sinal', 'manual');
begin
  perform interno.conta_da_sessao(p_token, array['admin', 'master']);
  select * into e from public.empresas where id = interno.empresa_atual();
  if not found then return jsonb_build_object('ok', false, 'erro', 'Empresa não encontrada.'); end if;
  -- por enquanto só o Pix manual está ativo; as conexões automáticas entram depois
  if v_sinal <> 'manual' then
    return jsonb_build_object('ok', false, 'erro', 'Essa forma de receber o sinal ainda não está disponível.');
  end if;
  select coalesce(jsonb_agg(f), '[]'::jsonb) into v_formas
    from (select distinct f from jsonb_array_elements_text(coalesce(p->'formas', '[]'::jsonb)) f
          where f in ('dinheiro', 'pix', 'credito', 'debito', 'outra')) x;
  update public.empresas set config = config || jsonb_build_object('recebimentos',
      jsonb_build_object('sinal', v_sinal, 'formas', v_formas, 'maquininha', left(btrim(coalesce(p->>'maquininha', '')), 40))),
    atualizado_em = now()
  where id = e.id;
  return jsonb_build_object('ok', true);
end;
$$;

-- conclui o atendimento já registrando como a cliente pagou
create or replace function public.admin_baixar(p_token text, p_codigo text, p_forma text, p_valor numeric)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare a public.agendamentos;
begin
  perform interno.conta_da_sessao(p_token, array['admin', 'master']);
  if p_forma not in ('dinheiro', 'pix', 'credito', 'debito', 'outra') then
    return jsonb_build_object('ok', false, 'erro', 'Escolha como a cliente pagou.');
  end if;
  if p_valor is null or p_valor < 0 or p_valor > 100000 then
    return jsonb_build_object('ok', false, 'erro', 'Valor inválido.');
  end if;
  select * into a from public.agendamentos
   where codigo = upper(btrim(p_codigo)) and empresa_id = interno.empresa_atual();
  if not found then return jsonb_build_object('ok', false, 'erro', 'Agendamento não encontrado.'); end if;
  if a.status not in ('confirmado', 'concluido') then
    return jsonb_build_object('ok', false, 'erro', 'Só dá para dar baixa em horário confirmado.');
  end if;
  update public.agendamentos set status = 'concluido', forma_pagamento = p_forma, valor_pago = round(p_valor, 2),
    pago_em = now(), atualizado_em = now()
  where id = a.id returning * into a;
  return jsonb_build_object('ok', true, 'agendamento', interno.json_agendamento(a));
end;
$$;

revoke all on function public.admin_recebimentos(text), public.admin_recebimentos_salvar(text, jsonb), public.admin_baixar(text, text, text, numeric) from public;
grant execute on function public.admin_recebimentos(text), public.admin_recebimentos_salvar(text, jsonb), public.admin_baixar(text, text, text, numeric) to anon, authenticated, app_dono;
alter function public.admin_recebimentos(text) owner to app_dono;
alter function public.admin_recebimentos_salvar(text, jsonb) owner to app_dono;
alter function public.admin_baixar(text, text, text, numeric) owner to app_dono;
