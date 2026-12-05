-- Cliente identificada pelo ID (contas.id), não pelo nome nem pelo celular.
-- Antes: tudo era ligado pelo celular; duas clientes sem celular caíam na mesma ficha
-- e, ao renomear uma, as duas mudavam. Agora: várias clientes com o mesmo nome convivem,
-- cliente pode ser criada sem celular (recebe um número provisório 00000…) e cada
-- alteração vale só para a ficha escolhida.

-- 1) Gera um celular provisório livre dentro do salão.
create or replace function interno.celular_provisorio(p_empresa uuid)
returns text language plpgsql security definer set search_path to '' as $f$
declare n int; v text;
begin
  select coalesce(max(substr(celular, 6)::int), 0) + 1 into n
  from public.contas where papel = 'cliente' and empresa_id = p_empresa and celular ~ '^0{5}[0-9]{5}$';
  loop
    v := '00000' || lpad(n::text, 5, '0');
    exit when not exists (select 1 from public.contas where papel = 'cliente' and empresa_id = p_empresa and celular = v);
    n := n + 1;
  end loop;
  return v;
end $f$;

-- 2) O agendamento passa a informar a qual cliente (ID) pertence.
create or replace function interno.json_agendamento(a agendamentos)
returns jsonb language sql immutable set search_path to '' as $f$
  select jsonb_build_object(
    'codigo', a.codigo, 'servico', a.servico, 'servico_nome', a.servico_nome,
    'cliente_nome', a.cliente_nome, 'cliente_celular', a.cliente_celular, 'conta_id', a.conta_id,
    'inicio', a.inicio, 'fim', a.fim, 'valor', a.valor, 'sinal', a.sinal,
    'status', a.status, 'criado_por', a.criado_por, 'criado_em', a.criado_em,
    'atualizado_em', a.atualizado_em, 'pix_informado_em', a.pix_informado_em, 'demo', a.demo,
    'profissional_id', a.profissional_id, 'profissional_nome', a.profissional_nome,
    'codigo_confirmacao', a.codigo_confirmacao, 'confirmacao_pedida_em', a.confirmacao_pedida_em,
    'cancelado_em', a.cancelado_em, 'cancelado_por', a.cancelado_por, 'motivo_cancelamento', a.motivo_cancelamento);
$f$;

-- 3) Lista de clientes: uma linha por ficha (ID), com seus próprios agendamentos.
create or replace function public.admin_painel(p_token text)
returns jsonb language plpgsql security definer set search_path to '' as $f$
declare
  v public.contas;
  v_emp uuid;
  v_hoje date := (now() at time zone 'America/Fortaleza')::date;
  v_mes_ini timestamptz := (date_trunc('month', now() at time zone 'America/Fortaleza')) at time zone 'America/Fortaleza';
  v_mes_fim timestamptz := (date_trunc('month', now() at time zone 'America/Fortaleza') + interval '1 month') at time zone 'America/Fortaleza';
  v_clientes jsonb;
