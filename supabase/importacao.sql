-- Importação de dados de um sistema antigo (feita pelo Master, por salão)
-- O navegador lê a planilha, organiza as colunas e manda as linhas em lotes.
-- Cada importação ganha um lote: dá para simular antes e desfazer depois.

create table if not exists public.importacoes (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid not null references public.empresas(id) on delete cascade,
  tipo text not null check (tipo in ('clientes', 'servicos', 'agendamentos')),
  arquivo text,
  novos integer not null default 0,
  atualizados integer not null default 0,
  ignorados integer not null default 0,
  criado_em timestamptz not null default now(),
  desfeita_em timestamptz
);
alter table public.importacoes enable row level security;
revoke all on public.importacoes from anon, authenticated;

alter table public.contas add column if not exists importacao_id uuid references public.importacoes(id) on delete set null;
alter table public.servicos_agenda add column if not exists importacao_id uuid references public.importacoes(id) on delete set null;
alter table public.agendamentos add column if not exists importacao_id uuid references public.importacoes(id) on delete set null;
create index if not exists agendamentos_importacao on public.agendamentos (importacao_id) where importacao_id is not null;
create index if not exists contas_importacao on public.contas (importacao_id) where importacao_id is not null;

-- nome comparável: sem acento, minúsculo, espaços simples
create or replace function interno.nome_chave(p text) returns text
language sql immutable set search_path to '' as $$
  select btrim(regexp_replace(lower(translate(coalesce(p, ''),
    'áàâãäéèêëíìîïóòôõöúùûüçÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇ', 'aaaaaeeeeiiiiooooouuuucAAAAAEEEEIIIIOOOOOUUUUC')), '[^a-z0-9]+', ' ', 'g'))
$$;

-- acha ou cria um serviço pelo nome (serviços criados aqui ficam fora do app até a dona revisar)
create or replace function interno.importar_servico(p_emp uuid, p_nome text, p_lote uuid, p_valor numeric default null, p_dur int default null)
returns public.servicos_agenda
language plpgsql security definer set search_path to '' as $$
declare s public.servicos_agenda; v_cod text; v_dur int;
begin
  select * into s from public.servicos_agenda
  where empresa_id = p_emp and interno.nome_chave(nome) = interno.nome_chave(p_nome) limit 1;
  if found then return s; end if;
  v_cod := interno.importar_servico_codigo(p_emp, p_nome);
  v_dur := least(600, greatest(30, coalesce(p_dur, 60)));
  insert into public.servicos_agenda (empresa_id, codigo, nome, valor, duracao_min, ativo, visivel, ordem, importacao_id, atualizado_em)
  values (p_emp, v_cod, left(btrim(p_nome), 60), nullif(p_valor, 0), v_dur, false, false,
          coalesce((select max(ordem) from public.servicos_agenda where empresa_id = p_emp), 0) + 1, p_lote, now())
  returning * into s;
  return s;
end;
$$;

create or replace function interno.importar_servico_codigo(p_emp uuid, p_nome text) returns text
language plpgsql stable security definer set search_path to '' as $$
declare v_base text; v_cod text; n int := 1;
begin
  v_base := left(coalesce(nullif(trim(both '-' from replace(interno.nome_chave(p_nome), ' ', '-')), ''), 'servico'), 30);
  v_cod := v_base;
  while exists (select 1 from public.servicos_agenda where empresa_id = p_emp and codigo = v_cod) loop n := n + 1; v_cod := v_base || '-' || n; end loop;
  return v_cod;
end;
$$;

-- p_linhas: lista de objetos já organizados pelo navegador (ver lib/importar.js)
create or replace function public.master_importar(p_token text, p_empresa uuid, p_tipo text, p_linhas jsonb,
  p_simular boolean default true, p_lote uuid default null, p_arquivo text default null)
returns jsonb
language plpgsql security definer set search_path to '' as $$
declare
  e public.empresas; r jsonb; v_lote uuid := p_lote;
  v_novos int := 0; v_atual int := 0; v_ign int := 0; v_erros jsonb := '[]'::jsonb; v_servicos_criados int := 0;
  v_cel text; v_nome text; v_email text; v_aniv date; v_desde date; v_obs text; c public.contas;
  s public.servicos_agenda; v_valor numeric; v_dur int; v_ini timestamptz; v_fim timestamptz; v_status text;
  v_prof uuid; v_prof_nome text; v_qtd_serv int; v_linha int;
