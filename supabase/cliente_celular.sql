-- Corrigir o celular de uma cliente (ex.: cadastrada com número provisório 00000…).
-- Atualiza a conta e todos os agendamentos/fila dela. Se o número real já existir
-- e o antigo for provisório, junta as duas fichas.
create or replace function public.admin_cliente_celular(p_token text, p_antigo text, p_novo text)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v public.contas; a public.contas; n public.contas;
  v_ant text := interno.celular(p_antigo);
  v_novo text := interno.celular(p_novo);
  v_emp uuid;
begin
  v := interno.conta_da_sessao(p_token, array['admin', 'master']);
  v_emp := coalesce(v.empresa_id, interno.empresa_atual());
  if v_novo is null then return jsonb_build_object('ok', false, 'erro', 'Celular inválido.'); end if;
  select * into a from public.contas where papel = 'cliente' and celular = v_ant and empresa_id = v_emp;
  if not found then return jsonb_build_object('ok', false, 'erro', 'Cliente não encontrada.'); end if;
  if v_ant = v_novo then return jsonb_build_object('ok', true, 'unida', false); end if;
  select * into n from public.contas where papel = 'cliente' and celular = v_novo and empresa_id = v_emp;
  if found then
    if v_ant !~ '^0{5}' then
      return jsonb_build_object('ok', false, 'erro', 'Este celular já pertence a outra cliente.');
    end if;
    update public.agendamentos set conta_id = n.id, cliente_celular = v_novo where empresa_id = v_emp and (conta_id = a.id or cliente_celular = v_ant);
    update public.fila_espera set conta_id = n.id, cliente_celular = v_novo where empresa_id = v_emp and (conta_id = a.id or cliente_celular = v_ant);
    delete from public.contas where id = a.id;
    return jsonb_build_object('ok', true, 'unida', true);
  end if;
  update public.contas set celular = v_novo where id = a.id;
  update public.agendamentos set cliente_celular = v_novo where empresa_id = v_emp and (conta_id = a.id or cliente_celular = v_ant);
  update public.fila_espera set cliente_celular = v_novo where empresa_id = v_emp and (conta_id = a.id or cliente_celular = v_ant);
  return jsonb_build_object('ok', true, 'unida', false);
end;
$function$;

alter function public.admin_cliente_celular(text, text, text) owner to app_dono;
revoke all on function public.admin_cliente_celular(text, text, text) from public;
grant execute on function public.admin_cliente_celular(text, text, text) to anon, authenticated, service_role;
