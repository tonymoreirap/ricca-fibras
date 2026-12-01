-- V5.4.1: PostgreSQL repetition bounds max 255; validate length separately.
CREATE OR REPLACE FUNCTION public.master_mp_webhook_config(p_token text, p_senha text, p_segredo text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare c public.contas; erro text; v_chave text:=btrim(coalesce(p_segredo,''));
begin
 c:=interno.so_master(p_token);
 erro:=interno.senha_ok(c,p_senha);
 if erro is not null then return jsonb_build_object('ok',false,'erro',erro);end if;
 if length(v_chave) not between 16 and 256 or v_chave !~ '^[A-Za-z0-9_-]+ or v_chave ~ '^(APP_USR|TEST)-' then
  return jsonb_build_object('ok',false,'erro','Informe a assinatura secreta do webhook, não o Access Token.');end if;
 insert into interno.segredos(chave,valor) values('mp_webhook_secret',v_chave) on conflict(chave) do update set valor=excluded.valor;
 insert into interno.security_audit(evento,conta_id) values('mp_webhook_configurado',c.id);
 return public.master_mp_webhook_status(p_token);
end $function$
 or v_chave ~ '^(APP_USR|TEST)-' then
  return jsonb_build_object('ok',false,'erro','Informe a assinatura secreta do webhook, não o Access Token.');end if;
 insert into interno.segredos(chave,valor) values('mp_webhook_secret',v_chave) on conflict(chave) do update set valor=excluded.valor;
 insert into interno.security_audit(evento,conta_id) values('mp_webhook_configurado',c.id);
 return public.master_mp_webhook_status(p_token);
end $function$;
notify pgrst,'reload schema';
