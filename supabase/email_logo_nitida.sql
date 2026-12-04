-- E-mails usam uma logo própria (config.logo_email) quando existir: o monograma da Rica
-- (/monograma.webp, 220px com fundo transparente) fica serrilhado; o ícone de 512px é nítido.
update public.empresas set config = config || '{"logo_email": "/icon-512.webp"}'::jsonb where slug = 'rica';

do $mig$
declare d text; novo text; v text;
begin
  d := pg_get_functiondef('interno.email_moldura(public.empresas,text,text,text,text,text,text)'::regprocedure);
  v := $a$coalesce(nullif(e.config->>'logo_email', ''), e.logo)$a$;
  novo := 'case when ' || v || ' ilike ''http%'' then ' || v || ' when ' || v || ' like ''/%'' then ''https://'' || v_host || ' || v || ' end';
  d := replace(d, $a$case when e.logo ilike 'http%' then e.logo when e.logo like '/%' then 'https://' || v_host || e.logo end$a$, novo);
  if position('logo_email' in d) = 0 and position('logo_email' in pg_get_functiondef('interno.email_moldura(public.empresas,text,text,text,text,text,text)'::regprocedure)) = 0 then
    raise exception 'não substituiu';
  end if;
  execute d;
end $mig$;
