-- Editar nome/aniversário/observações de uma cliente SEM mexer no celular
-- (serve para quem ainda está com celular provisório 00000…). O novo nome vale
-- para todos os agendamentos e a fila dela, inclusive os já feitos.
create or replace function public.admin_cliente_renomear(p_token text, p_celular text, p jsonb)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v public.contas; c public.contas;
  v_cel text := interno.celular(p_celular);
  v_nome text := btrim(coalesce(p->>'nome', ''));
  v_aniv date;
  v_emp uuid;
begin
  v := interno.conta_da_sessao(p_token, array['admin', 'master']);
  v_emp := coalesce(v.empresa_id, interno.empresa_atual());
  if char_length(v_nome) < 2 then return jsonb_build_object('ok', false, 'erro', 'Informe o nome da cliente.'); end if;
  begin
    v_aniv := nullif(p->>'aniversario', '')::date;
  exception when others then
    return jsonb_build_object('ok', false, 'erro', 'Data de aniversário inválida.');
  end;
  select * into c from public.contas where papel = 'cliente' and celular = v_cel and empresa_id = v_emp;
  if not found then return jsonb_build_object('ok', false, 'erro', 'Cliente não encontrada.'); end if;
  update public.contas set nome = v_nome, aniversario = v_aniv,
    observacoes = nullif(btrim(coalesce(p->>'observacoes', '')), '')
  where id = c.id returning * into c;
  update public.agendamentos set cliente_nome = v_nome where empresa_id = v_emp and (conta_id = c.id or cliente_celular = v_cel);
  update public.fila_espera set cliente_nome = v_nome where empresa_id = v_emp and (conta_id = c.id or cliente_celular = v_cel);
  return jsonb_build_object('ok', true, 'cliente', jsonb_build_object('nome', c.nome, 'celular', c.celular));
end;
$function$;

alter function public.admin_cliente_renomear(text, text, jsonb) owner to app_dono;
revoke all on function public.admin_cliente_renomear(text, text, jsonb) from public;
grant execute on function public.admin_cliente_renomear(text, text, jsonb) to anon, authenticated, service_role;

-- Salvar cliente: o nome novo passa a valer em todos os horários dela (antes só nos futuros).
create or replace function public.admin_cliente_salvar(p_token text, p jsonb)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare v public.contas; c public.contas; v_cel text := interno.celular(p->>'celular'); v_nome text := btrim(coalesce(p->>'nome', ''));
  v_aniv date; v_conv text;
begin
  v := interno.conta_da_sessao(p_token, array['admin', 'master']);
  if char_length(v_nome) < 2 then return jsonb_build_object('ok', false, 'erro', 'Informe o nome da cliente.'); end if;
  if v_cel is null then return jsonb_build_object('ok', false, 'erro', 'Celular inválido.'); end if;
  begin
    v_aniv := nullif(p->>'aniversario', '')::date;
  exception when others then
    return jsonb_build_object('ok', false, 'erro', 'Data de aniversário inválida.');
  end;
  select * into c from public.contas where papel = 'cliente' and celular = v_cel;
  if found then
    update public.contas set nome = v_nome, aniversario = v_aniv,
      observacoes = nullif(btrim(coalesce(p->>'observacoes', '')), ''), verificado = true
    where id = c.id returning * into c;
  else
    insert into public.contas (papel, nome, celular, verificado, aniversario, observacoes, cliente_desde)
    values ('cliente', v_nome, v_cel, true, v_aniv, nullif(btrim(coalesce(p->>'observacoes', '')), ''),
            coalesce(nullif(p->>'cliente_desde', '')::date, (now() at time zone 'America/Fortaleza')::date))
    returning * into c;
  end if;
  update public.agendamentos set cliente_nome = v_nome where cliente_celular = v_cel;
  v_conv := interno.gerar_convite(c.id);
  return jsonb_build_object('ok', true, 'convite', v_conv,
    'cliente', jsonb_build_object('nome', c.nome, 'celular', c.celular, 'tem_conta', c.senha_hash is not null));
end;
$function$;
