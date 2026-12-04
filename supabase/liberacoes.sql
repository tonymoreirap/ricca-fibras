-- Liberação de recursos em teste: o administrador libera salão por salão (cortesia)
-- ou para todos os salões de uma vez. Primeiro recurso: pagamento online do sinal.

create table if not exists interno.liberacoes (
  recurso text primary key,
  todos boolean not null default false,
  atualizado_em timestamptz not null default now()
);
alter table interno.liberacoes owner to app_dono;

-- recursos que valem hoje: plano + teste + cortesias + liberados para todos
create or replace function interno.recursos_empresa(p_emp uuid)
returns text[] language sql stable security definer set search_path = '' as $$
  select coalesce(array(select distinct x from unnest(
           pl.recursos
           || case when e.situacao = 'teste' and coalesce(e.teste_ate, interno.hoje()) >= interno.hoje()
                   then (select recursos from public.planos where codigo = 'profissional') else '{}'::text[] end
           || e.cortesias
           || coalesce((select array_agg(l.recurso) from interno.liberacoes l where l.todos), '{}'::text[])) x order by x), '{}')
  from public.empresas e join public.planos pl on pl.codigo = e.plano
  where e.id = p_emp;
$$;

create or replace function public.master_liberacoes(p_token text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform interno.so_master(p_token);
  return jsonb_build_object('ok', true, 'liberacoes',
    jsonb_build_object('pagamento_online', coalesce((select todos from interno.liberacoes where recurso = 'pagamento_online'), false)));
end;
$$;

create or replace function public.master_liberacao_salvar(p_token text, p_recurso text, p_todos boolean)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
begin
  perform interno.so_master(p_token);
  if p_recurso not in ('pagamento_online') then
    return jsonb_build_object('ok', false, 'erro', 'Recurso desconhecido.');
  end if;
  insert into interno.liberacoes (recurso, todos) values (p_recurso, coalesce(p_todos, false))
    on conflict (recurso) do update set todos = excluded.todos, atualizado_em = now();
  return jsonb_build_object('ok', true);
end;
$$;

-- o link e a confirmação do InfinitePay só valem para salão liberado
create or replace function interno.ip_handle(p_empresa uuid)
returns text language sql stable security definer set search_path = '' as $$
  select nullif(e.config->'recebimentos'->>'infinitepay_handle', '')
    from public.empresas e
   where e.id = p_empresa and e.config->'recebimentos'->>'sinal' = 'infinitepay'
     and 'pagamento_online' = any(interno.recursos_empresa(p_empresa));
$$;

-- admin só escolhe/testa InfinitePay se o recurso estiver liberado para o salão
create or replace function public.admin_infinitepay_testar(p_token text, p_handle text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare v_handle text := regexp_replace(btrim(coalesce(p_handle, '')), '^\$', ''); r jsonb; v_url text;
begin
  perform interno.conta_da_sessao(p_token, array['admin', 'master']);
  if not interno.tem_recurso('pagamento_online') then
    return jsonb_build_object('ok', false, 'erro', 'O pagamento online ainda não foi liberado para o seu salão.');
  end if;
  if v_handle !~ '^[A-Za-z0-9_.-]{2,40}$' then
    return jsonb_build_object('ok', false, 'erro', 'Informe a sua InfiniteTag (sem o $).');
  end if;
  r := interno.ip_chamar('/links', jsonb_build_object('handle', v_handle, 'order_nsu', 'teste-' || substr(md5(random()::text), 1, 10),
         'items', jsonb_build_array(jsonb_build_object('quantity', 1, 'price', 100, 'description', 'Teste de conexão'))));
  v_url := interno.ip_url(r->'corpo');
  if (r->>'status')::int between 200 and 299 and v_url is not null then
    return jsonb_build_object('ok', true, 'url', v_url);
  end if;
  return jsonb_build_object('ok', false, 'erro',
    case when r->'corpo'->>'error' = 'external_checkout_not_enabled' or r->'corpo'->>'code' = 'external_checkout_not_enabled'
         then 'Ligue “Habilitar checkout integrado” nas Configurações do Checkout da InfinitePay.'
         else 'Não consegui criar o link. Confira a InfiniteTag e se o checkout integrado está ligado.' end);
end;
$$;

-- repete as funções já existentes com a trava de liberação
create or replace function public.admin_recebimentos(p_token text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare e public.empresas;
begin
  perform interno.conta_da_sessao(p_token, array['admin', 'master']);
  select * into e from public.empresas where id = interno.empresa_atual();
  if not found then return jsonb_build_object('ok', false, 'erro', 'Empresa não encontrada.'); end if;
  return jsonb_build_object('ok', true, 'pagamento_online', interno.tem_recurso('pagamento_online'), 'tem_chave', exists (select 1 from interno.ip_chaves where empresa_id = e.id),
    'recebimentos',
    jsonb_build_object('sinal', 'manual', 'formas', jsonb_build_array('dinheiro', 'pix', 'credito', 'debito'), 'maquininha', '', 'infinitepay_handle', '')
    || coalesce(e.config->'recebimentos', '{}'::jsonb));
end;
$$;

create or replace function public.admin_recebimentos_salvar(p_token text, p jsonb)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare e public.empresas; v_formas jsonb; v_sinal text := coalesce(p->>'sinal', 'manual');
  v_handle text := regexp_replace(btrim(coalesce(p->>'infinitepay_handle', '')), '^\$', '');
  v_chave text := btrim(coalesce(p->>'infinitepay_chave', '')); r jsonb;
begin
  perform interno.conta_da_sessao(p_token, array['admin', 'master']);
  select * into e from public.empresas where id = interno.empresa_atual();
  if not found then return jsonb_build_object('ok', false, 'erro', 'Empresa não encontrada.'); end if;
  if v_sinal not in ('manual', 'infinitepay') then
    return jsonb_build_object('ok', false, 'erro', 'Essa forma de receber o sinal ainda não está disponível.');
  end if;
  if v_sinal = 'infinitepay' and not interno.tem_recurso('pagamento_online') then
    return jsonb_build_object('ok', false, 'erro', 'O pagamento online ainda não foi liberado para o seu salão.');
  end if;
  if v_sinal = 'infinitepay' and v_handle !~ '^[A-Za-z0-9_.-]{2,40}$' then
    return jsonb_build_object('ok', false, 'erro', 'Informe a sua InfiniteTag da InfinitePay (sem o $).');
  end if;
  if v_chave <> '' then
    if v_chave !~ '^inchk_[A-Za-z0-9_-]{10,200}$' then
      return jsonb_build_object('ok', false, 'erro', 'A chave de API deve começar com inchk_. Confira se copiou inteira.');
    end if;
    -- confere a chave criando um link de R$ 1,00 que ninguém precisa pagar
    r := interno.ip_chamar('/links', jsonb_build_object('handle', v_handle, 'order_nsu', 'teste-' || substr(md5(random()::text), 1, 10),
           'items', jsonb_build_array(jsonb_build_object('quantity', 1, 'price', 100, 'description', 'Teste da chave'))), v_chave);
    if (r->>'status')::int not between 200 and 299 then
      return jsonb_build_object('ok', false, 'erro', 'A InfinitePay não aceitou essa chave. Confira se é da mesma conta da InfiniteTag.');
    end if;
    insert into interno.ip_chaves (empresa_id, chave) values (e.id, v_chave)
      on conflict (empresa_id) do update set chave = excluded.chave, criado_em = now();
  elsif coalesce((p->>'remover_chave')::boolean, false) then
    delete from interno.ip_chaves where empresa_id = e.id;
  end if;
  select coalesce(jsonb_agg(f), '[]'::jsonb) into v_formas
    from (select distinct f from jsonb_array_elements_text(coalesce(p->'formas', '[]'::jsonb)) f
          where f in ('dinheiro', 'pix', 'credito', 'debito', 'outra')) x;
  update public.empresas set config = config || jsonb_build_object('recebimentos',
      jsonb_build_object('sinal', v_sinal, 'formas', v_formas, 'maquininha', left(btrim(coalesce(p->>'maquininha', '')), 40),
                         'infinitepay_handle', case when v_handle ~ '^[A-Za-z0-9_.-]{2,40}$' then v_handle else '' end)),
    atualizado_em = now()
  where id = e.id;
  return jsonb_build_object('ok', true);
end;
$$;

revoke all on function public.master_liberacoes(text), public.master_liberacao_salvar(text, text, boolean) from public;
grant execute on function public.master_liberacoes(text), public.master_liberacao_salvar(text, text, boolean) to anon, authenticated, app_dono;
alter function public.master_liberacoes(text) owner to app_dono;
alter function public.master_liberacao_salvar(text, text, boolean) owner to app_dono;

-- o salvar do Master só aceitava cortesias da lista antiga: inclui pagamento_online
do $$
declare d text;
begin
  d := pg_get_functiondef('public.master_empresa_plano'::regproc);
  if position($x$'sem_assinatura');$x$ in d) = 0 then raise exception 'lista de cortesias não encontrada'; end if;
  d := replace(d, $x$'sem_assinatura');$x$, $x$'sem_assinatura', 'pagamento_online');$x$);
  execute d;
end $$;

-- Rica Fibras (já testada) continua com o pagamento online
update public.empresas set cortesias = array(select distinct x from unnest(cortesias || array['pagamento_online']) x)
 where id = '286aacd2-f190-4d9d-91f4-491b58ba7dc3';
