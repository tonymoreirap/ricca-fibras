-- Chave de API opcional da InfinitePay: com ela o checkout não pede endereço de entrega,
-- o link vale para um único pagamento e já vem com nome e telefone da cliente.
-- A chave é um segredo: fica em tabela do schema interno e nunca volta para o app.

create table if not exists interno.ip_chaves (
  empresa_id uuid primary key references public.empresas (id) on delete cascade,
  chave text not null,
  criado_em timestamptz not null default now()
);
alter table interno.ip_chaves owner to app_dono;

drop function if exists interno.ip_chamar(text, jsonb);
create or replace function interno.ip_chamar(p_caminho text, p_corpo jsonb, p_chave text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare r extensions.http_response;
begin
  perform extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS', '8000');
  r := extensions.http((
    'POST', 'https://api.checkout.infinitepay.io' || p_caminho,
    case when p_chave is null then array[]::extensions.http_header[] else array[extensions.http_header('X-Api-Key', p_chave)] end,
    'application/json', p_corpo::text)::extensions.http_request);
  return jsonb_build_object('status', r.status,
    'corpo', case when r.content ~ '^\s*[\{\[]' then r.content::jsonb else jsonb_build_object('texto', left(r.content, 300)) end);
exception when others then
  return jsonb_build_object('status', 0, 'corpo', jsonb_build_object('erro', left(sqlerrm, 200)));
end;
$$;
alter function interno.ip_chamar(text, jsonb, text) owner to app_dono;

-- opções do link quando há chave
create or replace function interno.ip_opcoes(p_empresa uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select case when exists (select 1 from interno.ip_chaves where empresa_id = p_empresa)
              then jsonb_build_object('options', jsonb_build_object('require_delivery_address', false, 'single_payment', true))
              else '{}'::jsonb end;
$$;
alter function interno.ip_opcoes(uuid) owner to app_dono;

create or replace function public.admin_recebimentos(p_token text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare e public.empresas;
begin
  perform interno.conta_da_sessao(p_token, array['admin', 'master']);
  select * into e from public.empresas where id = interno.empresa_atual();
  if not found then return jsonb_build_object('ok', false, 'erro', 'Empresa não encontrada.'); end if;
  return jsonb_build_object('ok', true, 'tem_chave', exists (select 1 from interno.ip_chaves where empresa_id = e.id),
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

create or replace function public.infinitepay_link(p_codigo text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare a public.agendamentos; e public.empresas; v_handle text; r jsonb; v_url text; v_host text; v_chave text;
  v_tel text; v_cliente jsonb := '{}'::jsonb;
begin
  select * into a from public.agendamentos where codigo = upper(btrim(p_codigo)) and not demo;
  if not found or a.status <> 'aguardando_sinal' or coalesce(a.sinal, 0) < 1 then
    return jsonb_build_object('ok', false, 'erro', 'Este horário não está aguardando sinal.');
  end if;
  if a.pagamento_link is not null then return jsonb_build_object('ok', true, 'url', a.pagamento_link); end if;
  v_handle := interno.ip_handle(a.empresa_id);
  if v_handle is null then return jsonb_build_object('ok', false, 'erro', 'Pagamento online indisponível. Fale com o salão.'); end if;
  select * into e from public.empresas where id = a.empresa_id;
  select chave into v_chave from interno.ip_chaves where empresa_id = a.empresa_id;
  v_host := coalesce(e.dominio, e.slug || '.tonsdellas.com.br');
  v_tel := regexp_replace(coalesce(a.cliente_celular, ''), '\D', '', 'g');
  if v_tel !~ '^55' then v_tel := '55' || v_tel; end if;
  v_cliente := jsonb_build_object('name', left(btrim(a.cliente_nome), 80));
  if v_tel ~ '^55[0-9]{10,11}$' then v_cliente := v_cliente || jsonb_build_object('phone_number', '+' || v_tel); end if;
  r := interno.ip_chamar('/links', jsonb_build_object(
         'handle', v_handle, 'order_nsu', a.codigo, 'customer', v_cliente,
         'items', jsonb_build_array(jsonb_build_object('quantity', 1, 'price', round(a.sinal * 100)::int, 'description', left('Sinal · ' || a.servico_nome, 80))),
         'redirect_url', 'https://' || v_host || '/recibo/' || a.codigo,
         'webhook_url', 'https://tonsdellas.com.br/api/infinitepay/webhook') || interno.ip_opcoes(a.empresa_id), v_chave);
  v_url := interno.ip_url(r->'corpo');
  if (r->>'status')::int not between 200 and 299 or v_url is null then
    return jsonb_build_object('ok', false, 'erro', 'Não foi possível abrir o pagamento agora. Tente de novo ou fale com o salão.');
  end if;
  update public.agendamentos set pagamento_link = v_url where id = a.id;
  return jsonb_build_object('ok', true, 'url', v_url);
end;
$$;

revoke all on function public.admin_recebimentos(text), public.admin_recebimentos_salvar(text, jsonb), public.infinitepay_link(text) from public;
grant execute on function public.admin_recebimentos(text), public.admin_recebimentos_salvar(text, jsonb), public.infinitepay_link(text) to anon, authenticated, app_dono;
