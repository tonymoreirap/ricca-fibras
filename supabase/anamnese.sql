-- Ficha de anamnese e termo de consentimento.
-- A dona edita as perguntas e o termo; a cliente preenche e assina no app;
-- a dona vê a ficha na página da cliente. Recurso "anamnese" (liberado pelo Master).
-- A ficha guarda uma cópia do termo assinado, para valer mesmo que o texto mude depois.

create table if not exists interno.anamnese_modelos (
  empresa_id uuid primary key references public.empresas(id) on delete cascade,
  perguntas jsonb not null default '[]'::jsonb,
  termo text not null default '',
  versao integer not null default 1,
  atualizado_em timestamptz not null default now()
);
create table if not exists interno.anamnese_fichas (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid not null references public.empresas(id) on delete cascade,
  conta_id uuid not null references public.contas(id) on delete cascade,
  respostas jsonb not null default '{}'::jsonb,
  termo_versao integer,
  termo_texto text,
  assinatura text,
  assinada_em timestamptz,
  atualizado_em timestamptz not null default now(),
  unique (empresa_id, conta_id)
);
alter table interno.anamnese_modelos owner to app_dono;
alter table interno.anamnese_fichas owner to app_dono;

create or replace function interno.anamnese_padrao()
returns jsonb language sql immutable set search_path = '' as $$
  select jsonb_build_object(
    'perguntas', jsonb_build_array(
      jsonb_build_object('id', 'p1', 'tipo', 'sim_nao', 'texto', 'Tem alergia a esmalte, gel, acrílico, cola ou outro produto de unha?'),
      jsonb_build_object('id', 'p2', 'tipo', 'texto', 'texto', 'Se sim, a quê?'),
      jsonb_build_object('id', 'p3', 'tipo', 'sim_nao', 'texto', 'Tem fungo, micose, unha encravada ou ferida nas mãos ou nos pés?'),
      jsonb_build_object('id', 'p4', 'tipo', 'sim_nao', 'texto', 'Está grávida ou amamentando?'),
      jsonb_build_object('id', 'p5', 'tipo', 'sim_nao', 'texto', 'Tem diabetes ou problema de circulação?'),
      jsonb_build_object('id', 'p6', 'tipo', 'texto', 'texto', 'Usa algum medicamento contínuo? Qual?'),
      jsonb_build_object('id', 'p7', 'tipo', 'sim_nao', 'texto', 'Costuma roer as unhas ou tem unha fraca e quebradiça?'),
      jsonb_build_object('id', 'p8', 'tipo', 'texto', 'texto', 'Algo mais que a profissional precise saber?')),
    'termo', 'Declaro que as informações da minha ficha são verdadeiras e que avisei sobre qualquer alergia ou condição de saúde. Autorizo a realização dos procedimentos que eu escolher, estou ciente dos cuidados que devo ter depois deles e de que a omissão de informações é de minha responsabilidade.');
$$;

-- modelo do salão (o padrão, se a dona ainda não editou)
create or replace function interno.anamnese_modelo(p_emp uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select jsonb_build_object('perguntas', m.perguntas, 'termo', m.termo, 'versao', m.versao)
       from interno.anamnese_modelos m where m.empresa_id = p_emp),
    interno.anamnese_padrao() || jsonb_build_object('versao', 0));
$$;

