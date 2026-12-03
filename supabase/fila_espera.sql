-- Fila de espera: a cliente pede aviso quando um dia lotado abrir vaga.
-- Quando alguém cancela, quem esperava aquele dia (e cabe no tempo liberado) vira "avisada",
-- a dona recebe o aviso e a cliente vê "abriu um horário" na tela dela.
-- Também: o retorno ideal passa a dizer qual serviço agendar de novo (qualquer ramo de beleza).

create table if not exists public.fila_espera (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid not null default interno.empresa_atual() references public.empresas(id) on delete cascade,
  conta_id uuid not null references public.contas(id) on delete cascade,
  cliente_nome text not null,
  cliente_celular text,
  servico text not null,
  servico_nome text not null,
  dia date not null,
  status text not null default 'esperando' check (status in ('esperando', 'avisada', 'atendida', 'cancelada')),
  criado_em timestamptz not null default now(),
  avisada_em timestamptz
);
alter table public.fila_espera enable row level security;
revoke all on public.fila_espera from anon, authenticated;
create unique index if not exists fila_espera_unica on public.fila_espera (empresa_id, conta_id, servico, dia)
  where status in ('esperando', 'avisada');
create index if not exists fila_espera_dia on public.fila_espera (empresa_id, dia) where status in ('esperando', 'avisada');

-- ---------- cliente ----------
create or replace function public.cliente_fila_entrar(p_token text, p_servico text, p_dia date) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v public.contas; s public.servicos_agenda; v_hoje date := (now() at time zone 'America/Fortaleza')::date;
begin
  v := interno.conta_da_sessao(p_token, array['cliente']);
  select * into s from public.servicos_agenda where codigo = p_servico and ativo;
  if not found then return jsonb_build_object('ok', false, 'erro', 'Serviço indisponível.'); end if;
  if p_dia is null or p_dia < v_hoje or p_dia > v_hoje + 60 then
    return jsonb_build_object('ok', false, 'erro', 'Escolha um dia dentro dos próximos 60 dias.');
  end if;
  if (select count(*) from public.fila_espera where conta_id = v.id and status in ('esperando', 'avisada') and dia >= v_hoje) >= 5 then
    return jsonb_build_object('ok', false, 'erro', 'Você já está em 5 filas de espera. Saia de uma para entrar em outra.');
  end if;
  insert into public.fila_espera (empresa_id, conta_id, cliente_nome, cliente_celular, servico, servico_nome, dia)
  values (interno.empresa_atual(), v.id, v.nome, v.celular, s.codigo, s.nome, p_dia)
  on conflict (empresa_id, conta_id, servico, dia) where status in ('esperando', 'avisada') do nothing;
  return jsonb_build_object('ok', true);
end;
$$;

create or replace function public.cliente_fila_sair(p_token text, p_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v public.contas;
begin
  v := interno.conta_da_sessao(p_token, array['cliente']);
  update public.fila_espera set status = 'cancelada' where id = p_id and conta_id = v.id and status in ('esperando', 'avisada');
  return jsonb_build_object('ok', true);
end;
$$;

create or replace function public.cliente_fila(p_token text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v public.contas;
begin
  v := interno.conta_da_sessao(p_token, array['cliente']);
  return coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'servico', f.servico, 'servico_nome', f.servico_nome,
           'dia', f.dia, 'status', f.status, 'avisada_em', f.avisada_em) order by f.dia, f.criado_em)
         from public.fila_espera f
         where f.conta_id = v.id and f.status in ('esperando', 'avisada')
           and f.dia >= (now() at time zone 'America/Fortaleza')::date), '[]'::jsonb);
end;
$$;

-- ---------- dona ----------
create or replace function public.admin_fila(p_token text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v public.contas;
begin
  v := interno.conta_da_sessao(p_token, array['admin', 'master']);
  return coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'nome', f.cliente_nome, 'celular', f.cliente_celular,
           'servico_nome', f.servico_nome, 'dia', f.dia, 'status', f.status, 'avisada_em', f.avisada_em) order by f.dia, f.criado_em)
         from public.fila_espera f
         where f.empresa_id = interno.empresa_atual() and f.status in ('esperando', 'avisada')
           and f.dia >= (now() at time zone 'America/Fortaleza')::date), '[]'::jsonb);
end;
$$;