begin
  v := interno.conta_da_sessao(p_token, array['admin', 'master']);
  v_emp := coalesce(v.empresa_id, interno.empresa_atual());

  with cel as (
    select c.id as conta_id, c.celular from public.contas c where c.papel = 'cliente' and c.empresa_id = v_emp
    union all
    select null::uuid, a.cliente_celular from public.agendamentos a
    where a.empresa_id = v_emp and a.conta_id is null
      and not exists (select 1 from public.contas c where c.papel = 'cliente' and c.empresa_id = v_emp and c.celular = a.cliente_celular)
    group by a.cliente_celular
  ), base as (
    select x.conta_id, x.celular,
           g.nome, g.atendimentos, g.ultimo, g.primeiro, g.proximo, g.pago, g.demo, g.ultimo_servico
    from cel x
    left join lateral (
      select (array_agg(a.cliente_nome order by a.criado_em desc))[1] as nome,
             count(*) filter (where a.status = 'concluido') as atendimentos,
             max(a.fim) filter (where a.status = 'concluido') as ultimo,
             min(a.inicio) filter (where a.status = 'concluido') as primeiro,
             min(a.inicio) filter (where a.status in ('aguardando_sinal', 'aguardando_confirmacao', 'confirmado') and a.inicio > now()) as proximo,
             coalesce(sum(case when a.status = 'concluido' then a.valor when a.status = 'confirmado' then a.sinal else 0 end), 0) as pago,
             bool_or(a.demo) as demo,
             (array_agg(a.servico order by a.inicio desc) filter (where a.status <> 'cancelado'))[1] as ultimo_servico
      from public.agendamentos a
      where a.empresa_id = v_emp
        and (a.conta_id = x.conta_id or (a.conta_id is null and a.cliente_celular = x.celular))
    ) g on true
  )
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', c.id, 'celular', b.celular, 'nome', coalesce(c.nome, b.nome), 'atendimentos', coalesce(b.atendimentos, 0),
      'ultimo', b.ultimo, 'proximo', b.proximo, 'pago', coalesce(b.pago, 0), 'demo', coalesce(c.demo, b.demo, false),
      'ultimo_servico', b.ultimo_servico,
      'cliente_desde', coalesce(c.cliente_desde, b.primeiro::date, c.criado_em::date),
      'nivel', interno.nivel(coalesce(c.cliente_desde, b.primeiro::date)),
      'tem_conta', coalesce(c.senha_hash is not null, false), 'verificado', coalesce(c.verificado, false),
      'convite_pendente', coalesce(c.senha_hash is null and c.convite_expira > now(), false),
      'aniversario', c.aniversario, 'observacoes', c.observacoes,
      'manutencao', interno.manutencao(b.celular, null, true)
    ) order by coalesce(c.nome, b.nome), b.celular), '[]'::jsonb)
  into v_clientes
  from base b left join public.contas c on c.id = b.conta_id;

  return jsonb_build_object(
    'eu', jsonb_build_object('nome', v.nome, 'papel', v.papel, 'email', v.email),
    'resumo', jsonb_build_object(
      'hoje', (select count(*) from public.agendamentos a where a.status in ('aguardando_sinal', 'aguardando_confirmacao', 'confirmado', 'concluido')
               and (a.inicio at time zone 'America/Fortaleza')::date = v_hoje),
      'pendentes', (select count(*) from public.agendamentos a where a.status = 'aguardando_sinal' and a.fim > now()),
      'recebido_mes', coalesce((select sum(case when a.status = 'concluido' then a.valor else a.sinal end)
               from public.agendamentos a where a.status in ('confirmado', 'concluido')
               and a.inicio >= v_mes_ini and a.inicio < v_mes_fim), 0),
      'previsto_mes', coalesce((select sum(a.valor) from public.agendamentos a
               where a.status in ('aguardando_sinal', 'aguardando_confirmacao', 'confirmado', 'concluido')
               and a.inicio >= v_mes_ini and a.inicio < v_mes_fim), 0),
      'confirmar', (select count(*) from public.agendamentos a where a.status = 'aguardando_confirmacao' and a.fim > now()),
      'exemplos', (select count(*) from public.agendamentos a where a.demo)
    ),
    'agendamentos', coalesce((select jsonb_agg(interno.json_agendamento(a) order by a.inicio)
      from public.agendamentos a
      where a.inicio >= now() - interval '70 days' and a.inicio < now() + interval '120 days'), '[]'::jsonb),
    'clientes', v_clientes
  );
end $f$;

-- 4) Agendar para uma cliente escolhida pelo ID, ou para uma NOVA cliente (celular opcional).
create or replace function public.admin_agendar_cliente(
  p_token text, p_servico text, p_inicio timestamptz, p_conta uuid, p_nome text,
  p_celular text, p_confirmado boolean, p_profissional uuid)
returns jsonb language plpgsql security definer set search_path to '' as $f$
declare
  v public.contas; c public.contas; a public.agendamentos; v_conv text; v_emp uuid;
  v_cel text := interno.celular(p_celular);
  v_nome text := btrim(coalesce(p_nome, ''));
begin
  v := interno.conta_da_sessao(p_token, array['admin', 'master']);
  v_emp := coalesce(v.empresa_id, interno.empresa_atual());
  if p_conta is not null then
    select * into c from public.contas where id = p_conta and papel = 'cliente' and empresa_id = v_emp;
    if not found then return jsonb_build_object('ok', false, 'erro', 'Cliente não encontrada.'); end if;
  else
    if char_length(v_nome) < 2 then return jsonb_build_object('ok', false, 'erro', 'Informe o nome da cliente.'); end if;
    if btrim(coalesce(p_celular, '')) <> '' and v_cel is null then return jsonb_build_object('ok', false, 'erro', 'Celular inválido.'); end if;
    if v_cel is not null then
      select * into c from public.contas where papel = 'cliente' and empresa_id = v_emp and celular = v_cel;
    end if;
    if c.id is null then
      insert into public.contas (papel, nome, celular, verificado, cliente_desde)
      values ('cliente', v_nome, coalesce(v_cel, interno.celular_provisorio(v_emp)), true, (now() at time zone 'America/Fortaleza')::date)
      returning * into c;
    end if;
  end if;
  a := interno.inserir_agendamento_eq(p_servico, p_inicio, c.nome, c.celular, c.id, 'admin',
         case when p_confirmado or not interno.cobra_sinal() then 'confirmado' else 'aguardando_sinal' end, p_profissional);
  update public.contas set verificado = true where id = c.id;
  if c.senha_hash is null and not c.demo and c.celular !~ '^0{5}' then v_conv := interno.gerar_convite(c.id); end if;
  return jsonb_build_object('ok', true, 'convite', v_conv, 'agendamento', interno.json_agendamento(a));
end $f$;

-- 5) Renomear/editar: vale só para a ficha escolhida (e os agendamentos ligados a ela).
create or replace function public.admin_cliente_renomear(p_token text, p_celular text, p jsonb)
returns jsonb language plpgsql security definer set search_path to '' as $f$
declare
  v public.contas; c public.contas;
  v_cel text := interno.celular(p_celular);
  v_nome text := btrim(coalesce(p->>'nome', ''));
  v_aniv date; v_emp uuid;