create or replace function public.admin_anamnese(p_token text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform interno.conta_da_sessao(p_token, array['admin', 'master']);
  perform interno.exigir_recurso('anamnese');
  return jsonb_build_object('ok', true, 'modelo', interno.anamnese_modelo(interno.empresa_atual()));
end;
$$;

create or replace function public.admin_anamnese_salvar(p_token text, p jsonb)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare v_emp uuid := interno.empresa_atual(); v_perg jsonb; v_termo text := btrim(coalesce(p->>'termo', ''));
  v_atual jsonb;
begin
  perform interno.conta_da_sessao(p_token, array['admin', 'master']);
  perform interno.exigir_recurso('anamnese');
  if jsonb_typeof(p->'perguntas') <> 'array' or jsonb_array_length(p->'perguntas') > 30 then
    return jsonb_build_object('ok', false, 'erro', 'Use até 30 perguntas.');
  end if;
  if char_length(v_termo) > 4000 then return jsonb_build_object('ok', false, 'erro', 'O termo está muito longo.'); end if;
  select coalesce(jsonb_agg(jsonb_build_object('id', 'p' || t.n, 'tipo', case when t.q->>'tipo' = 'sim_nao' then 'sim_nao' else 'texto' end,
           'texto', left(btrim(t.q->>'texto'), 200)) order by t.n), '[]'::jsonb)
    into v_perg
    from jsonb_array_elements(p->'perguntas') with ordinality t(q, n)
   where char_length(btrim(coalesce(t.q->>'texto', ''))) > 0;
  v_atual := interno.anamnese_modelo(v_emp);
  insert into interno.anamnese_modelos (empresa_id, perguntas, termo, versao)
    values (v_emp, v_perg, v_termo, coalesce((v_atual->>'versao')::int, 0) + 1)
  on conflict (empresa_id) do update
    set perguntas = excluded.perguntas, termo = excluded.termo,
        versao = interno.anamnese_modelos.versao + 1, atualizado_em = now();
  return jsonb_build_object('ok', true);
end;
$$;

-- a cliente vê o modelo e a ficha dela
create or replace function public.cliente_anamnese(p_token text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v public.contas; v_emp uuid := interno.empresa_atual(); f interno.anamnese_fichas; m jsonb;
begin
  v := interno.conta_da_sessao(p_token, array['cliente']);
  if not interno.tem_recurso('anamnese') then return jsonb_build_object('ok', true, 'ativo', false); end if;
  m := interno.anamnese_modelo(v_emp);
  select * into f from interno.anamnese_fichas where empresa_id = v_emp and conta_id = v.id;
  return jsonb_build_object('ok', true, 'ativo', true, 'modelo', m,
    'ficha', case when f.id is null then null else jsonb_build_object('respostas', f.respostas, 'assinatura', f.assinatura,
       'assinada_em', f.assinada_em, 'atualizada', coalesce(f.termo_versao, -1) = (m->>'versao')::int) end);
end;
$$;

create or replace function public.cliente_anamnese_salvar(p_token text, p jsonb)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare v public.contas; v_emp uuid := interno.empresa_atual(); m jsonb; v_resp jsonb := '{}'::jsonb; q jsonb; v_ass text := btrim(coalesce(p->>'assinatura', ''));
  v_val text;
begin
  v := interno.conta_da_sessao(p_token, array['cliente']);
  perform interno.exigir_recurso('anamnese');
  m := interno.anamnese_modelo(v_emp);
  if not coalesce((p->>'aceite')::boolean, false) then
    return jsonb_build_object('ok', false, 'erro', 'Marque que leu e concorda com o termo.');
  end if;
  if char_length(v_ass) < 3 then
    return jsonb_build_object('ok', false, 'erro', 'Digite seu nome completo para assinar.');
  end if;
  for q in select * from jsonb_array_elements(m->'perguntas') loop
    v_val := left(btrim(coalesce(p->'respostas'->>(q->>'id'), '')), 500);
    if q->>'tipo' = 'sim_nao' then
      if v_val not in ('sim', 'nao') then
        return jsonb_build_object('ok', false, 'erro', 'Responda sim ou não em: ' || (q->>'texto'));
      end if;
    end if;
    v_resp := v_resp || jsonb_build_object(q->>'id', v_val);
  end loop;
  insert into interno.anamnese_fichas (empresa_id, conta_id, respostas, termo_versao, termo_texto, assinatura, assinada_em)
    values (v_emp, v.id, v_resp, (m->>'versao')::int, m->>'termo', left(v_ass, 120), now())
  on conflict (empresa_id, conta_id) do update
    set respostas = excluded.respostas, termo_versao = excluded.termo_versao, termo_texto = excluded.termo_texto,
        assinatura = excluded.assinatura, assinada_em = excluded.assinada_em, atualizado_em = now();
  return jsonb_build_object('ok', true);
end;
$$;

-- a dona vê a ficha de uma cliente
create or replace function public.admin_ficha_cliente(p_token text, p_celular text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_emp uuid := interno.empresa_atual(); c public.contas; f interno.anamnese_fichas; m jsonb;
begin
  perform interno.conta_da_sessao(p_token, array['admin', 'master']);
  if not interno.tem_recurso('anamnese') then return jsonb_build_object('ok', true, 'ativo', false); end if;
  select * into c from public.contas where papel = 'cliente' and celular = interno.celular(p_celular) and empresa_id = v_emp;
  if not found then return jsonb_build_object('ok', true, 'ativo', true, 'ficha', null, 'modelo', interno.anamnese_modelo(v_emp)); end if;
  select * into f from interno.anamnese_fichas where empresa_id = v_emp and conta_id = c.id;
  m := interno.anamnese_modelo(v_emp);
  return jsonb_build_object('ok', true, 'ativo', true,
    'modelo', jsonb_build_object('perguntas', m->'perguntas'),
    'ficha', case when f.id is null then null else jsonb_build_object('respostas', f.respostas, 'assinatura', f.assinatura,
       'assinada_em', f.assinada_em, 'termo', f.termo_texto) end);
end;
$$;

revoke all on function public.admin_anamnese(text), public.admin_anamnese_salvar(text, jsonb), public.cliente_anamnese(text),
  public.cliente_anamnese_salvar(text, jsonb), public.admin_ficha_cliente(text, text) from public;
grant execute on function public.admin_anamnese(text), public.admin_anamnese_salvar(text, jsonb), public.cliente_anamnese(text),
  public.cliente_anamnese_salvar(text, jsonb), public.admin_ficha_cliente(text, text) to anon, authenticated, app_dono;
alter function interno.anamnese_padrao() owner to app_dono;
alter function interno.anamnese_modelo(uuid) owner to app_dono;
alter function public.admin_anamnese(text) owner to app_dono;
alter function public.admin_anamnese_salvar(text, jsonb) owner to app_dono;
alter function public.cliente_anamnese(text) owner to app_dono;
alter function public.cliente_anamnese_salvar(text, jsonb) owner to app_dono;
alter function public.admin_ficha_cliente(text, text) owner to app_dono;
grant execute on function interno.anamnese_modelo(uuid), interno.anamnese_padrao() to app_dono;

-- liberação: o Master pode ligar para todos; Rica Fibras já recebe como cortesia
create or replace function public.master_liberacao_salvar(p_token text, p_recurso text, p_todos boolean)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
begin
  perform interno.so_master(p_token);
  if p_recurso not in ('pagamento_online', 'anamnese') then
    return jsonb_build_object('ok', false, 'erro', 'Recurso desconhecido.');
  end if;
  insert into interno.liberacoes (recurso, todos) values (p_recurso, coalesce(p_todos, false))
    on conflict (recurso) do update set todos = excluded.todos, atualizado_em = now();
  return jsonb_build_object('ok', true);
end;
$$;

create or replace function public.master_liberacoes(p_token text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform interno.so_master(p_token);
  return jsonb_build_object('ok', true, 'liberacoes', jsonb_build_object(
    'pagamento_online', coalesce((select todos from interno.liberacoes where recurso = 'pagamento_online'), false),
    'anamnese', coalesce((select todos from interno.liberacoes where recurso = 'anamnese'), false)));
end;
$$;

do $$
declare d text;
begin
  d := pg_get_functiondef('public.master_empresa_plano'::regproc);
  if position($x$'pagamento_online');$x$ in d) = 0 then raise exception 'lista de cortesias não encontrada'; end if;
  d := replace(d, $x$'pagamento_online');$x$, $x$'pagamento_online', 'anamnese');$x$);
  execute d;
end $$;

update public.empresas set cortesias = array(select distinct x from unnest(cortesias || array['anamnese']) x)
 where id = '286aacd2-f190-4d9d-91f4-491b58ba7dc3';