begin
  perform interno.so_master(p_token);
  select * into e from public.empresas where id = p_empresa;
  if not found then return jsonb_build_object('ok', false, 'erro', 'Salão não encontrado.'); end if;
  if p_tipo not in ('clientes', 'servicos', 'agendamentos') then return jsonb_build_object('ok', false, 'erro', 'Tipo inválido.'); end if;
  if jsonb_typeof(p_linhas) <> 'array' or jsonb_array_length(p_linhas) > 500 then
    return jsonb_build_object('ok', false, 'erro', 'Envie no máximo 500 linhas por vez.');
  end if;
  perform set_config('app.empresa', e.id::text, true);

  begin -- tudo aqui dentro é desfeito no fim quando for simulação
    if v_lote is null then
      insert into public.importacoes (empresa_id, tipo, arquivo) values (e.id, p_tipo, left(p_arquivo, 120)) returning id into v_lote;
    elsif not exists (select 1 from public.importacoes where id = v_lote and empresa_id = e.id and tipo = p_tipo and desfeita_em is null) then
      return jsonb_build_object('ok', false, 'erro', 'Importação não encontrada.');
    end if;
    select count(*) into v_qtd_serv from public.servicos_agenda where empresa_id = e.id;

    for r in select * from jsonb_array_elements(p_linhas) loop
      v_linha := coalesce((r->>'linha')::int, 0);
      begin
        if p_tipo = 'clientes' then
          v_cel := interno.celular(r->>'celular');
          v_nome := left(btrim(regexp_replace(coalesce(r->>'nome', ''), '\s+', ' ', 'g')), 80);
          if v_cel is null then raise exception using errcode = 'P0001', message = 'Celular faltando ou inválido.'; end if;
          if char_length(v_nome) < 2 then v_nome := 'Cliente ' || right(v_cel, 4); end if;
          v_email := lower(nullif(btrim(r->>'email'), ''));
          if v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or exists (select 1 from public.contas where email = v_email) then v_email := null; end if;
          v_aniv := nullif(r->>'aniversario', '')::date;
          v_desde := nullif(r->>'cliente_desde', '')::date;
          v_obs := nullif(left(btrim(coalesce(r->>'observacoes', '')), 500), '');
          select * into c from public.contas where empresa_id = e.id and celular = v_cel and papel = 'cliente';
          if found then
            update public.contas set
              aniversario = coalesce(aniversario, v_aniv),
              email = coalesce(email, v_email),
              observacoes = coalesce(observacoes, v_obs),
              cliente_desde = least(coalesce(cliente_desde, v_desde), coalesce(v_desde, cliente_desde))
            where id = c.id;
            v_atual := v_atual + 1;
          elsif exists (select 1 from public.contas where empresa_id = e.id and celular = v_cel) then
            raise exception using errcode = 'P0001', message = 'Esse celular é de alguém da equipe.';
          else
            insert into public.contas (empresa_id, papel, nome, celular, email, aniversario, observacoes, cliente_desde, verificado, importacao_id)
            values (e.id, 'cliente', v_nome, v_cel, v_email, v_aniv, v_obs, coalesce(v_desde, interno.hoje()), true, v_lote);
            v_novos := v_novos + 1;
          end if;

        elsif p_tipo = 'servicos' then
          v_nome := left(btrim(coalesce(r->>'nome', '')), 60);
          if char_length(v_nome) < 2 then raise exception using errcode = 'P0001', message = 'Serviço sem nome.'; end if;
          v_valor := nullif((r->>'valor')::numeric, 0);
          v_dur := nullif((r->>'duracao_min')::int, 0);
          select * into s from public.servicos_agenda where empresa_id = e.id and interno.nome_chave(nome) = interno.nome_chave(v_nome) limit 1;
          if found then
            v_ign := v_ign + 1;
            if jsonb_array_length(v_erros) < 60 then v_erros := v_erros || jsonb_build_object('linha', v_linha, 'motivo', 'Já existe um serviço com esse nome.', 'tipo', 'aviso'); end if;
          else
            insert into public.servicos_agenda (empresa_id, codigo, nome, valor, duracao_min, categoria, descricao, ativo, visivel, ordem, importacao_id, atualizado_em)
            values (e.id, interno.importar_servico_codigo(e.id, v_nome), v_nome, v_valor, least(600, greatest(30, coalesce(v_dur, 60))),
                   nullif(left(btrim(coalesce(r->>'categoria', '')), 30), ''), nullif(left(btrim(coalesce(r->>'descricao', '')), 200), ''),
                   v_valor is not null, v_valor is not null,
                   coalesce((select max(ordem) from public.servicos_agenda where empresa_id = e.id), 0) + 1, v_lote, now());
            v_novos := v_novos + 1;
          end if;

        else -- agendamentos
          v_cel := interno.celular(r->>'celular');
          v_nome := left(btrim(regexp_replace(coalesce(r->>'cliente_nome', ''), '\s+', ' ', 'g')), 80);
          if v_cel is null then raise exception using errcode = 'P0001', message = 'Celular da cliente faltando ou inválido.'; end if;
          if char_length(v_nome) < 2 then
            select nome into v_nome from public.contas where empresa_id = e.id and celular = v_cel;
            v_nome := coalesce(v_nome, 'Cliente ' || right(v_cel, 4));
          end if;
          if nullif(r->>'data', '') is null or nullif(r->>'hora', '') is null then
            raise exception using errcode = 'P0001', message = 'Data ou hora faltando.';
          end if;
          v_ini := ((r->>'data') || ' ' || (r->>'hora'))::timestamp at time zone 'America/Fortaleza';
          if coalesce(btrim(r->>'servico'), '') = '' then raise exception using errcode = 'P0001', message = 'Serviço faltando.'; end if;
          s := interno.importar_servico(e.id, r->>'servico', v_lote, nullif((r->>'valor')::numeric, 0), nullif((r->>'duracao_min')::int, 0));
          v_dur := coalesce(nullif((r->>'duracao_min')::int, 0), s.duracao_min, 60);
          v_fim := case when nullif(r->>'fim', '') is not null
                        then ((r->>'data') || ' ' || (r->>'fim'))::timestamp at time zone 'America/Fortaleza'
                        else v_ini + make_interval(mins => v_dur) end;
          if v_fim <= v_ini then v_fim := v_ini + make_interval(mins => v_dur); end if;
          v_valor := coalesce(nullif((r->>'valor')::numeric, 0), s.valor, 0);
          v_status := case
            when interno.nome_chave(r->>'status') ~ '(cancel|desist|falt|nao compareceu|no show|noshow|excluid)' then 'cancelado'
            when v_ini < now() then 'concluido'
            else 'confirmado' end;
          v_prof := null; v_prof_nome := null;
          if coalesce(btrim(r->>'profissional'), '') <> '' then
            select q.id, q.nome into v_prof, v_prof_nome from public.equipe q
            where q.empresa_id = e.id and (interno.nome_chave(q.nome) = interno.nome_chave(r->>'profissional')
                   or split_part(interno.nome_chave(q.nome), ' ', 1) = split_part(interno.nome_chave(r->>'profissional'), ' ', 1))
            order by (interno.nome_chave(q.nome) = interno.nome_chave(r->>'profissional')) desc, q.ativo desc limit 1;
          end if;
          if exists (select 1 from public.agendamentos a where a.empresa_id = e.id and a.cliente_celular = v_cel and a.inicio = v_ini) then
            v_ign := v_ign + 1;
            if jsonb_array_length(v_erros) < 60 then v_erros := v_erros || jsonb_build_object('linha', v_linha, 'motivo', 'Esse horário já estava no app.', 'tipo', 'aviso'); end if;
          else
            insert into public.agendamentos (empresa_id, codigo, servico, servico_nome, cliente_nome, cliente_celular, inicio, fim,
              valor, sinal, status, criado_por, criado_em, profissional_id, profissional_nome, cancelado_em, cancelado_por, motivo_cancelamento, importacao_id)
            values (e.id, 'IM' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8)), s.codigo, s.nome, v_nome, v_cel, v_ini, v_fim,
              v_valor, 0, v_status, 'admin', least(now(), v_ini), v_prof, coalesce(v_prof_nome, nullif(left(btrim(r->>'profissional'), 80), '')),
              case when v_status = 'cancelado' then v_ini end, case when v_status = 'cancelado' then 'sistema' end,
              case when v_status = 'cancelado' then 'Importado do sistema antigo' end, v_lote);
            v_novos := v_novos + 1;
          end if;
        end if;
      exception
        when exclusion_violation then
          v_ign := v_ign + 1;
          if jsonb_array_length(v_erros) < 60 then v_erros := v_erros || jsonb_build_object('linha', v_linha, 'motivo', 'Horário já ocupado por outro atendimento da mesma profissional.'); end if;
        when invalid_datetime_format or datetime_field_overflow or invalid_text_representation then
          v_ign := v_ign + 1;
          if jsonb_array_length(v_erros) < 60 then v_erros := v_erros || jsonb_build_object('linha', v_linha, 'motivo', 'Data, hora ou número em formato que não entendi.'); end if;
        when others then
          v_ign := v_ign + 1;
          if jsonb_array_length(v_erros) < 60 then v_erros := v_erros || jsonb_build_object('linha', v_linha,
            'motivo', case when sqlstate = 'P0001' then sqlerrm else 'Não foi possível importar esta linha.' end); end if;
      end;
    end loop;

    select count(*) - v_qtd_serv into v_servicos_criados from public.servicos_agenda where empresa_id = e.id;
    if p_tipo = 'servicos' then v_servicos_criados := 0; end if;

    update public.importacoes set novos = novos + v_novos, atualizados = atualizados + v_atual, ignorados = ignorados + v_ign
    where id = v_lote;

    if p_simular then raise exception using errcode = 'TD001', message = 'simulacao'; end if;
  exception when sqlstate 'TD001' then
    v_lote := null; -- simulação: nada foi gravado
  end;

  return jsonb_build_object('ok', true, 'simulacao', p_simular, 'lote', v_lote,
    'novos', v_novos, 'atualizados', v_atual, 'ignorados', v_ign, 'servicos_criados', v_servicos_criados, 'erros', v_erros);
