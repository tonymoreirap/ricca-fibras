-- Avisos no celular da cliente: inscrição própria e lembrete 1 dia antes do horário.
-- Só o salão com o recurso "push" (plano Profissional ou maior) envia.

create or replace function public.cliente_push_salvar(p_token text, p_inscricao jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v public.contas; v_end text := p_inscricao->>'endpoint';
begin
  perform interno.exigir_recurso('push');
  v := interno.conta_da_sessao(p_token, array['cliente']);
  if v_end is null or v_end !~ '^https://' or p_inscricao->'keys'->>'p256dh' is null then
    return jsonb_build_object('ok', false, 'erro', 'Inscrição inválida.');
  end if;
  insert into public.push_inscricoes (endpoint, conta_id, dados) values (v_end, v.id, p_inscricao)
  on conflict (endpoint) do update set conta_id = excluded.conta_id, dados = excluded.dados;
  return jsonb_build_object('ok', true);
end;
$$;

create or replace function public.cliente_push_remover(p_token text, p_endpoint text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v public.contas;
begin
  v := interno.conta_da_sessao(p_token, array['cliente']);
  delete from public.push_inscricoes where endpoint = p_endpoint and conta_id = v.id;
  return jsonb_build_object('ok', true);
end;
$$;

-- Aviso para uma conta específica pode ir para qualquer papel; sem conta, só equipe (como antes).
create or replace function interno.enviar_push(p_titulo text, p_corpo text, p_url text default '/admin', p_tag text default null, p_conta uuid default null)
returns void language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_emp uuid := interno.empresa_atual();
begin
  if not interno.tem_recurso('push') then return; end if;
  if v_emp is null then return; end if;
  if not exists (select 1 from public.push_inscricoes i join public.contas c on c.id = i.conta_id
                 where i.empresa_id = v_emp
                   and ((p_conta is null and c.papel in ('admin', 'master')) or (p_conta is not null and i.conta_id = p_conta))) then
    return;
  end if;
  insert into interno.push_envios (titulo, corpo, url, tag, conta_id, empresa_id)
  values (p_titulo, p_corpo, coalesce(p_url, '/admin'), p_tag, p_conta, v_emp) returning id into v_id;
  perform net.http_post(
    url := 'https://tonsdellas.com.br/api/avisos',
    body := jsonb_build_object('id', v_id),
    headers := '{"Content-Type": "application/json"}'::jsonb,
    timeout_milliseconds := 10000);
end;
$$;

create or replace function public.push_pegar(p_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare e interno.push_envios; k interno.push_chaves; v_nome text;
begin
  update interno.push_envios set pego_em = now()
  where id = p_id and pego_em is null and criado_em > now() - interval '10 minutes'
  returning * into e;
  if not found then return null; end if;
  select * into k from interno.push_chaves where id = 1;
  if not found then return null; end if;
  select nome into v_nome from public.empresas where id = e.empresa_id;
  return jsonb_build_object(
    'publica', k.publica, 'privada', k.privada,
    'mensagem', jsonb_build_object('titulo', e.titulo, 'corpo', e.corpo, 'url', e.url, 'tag', e.tag, 'empresa', v_nome),
    'inscricoes', coalesce((select jsonb_agg(i.dados) from public.push_inscricoes i join public.contas c on c.id = i.conta_id
                   where i.empresa_id = e.empresa_id
                     and ((e.conta_id is null and c.papel in ('admin', 'master')) or (e.conta_id is not null and i.conta_id = e.conta_id))), '[]'::jsonb));
end;
$$;

-- Lembrete para a cliente: horários que começam daqui a 23 a 24 horas, uma vez só por horário.
create or replace function interno.lembrete_cliente()
returns void language plpgsql security definer set search_path = '' as $$
declare a public.agendamentos; v_nome text;
begin
  select nome into v_nome from public.empresas where id = interno.empresa_atual();
  for a in select * from public.agendamentos x
            where not x.demo and x.conta_id is not null and x.status in ('aguardando_confirmacao', 'confirmado')
              and x.inicio >= now() + interval '23 hours' and x.inicio < now() + interval '24 hours' loop
    if exists (select 1 from interno.push_envios p where p.tag = 'cliente-' || a.codigo) then continue; end if;
    perform interno.enviar_push('Seu horário é amanhã',
      coalesce(v_nome, 'O salão') || ' · ' || a.servico_nome || ' às ' || to_char(a.inicio at time zone 'America/Fortaleza', 'HH24"h"MI')
      || '. Precisa remarcar? Fale com o salão.',
      '/cliente', 'cliente-' || a.codigo, a.conta_id);
  end loop;
end;
$$;

create or replace function interno.lembretes(p_tipo text)
returns void language plpgsql security definer set search_path = '' as $$
declare e record;
begin
  for e in select id from public.empresas where ativa and coalesce((modulos->>'agenda')::boolean, true) loop
    perform set_config('app.empresa', e.id::text, true);
    begin
      if p_tipo = 'manha' then perform interno.lembrete_manha();
      elsif p_tipo = 'noite' then perform interno.lembrete_noite();
      else
        perform interno.lembrete_proximo();
        perform interno.lembrete_cliente();
      end if;
    exception when others then
      raise warning 'lembrete % falhou na empresa %: %', p_tipo, e.id, sqlerrm;
    end;
  end loop;
  perform set_config('app.empresa', '', true);
end;
$$;

revoke all on function public.cliente_push_salvar(text, jsonb), public.cliente_push_remover(text, text) from public;
grant execute on function public.cliente_push_salvar(text, jsonb), public.cliente_push_remover(text, text) to anon, authenticated, app_dono;
alter function public.cliente_push_salvar(text, jsonb) owner to app_dono;
alter function public.cliente_push_remover(text, text) owner to app_dono;
alter function interno.lembrete_cliente() owner to app_dono;