begin
  v := interno.conta_da_sessao(p_token, array['admin', 'master']);
  v_emp := coalesce(v.empresa_id, interno.empresa_atual());
  if char_length(v_nome) < 2 then return jsonb_build_object('ok', false, 'erro', 'Informe o nome da cliente.'); end if;
  begin
    v_aniv := nullif(p->>'aniversario', '')::date;
  exception when others then
    return jsonb_build_object('ok', false, 'erro', 'Data de aniversário inválida.');
  end;
  select * into c from public.contas where papel = 'cliente' and empresa_id = v_emp
    and ((nullif(p->>'id', '') is not null and id = (p->>'id')::uuid) or (nullif(p->>'id', '') is null and celular = v_cel));
  if not found then return jsonb_build_object('ok', false, 'erro', 'Cliente não encontrada.'); end if;
  update public.contas set nome = v_nome, aniversario = v_aniv,
    observacoes = nullif(btrim(coalesce(p->>'observacoes', '')), '')
  where id = c.id;
  update public.agendamentos set cliente_nome = v_nome
    where empresa_id = v_emp and (conta_id = c.id or (conta_id is null and cliente_celular = c.celular));
  update public.fila_espera set cliente_nome = v_nome
    where empresa_id = v_emp and (conta_id = c.id or (conta_id is null and cliente_celular = c.celular));
  return jsonb_build_object('ok', true);
end $f$;

-- 6) Salvar ficha por celular: atualiza só os agendamentos DESTA cliente e deste salão.
create or replace function public.admin_cliente_salvar(p_token text, p jsonb)
returns jsonb language plpgsql security definer set search_path to '' as $f$
declare v public.contas; c public.contas; v_emp uuid;
  v_cel text := interno.celular(p->>'celular'); v_nome text := btrim(coalesce(p->>'nome', ''));
  v_aniv date; v_conv text;
begin
  v := interno.conta_da_sessao(p_token, array['admin', 'master']);
  v_emp := coalesce(v.empresa_id, interno.empresa_atual());
  if char_length(v_nome) < 2 then return jsonb_build_object('ok', false, 'erro', 'Informe o nome da cliente.'); end if;
  if v_cel is null then return jsonb_build_object('ok', false, 'erro', 'Celular inválido.'); end if;
  begin
    v_aniv := nullif(p->>'aniversario', '')::date;
  exception when others then
    return jsonb_build_object('ok', false, 'erro', 'Data de aniversário inválida.');
  end;
  select * into c from public.contas where papel = 'cliente' and celular = v_cel and empresa_id = v_emp;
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
  update public.agendamentos set cliente_nome = v_nome
    where empresa_id = v_emp and (conta_id = c.id or (conta_id is null and cliente_celular = v_cel));
  if c.celular !~ '^0{5}' then v_conv := interno.gerar_convite(c.id); end if;
  return jsonb_build_object('ok', true, 'convite', v_conv,
    'cliente', jsonb_build_object('id', c.id, 'nome', c.nome, 'celular', c.celular, 'tem_conta', c.senha_hash is not null));
end $f$;

-- 7) "Separar": tira UM agendamento da ficha atual e cria uma cliente nova só para ele.
create or replace function public.admin_agendamento_separar(p_token text, p_codigo text, p_nome text)
returns jsonb language plpgsql security definer set search_path to '' as $f$
declare v public.contas; a public.agendamentos; c public.contas; v_emp uuid;
  v_nome text := btrim(coalesce(p_nome, ''));
begin
  v := interno.conta_da_sessao(p_token, array['admin', 'master']);
  v_emp := coalesce(v.empresa_id, interno.empresa_atual());
  select * into a from public.agendamentos where codigo = p_codigo and empresa_id = v_emp;
  if not found then return jsonb_build_object('ok', false, 'erro', 'Agendamento não encontrado.'); end if;
  if v_nome = '' then v_nome := a.cliente_nome; end if;
  if char_length(v_nome) < 2 then return jsonb_build_object('ok', false, 'erro', 'Informe o nome da cliente.'); end if;
  insert into public.contas (papel, nome, celular, verificado, cliente_desde)
  values ('cliente', v_nome, interno.celular_provisorio(v_emp), true, (now() at time zone 'America/Fortaleza')::date)
  returning * into c;
  update public.agendamentos set conta_id = c.id, cliente_celular = c.celular, cliente_nome = v_nome where id = a.id;
  return jsonb_build_object('ok', true, 'id', c.id, 'celular', c.celular);
end $f$;

alter function interno.celular_provisorio(uuid) owner to app_dono;
alter function public.admin_agendar_cliente(text, text, timestamptz, uuid, text, text, boolean, uuid) owner to app_dono;
alter function public.admin_agendamento_separar(text, text, text) owner to app_dono;
revoke all on function interno.celular_provisorio(uuid) from public, anon, authenticated;
grant execute on function public.admin_agendar_cliente(text, text, timestamptz, uuid, text, text, boolean, uuid) to anon, authenticated, service_role;
grant execute on function public.admin_agendamento_separar(text, text, text) to anon, authenticated, service_role;
