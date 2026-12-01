-- Rollback V5.2: restore V5.1 authentication definitions. Do not remove recovery data or audit history.
CREATE OR REPLACE FUNCTION public.admin_entrar_passe(p_passe text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare x interno.passes; c public.contas;
begin
  delete from interno.passes where hash = interno.hash(coalesce(p_passe, '')) returning * into x;
  if x.hash is null or x.expira < now() or x.empresa_id is distinct from interno.empresa_atual() then
    return jsonb_build_object('ok', false, 'erro', 'Link de entrada expirado. Entre com seu e-mail e senha.');
  end if;
  select * into c from public.contas where id = x.conta_id;
  return jsonb_build_object('ok', true, 'papel', c.papel, 'nome', c.nome, 'token', interno.nova_sessao(c.id, 30));
end;
$function$;

CREATE OR REPLACE FUNCTION public.admin_entrar(p_email text, p_senha text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v public.contas; v_erro text; v_outro text;
begin
  select * into v from public.contas where papel in ('admin', 'master') and email = lower(btrim(p_email));
  if not found then
    v_outro := interno.endereco_da_conta(p_email);
    if v_outro is not null then
      return jsonb_build_object('ok', false, 'outro_endereco', v_outro, 'erro', 'Seu painel fica em ' || v_outro || '. Entre por lá.');
    end if;
    return jsonb_build_object('ok', false, 'erro', 'E-mail ou senha incorretos.');
  end if;
  if v.senha_hash is null then
    return jsonb_build_object('ok', false, 'primeiro_acesso', true, 'erro', 'Primeiro acesso: use o código que você recebeu para criar sua senha.');
  end if;
  v_erro := interno.senha_ok(v, p_senha);
  if v_erro is not null then
    if v_erro like 'Muitas%' then return jsonb_build_object('ok', false, 'erro', v_erro); end if;
    return jsonb_build_object('ok', false, 'erro', 'E-mail ou senha incorretos.');
  end if;
  return jsonb_build_object('ok', true, 'papel', v.papel, 'nome', v.nome, 'token', interno.nova_sessao(v.id, 30));
end;
$function$;

CREATE OR REPLACE FUNCTION public.admin_primeiro_acesso(p_email text, p_codigo text, p_senha text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v public.contas;
begin
  select * into v from public.contas where papel in ('admin', 'master') and email = lower(btrim(p_email));
  if not found or v.codigo_acesso_hash is null or v.codigo_expira < now()
     or v.codigo_acesso_hash <> interno.hash(upper(btrim(coalesce(p_codigo, '')))) then
    return jsonb_build_object('ok', false, 'erro', 'Código inválido ou expirado.');
  end if;
  if char_length(coalesce(p_senha, '')) < 8 then
    return jsonb_build_object('ok', false, 'erro', 'A senha precisa ter pelo menos 8 caracteres.');
  end if;
  update public.contas set senha_hash = interno.senha_hash(p_senha), codigo_acesso_hash = null, codigo_expira = null,
    tentativas = 0, bloqueado_ate = null where id = v.id;
  return jsonb_build_object('ok', true, 'papel', v.papel, 'nome', v.nome, 'token', interno.nova_sessao(v.id, 30));
end;
$function$;

CREATE OR REPLACE FUNCTION interno.conta_da_sessao(p_token text, p_papeis text[])
 RETURNS contas
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare v public.contas;
begin
  select c.* into v from public.sessoes s join public.contas c on c.id = s.conta_id
  where s.token_hash = interno.hash(coalesce(p_token, '')) and s.expira_em > now() and c.papel = any(p_papeis)
    and (c.papel = 'master' or (c.empresa_id is not null and c.empresa_id = interno.empresa_atual()));
  if not found then raise exception 'Sessão expirada. Entre novamente.'; end if;
  return v;
end;
$function$;

CREATE OR REPLACE FUNCTION interno.so_master(p_token text)
 RETURNS contas
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v public.contas;
begin
  select c.* into v from public.sessoes s join public.contas c on c.id = s.conta_id
  where s.token_hash = interno.hash(coalesce(p_token, '')) and s.expira_em > now() and c.papel = 'master';
  if not found then raise exception 'Sessão expirada. Entre novamente.'; end if;
  return v;
end;
$function$;

-- Revoke the new public MFA endpoints when rolling back the application.
revoke execute on function public.master_mfa_status(text), public.master_mfa_iniciar(text,text), public.master_mfa_ativar(text,text), public.admin_mfa_confirmar(uuid,text) from public,anon,authenticated;
notify pgrst,'reload schema';