end;
$$;

create or replace function public.master_importacoes(p_token text, p_empresa uuid) returns jsonb
language plpgsql security definer set search_path to '' as $$
begin
  perform interno.so_master(p_token);
  return jsonb_build_object('ok', true,
    'equipe', coalesce((select jsonb_agg(nome order by ordem) from public.equipe where empresa_id = p_empresa and ativo), '[]'::jsonb),
    'servicos', (select count(*) from public.servicos_agenda where empresa_id = p_empresa),
    'clientes', (select count(*) from public.contas where empresa_id = p_empresa and papel = 'cliente'),
    'agendamentos', (select count(*) from public.agendamentos where empresa_id = p_empresa and not demo),
    'lotes', coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'tipo', i.tipo, 'arquivo', i.arquivo, 'novos', i.novos,
        'atualizados', i.atualizados, 'ignorados', i.ignorados, 'criado_em', i.criado_em, 'desfeita_em', i.desfeita_em) order by i.criado_em desc)
      from public.importacoes i where i.empresa_id = p_empresa), '[]'::jsonb));
end;
$$;

-- desfaz só o que a importação criou e ninguém mexeu depois
create or replace function public.master_importacao_desfazer(p_token text, p_lote uuid) returns jsonb
language plpgsql security definer set search_path to '' as $$
declare i public.importacoes; n_ag int := 0; n_cl int := 0; n_sv int := 0;
begin
  perform interno.so_master(p_token);
  select * into i from public.importacoes where id = p_lote for update;
  if not found or i.desfeita_em is not null then return jsonb_build_object('ok', false, 'erro', 'Importação não encontrada ou já desfeita.'); end if;
  perform set_config('app.empresa', i.empresa_id::text, true);
  delete from public.agendamentos where importacao_id = i.id and empresa_id = i.empresa_id;
  get diagnostics n_ag = row_count;
  delete from public.contas c where c.importacao_id = i.id and c.empresa_id = i.empresa_id and c.papel = 'cliente'
    and c.senha_hash is null and c.google_sub is null
    and not exists (select 1 from public.agendamentos a where a.empresa_id = c.empresa_id and a.cliente_celular = c.celular)
    and not exists (select 1 from public.sessoes s where s.conta_id = c.id);
  get diagnostics n_cl = row_count;
  delete from public.servicos_agenda sv where sv.importacao_id = i.id and sv.empresa_id = i.empresa_id
    and not exists (select 1 from public.agendamentos a where a.empresa_id = sv.empresa_id and a.servico = sv.codigo);
  get diagnostics n_sv = row_count;
  update public.importacoes set desfeita_em = now() where id = i.id;
  return jsonb_build_object('ok', true, 'agendamentos', n_ag, 'clientes', n_cl, 'servicos', n_sv);
end;
$$;

revoke all on function public.master_importar(text, uuid, text, jsonb, boolean, uuid, text), public.master_importacoes(text, uuid),
  public.master_importacao_desfazer(text, uuid) from public;
grant execute on function public.master_importar(text, uuid, text, jsonb, boolean, uuid, text), public.master_importacoes(text, uuid),
  public.master_importacao_desfazer(text, uuid) to anon, authenticated;
