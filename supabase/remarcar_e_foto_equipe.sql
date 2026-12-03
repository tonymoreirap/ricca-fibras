-- Remarcar um horário pela agenda da dona e foto da profissional na lista pública da equipe.

-- Remarcar: muda início/fim (mesma duração) e, se pedido, a profissional.
-- Choque de horário é barrado pela própria trava da tabela (mesmo caminho do admin_status).
create or replace function public.admin_remarcar(p_token text, p_codigo text, p_inicio timestamptz, p_profissional uuid default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v public.contas; a public.agendamentos; v_dur interval; v_prof public.equipe;
begin
  v := interno.conta_da_sessao(p_token, array['admin', 'master']);
  select * into a from public.agendamentos where codigo = upper(btrim(p_codigo));
  if not found then return jsonb_build_object('ok', false, 'erro', 'Agendamento não encontrado.'); end if;
  if a.status not in ('aguardando_sinal', 'aguardando_confirmacao', 'confirmado') then
    return jsonb_build_object('ok', false, 'erro', 'Só dá para remarcar horários ativos.');
  end if;
  if p_inicio is null or p_inicio < now() then
    return jsonb_build_object('ok', false, 'erro', 'Escolha um horário no futuro.');
  end if;
  v_dur := a.fim - a.inicio;
  if p_profissional is not null then
    select * into v_prof from interno.equipe_valida() q where q.id = p_profissional;
    if not found then return jsonb_build_object('ok', false, 'erro', 'Profissional indisponível.'); end if;
  end if;
  begin
    update public.agendamentos set inicio = p_inicio, fim = p_inicio + v_dur, atualizado_em = now(),
      profissional_id = case when p_profissional is not null then p_profissional else profissional_id end,
      profissional_nome = case when p_profissional is not null then v_prof.nome else profissional_nome end
    where id = a.id returning * into a;
  exception when exclusion_violation then
    return jsonb_build_object('ok', false, 'erro', 'Esse horário já foi ocupado por outro agendamento.');
  end;
  return jsonb_build_object('ok', true, 'agendamento', interno.json_agendamento(a));
end;
$$;
alter function public.admin_remarcar(text, text, timestamptz, uuid) owner to app_dono;
revoke all on function public.admin_remarcar(text, text, timestamptz, uuid) from public;
grant execute on function public.admin_remarcar(text, text, timestamptz, uuid) to anon, authenticated, service_role;

-- Foto da profissional (a que ela mesma cadastrou no perfil) na lista pública da equipe.
create or replace function public.equipe_publica(p_servico text default null) returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', q.id, 'nome', q.nome, 'servicos', q.servicos,
    'foto', (select c.foto from public.contas c where c.equipe_id = q.id and c.papel = 'profissional' limit 1))
    order by q.ordem, q.criado_em), '[]')
  from interno.equipe_valida() q
  where p_servico is null or cardinality(q.servicos) = 0 or p_servico = any(q.servicos);
$$;

-- Foto também na lista de equipe da dona (agenda). Igual à versão em produção, só com 'foto' a mais.
create or replace function public.admin_equipe(p_token text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v public.contas; v_lim integer; v_emp uuid := interno.empresa_atual();
begin
  v := interno.conta_da_sessao(p_token, array['admin', 'master']);
  v_lim := interno.limite_equipe(v_emp);
  return jsonb_build_object('ok', true, 'limite', v_lim,
    'equipe', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', q.id, 'nome', q.nome, 'comissao_pct', q.comissao_pct,
        'foto', (select c.foto from public.contas c where c.equipe_id = q.id and c.papel = 'profissional' limit 1),
        'acesso', (select jsonb_build_object('celular', c.celular, 'ativo', c.senha_hash is not null,
                     'convite_pendente', c.senha_hash is null and c.convite_expira > now(), 'ver_valores', c.ver_valores)
                   from public.contas c where c.papel = 'profissional' and c.equipe_id = q.id), 'servicos', q.servicos, 'ativo', q.ativo, 'ordem', q.ordem,
        'fora_do_plano', q.ativo and q.pos > v_lim,
        'futuros', (select count(*) from public.agendamentos a where a.profissional_id = q.id
                    and a.status in ('aguardando_sinal', 'aguardando_confirmacao', 'confirmado') and a.inicio > now() and not a.demo))
        order by not q.ativo, q.ordem, q.criado_em)
      from (select e.*, case when e.ativo then row_number() over (partition by e.ativo order by e.ordem, e.criado_em) end pos
            from public.equipe e) q), '[]'),
    'servicos', coalesce((select jsonb_agg(jsonb_build_object('codigo', s.codigo, 'nome', s.nome) order by s.ordem)
                          from public.servicos_agenda s where s.ativo), '[]'));
end;
$$;