create or replace function public.admin_fila_remover(p_token text, p_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v public.contas;
begin
  v := interno.conta_da_sessao(p_token, array['admin', 'master']);
  update public.fila_espera set status = 'cancelada' where id = p_id and empresa_id = interno.empresa_atual();
  return jsonb_build_object('ok', true);
end;
$$;

-- ---------- gatilhos ----------
-- Horário cancelado: avisa quem esperava aquele dia e a dona.
create or replace function interno.fila_aviso_cancelamento() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_dia date := (new.inicio at time zone 'America/Fortaleza')::date; v_min numeric := extract(epoch from (new.fim - new.inicio)) / 60; v_n integer;
begin
  if new.demo or new.empresa_id is null or new.inicio <= now() then return new; end if;
  with marcadas as (
    update public.fila_espera f set status = 'avisada', avisada_em = now()
    from public.servicos_agenda s
    where f.empresa_id = new.empresa_id and f.status = 'esperando' and f.dia = v_dia
      and s.codigo = f.servico and s.duracao_min <= v_min
      and f.conta_id is distinct from new.conta_id
    returning f.id)
  select count(*) into v_n from marcadas;
  if v_n > 0 then
    perform set_config('app.empresa', new.empresa_id::text, true);
    perform interno.enviar_push('Abriu um horário',
      to_char(new.inicio at time zone 'America/Fortaleza', 'DD/MM "às" HH24"h"MI') || ' ficou livre. '
      || v_n || case when v_n = 1 then ' cliente esperava' else ' clientes esperavam' end || ' esse dia: chame pelo painel.',
      '/admin', 'fila-' || new.codigo);
  end if;
  return new;
end;
$$;
drop trigger if exists agendamentos_fila_cancelou on public.agendamentos;
create trigger agendamentos_fila_cancelou after update of status on public.agendamentos
  for each row when (new.status = 'cancelado' and old.status is distinct from 'cancelado')
  execute function interno.fila_aviso_cancelamento();

-- Conseguiu horário no dia da fila: sai da fila.
create or replace function interno.fila_atendida() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.conta_id is not null and new.status <> 'cancelado' then
    update public.fila_espera set status = 'atendida'
    where conta_id = new.conta_id and empresa_id = new.empresa_id and status in ('esperando', 'avisada')
      and dia = (new.inicio at time zone 'America/Fortaleza')::date;
  end if;
  return new;
end;
$$;
drop trigger if exists agendamentos_fila_atendida on public.agendamentos;
create trigger agendamentos_fila_atendida after insert on public.agendamentos
  for each row execute function interno.fila_atendida();

-- ---------- permissões ----------
do $$
declare f text;
begin
  foreach f in array array[
    'public.cliente_fila_entrar(text, text, date)', 'public.cliente_fila_sair(text, uuid)', 'public.cliente_fila(text)',
    'public.admin_fila(text)', 'public.admin_fila_remover(text, uuid)'] loop
    execute format('alter function %s owner to app_dono', f);
    execute format('revoke all on function %s from public', f);
    execute format('grant execute on function %s to anon, authenticated, service_role', f);
  end loop;
end $$;
alter function interno.fila_aviso_cancelamento() owner to app_dono;
alter function interno.fila_atendida() owner to app_dono;
alter table public.fila_espera owner to app_dono;

-- ---------- retorno ideal para qualquer serviço ----------
-- 'retorno' = serviço a agendar de novo: a "manutencao" do salão, se existir; senão o próprio serviço.
create or replace function interno.manutencao(p_celular text, p_conta uuid, p_todos boolean) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object(
    'servico', a.servico_nome,
    'retorno', case when exists (select 1 from public.servicos_agenda x where x.codigo = 'manutencao' and x.ativo) then 'manutencao' else a.servico end,
    'ultimo', a.fim,
    'ciclo_dias', s.ciclo_dias,
    'proxima', ((a.fim at time zone 'America/Fortaleza')::date + s.ciclo_dias),
    'dias_restantes', ((a.fim at time zone 'America/Fortaleza')::date + s.ciclo_dias) - (now() at time zone 'America/Fortaleza')::date
  )
  from public.agendamentos a join public.servicos_agenda s on s.codigo = a.servico
  where a.cliente_celular = p_celular and a.status = 'concluido' and s.ciclo_dias is not null
    and (p_todos or a.conta_id = p_conta)
  order by a.fim desc limit 1;
$$;
