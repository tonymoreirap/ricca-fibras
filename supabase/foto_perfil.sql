-- Foto de perfil (dona, profissional, cliente e master).
-- Só soma: uma coluna nova em contas, um tipo novo em arquivos e 3 funções novas.
-- Nada existente é alterado. A imagem fica em public.arquivos (tipo 'perfil') e é servida por /api/arquivo/<id>.

alter table public.contas add column if not exists foto text;

alter table public.arquivos drop constraint arquivos_tipo_check;
alter table public.arquivos add constraint arquivos_tipo_check check (tipo = any (array['capa', 'logo', 'promo', 'perfil']));

create or replace function public.conta_foto_salvar(p_token text, p_mime text, p_base64 text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v public.contas; v_id uuid; v_url text; v_antiga uuid;
begin
  v := interno.conta_da_sessao(p_token, array['admin', 'master', 'profissional', 'cliente']);
  if p_mime not in ('image/webp', 'image/png', 'image/jpeg') then
    return jsonb_build_object('ok', false, 'erro', 'Imagem inválida.');
  end if;
  if char_length(coalesce(p_base64, '')) < 100 or char_length(p_base64) > 700000 then
    return jsonb_build_object('ok', false, 'erro', 'Imagem muito grande.');
  end if;
  if v.foto like '/api/arquivo/%' then
    begin v_antiga := substring(v.foto from 14)::uuid; exception when others then v_antiga := null; end;
    if v_antiga is not null then delete from public.arquivos where id = v_antiga and tipo = 'perfil'; end if;
  end if;
  insert into public.arquivos (tipo, mime, dados) values ('perfil', p_mime, decode(p_base64, 'base64')) returning id into v_id;
  v_url := '/api/arquivo/' || v_id;
  update public.contas set foto = v_url where id = v.id;
  return jsonb_build_object('ok', true, 'url', v_url);
end;
$$;

create or replace function public.conta_foto_remover(p_token text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v public.contas; v_antiga uuid;
begin
  v := interno.conta_da_sessao(p_token, array['admin', 'master', 'profissional', 'cliente']);
  if v.foto like '/api/arquivo/%' then
    begin v_antiga := substring(v.foto from 14)::uuid; exception when others then v_antiga := null; end;
    if v_antiga is not null then delete from public.arquivos where id = v_antiga and tipo = 'perfil'; end if;
  end if;
  update public.contas set foto = null where id = v.id;
  return jsonb_build_object('ok', true);
end;
$$;

create or replace function public.minha_foto(p_token text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v public.contas;
begin
  v := interno.conta_da_sessao(p_token, array['admin', 'master', 'profissional', 'cliente']);
  return jsonb_build_object('ok', true, 'url', v.foto, 'nome', v.nome);
end;
$$;

alter function public.conta_foto_salvar(text, text, text) owner to app_dono;
alter function public.conta_foto_remover(text) owner to app_dono;
alter function public.minha_foto(text) owner to app_dono;
revoke all on function public.conta_foto_salvar(text, text, text), public.conta_foto_remover(text), public.minha_foto(text) from public;
grant execute on function public.conta_foto_salvar(text, text, text), public.conta_foto_remover(text), public.minha_foto(text) to anon, authenticated, service_role;
