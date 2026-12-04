-- Sinal pelo InfinitePay (Checkout Integrado): link de pagamento por agendamento e
-- confirmação automática. O aviso de pagamento nunca é aceito sozinho: o banco pergunta
-- à InfinitePay (payment_check) se o pagamento aconteceu antes de confirmar o horário.

alter table public.agendamentos
  add column if not exists pagamento_link text,
  add column if not exists pagamento_nsu text;

-- chama a API da InfinitePay; devolve {status, corpo}
create or replace function interno.ip_chamar(p_caminho text, p_corpo jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare r extensions.http_response;
begin
  perform extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS', '8000');
  r := extensions.http_post('https://api.checkout.infinitepay.io' || p_caminho, p_corpo::text, 'application/json');
  return jsonb_build_object('status', r.status,
    'corpo', case when r.content ~ '^\s*[\{\[]' then r.content::jsonb else jsonb_build_object('texto', left(r.content, 300)) end);
exception when others then
  return jsonb_build_object('status', 0, 'corpo', jsonb_build_object('erro', left(sqlerrm, 200)));
end;
$$;

-- primeiro link https que aparecer na resposta
create or replace function interno.ip_url(j jsonb)
returns text language sql immutable set search_path = '' as $$
  select coalesce(
    (select v from jsonb_each_text(j) e(k, v) where k in ('url', 'link', 'checkout_url', 'checkout_link', 'payment_url') and v like 'https://%' limit 1),
    (select v from jsonb_each_text(j) e(k, v) where v like 'https://%' limit 1),
    (select v from jsonb_each_text(coalesce(j->'data', '{}'::jsonb)) e(k, v) where v like 'https://%' limit 1));
$$;

create or replace function interno.ip_handle(p_empresa uuid)
returns text language sql stable security definer set search_path = '' as $$
  select nullif(e.config->'recebimentos'->>'infinitepay_handle', '')
    from public.empresas e
   where e.id = p_empresa and e.config->'recebimentos'->>'sinal' = 'infinitepay';
$$;

-- salvar escolhas de recebimento (agora também InfinitePay)
create or replace function public.admin_recebimentos(p_token text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare e public.empresas;
begin
  perform interno.conta_da_sessao(p_token, array['admin', 'master']);
  select * into e from public.empresas where id = interno.empresa_atual();
  if not found then return jsonb_build_object('ok', false, 'erro', 'Empresa não encontrada.'); end if;
  return jsonb_build_object('ok', true, 'recebimentos',
    jsonb_build_object('sinal', 'manual', 'formas', jsonb_build_array('dinheiro', 'pix', 'credito', 'debito'), 'maquininha', '', 'infinitepay_handle', '')
    || coalesce(e.config->'recebimentos', '{}'::jsonb));
end;
$$;

create or replace function public.admin_recebimentos_salvar(p_token text, p jsonb)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare e public.empresas; v_formas jsonb; v_sinal text := coalesce(p->>'sinal', 'manual');
  v_handle text := regexp_replace(btrim(coalesce(p->>'infinitepay_handle', '')), '^\$', '');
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

-- teste da conexão: cria um link real de R$ 1,00 (a InfinitePay não tem ambiente de teste)
create or replace function public.admin_infinitepay_testar(p_token text, p_handle text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare v_handle text := regexp_replace(btrim(coalesce(p_handle, '')), '^\$', ''); r jsonb; v_url text;
begin
  perform interno.conta_da_sessao(p_token, array['admin', 'master']);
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

-- link de pagamento do sinal de um agendamento (reaproveita o mesmo link)
create or replace function public.infinitepay_link(p_codigo text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare a public.agendamentos; e public.empresas; v_handle text; r jsonb; v_url text; v_host text;
begin
  select * into a from public.agendamentos where codigo = upper(btrim(p_codigo)) and not demo;
  if not found or a.status <> 'aguardando_sinal' or coalesce(a.sinal, 0) < 1 then
    return jsonb_build_object('ok', false, 'erro', 'Este horário não está aguardando sinal.');
  end if;
  if a.pagamento_link is not null then return jsonb_build_object('ok', true, 'url', a.pagamento_link); end if;
  v_handle := interno.ip_handle(a.empresa_id);
  if v_handle is null then return jsonb_build_object('ok', false, 'erro', 'Pagamento online indisponível. Fale com o salão.'); end if;
  select * into e from public.empresas where id = a.empresa_id;
  v_host := coalesce(e.dominio, e.slug || '.tonsdellas.com.br');
  r := interno.ip_chamar('/links', jsonb_build_object(
         'handle', v_handle, 'order_nsu', a.codigo,
         'items', jsonb_build_array(jsonb_build_object('quantity', 1, 'price', round(a.sinal * 100)::int, 'description', left('Sinal · ' || a.servico_nome, 80))),
         'redirect_url', 'https://' || v_host || '/recibo/' || a.codigo,
         'webhook_url', 'https://tonsdellas.com.br/api/infinitepay/webhook'));
  v_url := interno.ip_url(r->'corpo');
  if (r->>'status')::int not between 200 and 299 or v_url is null then
    return jsonb_build_object('ok', false, 'erro', 'Não foi possível abrir o pagamento agora. Tente de novo ou fale com o salão.');
  end if;
  update public.agendamentos set pagamento_link = v_url where id = a.id;
  return jsonb_build_object('ok', true, 'url', v_url);
end;
$$;

-- confirma o sinal depois de perguntar à InfinitePay se o pagamento aconteceu
create or replace function public.infinitepay_receber(p_codigo text, p_transaction_nsu text, p_slug text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare a public.agendamentos; v_handle text; r jsonb; j jsonb;
begin
  if coalesce(p_transaction_nsu, '') !~ '^[A-Za-z0-9._-]{4,120}$' or coalesce(p_slug, '') !~ '^[A-Za-z0-9._-]{2,120}$' then
    return jsonb_build_object('ok', false, 'estado', 'invalido');
  end if;
  select * into a from public.agendamentos where codigo = upper(btrim(p_codigo)) and not demo;
  if not found then return jsonb_build_object('ok', false, 'estado', 'invalido'); end if;
  if a.status in ('confirmado', 'concluido') and a.pagamento_nsu is not null then
    return jsonb_build_object('ok', true, 'estado', 'ja_confirmado');
  end if;
  v_handle := interno.ip_handle(a.empresa_id);
  if v_handle is null then return jsonb_build_object('ok', false, 'estado', 'invalido'); end if;

  r := interno.ip_chamar('/payment_check', jsonb_build_object('handle', v_handle, 'order_nsu', a.codigo,
         'transaction_nsu', p_transaction_nsu, 'slug', p_slug));
  j := r->'corpo';
  if (r->>'status')::int not between 200 and 299 then return jsonb_build_object('ok', false, 'estado', 'erro'); end if;
  if coalesce((j->>'success')::boolean, false) is not true or coalesce((j->>'paid')::boolean, false) is not true
     or coalesce((j->>'paid_amount')::numeric, 0) < round(a.sinal * 100) then
    return jsonb_build_object('ok', true, 'estado', 'nao_pago');
  end if;

  perform set_config('app.empresa', a.empresa_id::text, true);
  if a.status = 'aguardando_sinal' then
    begin
      update public.agendamentos set status = 'confirmado', pagamento_nsu = p_transaction_nsu, atualizado_em = now() where id = a.id;
    exception when exclusion_violation then
      perform interno.enviar_push('Pagamento sem horário livre', split_part(a.cliente_nome, ' ', 1) || ' pagou o sinal, mas o horário foi ocupado. Reagende ou devolva.', '/admin', 'sinal-' || a.codigo);
      return jsonb_build_object('ok', true, 'estado', 'sem_horario');
    end;
    update public.contas set verificado = true
     where papel = 'cliente' and celular = a.cliente_celular and not precisa_confirmar;
    perform interno.enviar_push('Sinal pago pelo app', split_part(a.cliente_nome, ' ', 1) || ' · ' || a.servico_nome || ' às '
      || to_char(a.inicio at time zone 'America/Fortaleza', 'HH24"h"MI') || ' · horário confirmado', '/admin', 'sinal-' || a.codigo);
    return jsonb_build_object('ok', true, 'estado', 'confirmado');
  end if;
  -- pago depois de cancelar/expirar: avisa o salão para decidir
  perform interno.enviar_push('Pagamento em horário cancelado', split_part(a.cliente_nome, ' ', 1) || ' pagou o sinal de um horário que já estava cancelado.', '/admin', 'sinal-' || a.codigo);
  return jsonb_build_object('ok', true, 'estado', 'ignorado');
end;
$$;

revoke all on function public.admin_infinitepay_testar(text, text), public.infinitepay_link(text), public.infinitepay_receber(text, text, text),
  public.admin_recebimentos(text), public.admin_recebimentos_salvar(text, jsonb) from public;
grant execute on function public.admin_infinitepay_testar(text, text), public.infinitepay_link(text), public.infinitepay_receber(text, text, text),
  public.admin_recebimentos(text), public.admin_recebimentos_salvar(text, jsonb) to anon, authenticated, app_dono;
alter function interno.ip_chamar(text, jsonb) owner to app_dono;
alter function interno.ip_url(jsonb) owner to app_dono;
alter function interno.ip_handle(uuid) owner to app_dono;
alter function public.admin_infinitepay_testar(text, text) owner to app_dono;
alter function public.infinitepay_link(text) owner to app_dono;
alter function public.infinitepay_receber(text, text, text) owner to app_dono;
