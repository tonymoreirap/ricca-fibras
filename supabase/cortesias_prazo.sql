-- Cortesias com prazo: o administrador libera uma função para um salão até uma data.
-- Passada a data, a função volta a valer só pelo plano. Sem data = sem prazo.
alter table public.empresas add column if not exists cortesias_ate jsonb not null default '{}'::jsonb;

create or replace function interno.recursos_empresa(p_emp uuid)
returns text[] language sql stable security definer set search_path = '' as $$
  select coalesce(array(select distinct x from unnest(
           pl.recursos
           || case when e.situacao = 'teste' and coalesce(e.teste_ate, interno.hoje()) >= interno.hoje()
                   then (select recursos from public.planos where codigo = 'profissional') else '{}'::text[] end
           || coalesce((select array_agg(c) from unnest(e.cortesias) c
                         where coalesce((e.cortesias_ate->>c)::date, interno.hoje()) >= interno.hoje()), '{}'::text[])
           || coalesce((select array_agg(l.recurso) from interno.liberacoes l where l.todos), '{}'::text[])) x order by x), '{}')
  from public.empresas e join public.planos pl on pl.codigo = e.plano
  where e.id = p_emp;
$$;

do $$
declare d text;
begin
  d := pg_get_functiondef('public.master_empresas'::regproc);
  if position($x$'cortesias', to_jsonb(e.cortesias),$x$ in d) = 0 then raise exception 'master_empresas mudou'; end if;
  d := replace(d, $x$'cortesias', to_jsonb(e.cortesias),$x$, $x$'cortesias', to_jsonb(e.cortesias), 'cortesias_ate', e.cortesias_ate,$x$);
  execute d;

  d := pg_get_functiondef('public.master_empresa_plano'::regproc);
  if position('declare e public.empresas; v_cort text[];' in d) = 0
     or position('    cortesias = coalesce(v_cort, cortesias),' in d) = 0 then raise exception 'master_empresa_plano mudou'; end if;
  d := replace(d, 'declare e public.empresas; v_cort text[];', 'declare e public.empresas; v_cort text[]; v_ate jsonb;');
  d := replace(d, E'  update public.empresas set\n',
    E'  if jsonb_typeof(p->\'cortesias_ate\') = \'object\' then\n' ||
    E'    select coalesce(jsonb_object_agg(t.k, t.v), \'{}\'::jsonb) into v_ate\n' ||
    E'      from jsonb_each_text(p->\'cortesias_ate\') t(k, v)\n' ||
    E'     where t.v ~ \'^\\d{4}-\\d{2}-\\d{2}$\' and t.k = any(coalesce(v_cort, e.cortesias));\n' ||
    E'  end if;\n  update public.empresas set\n');
  d := replace(d, '    cortesias = coalesce(v_cort, cortesias),',
    E'    cortesias = coalesce(v_cort, cortesias),\n    cortesias_ate = coalesce(v_ate, cortesias_ate),');
  execute d;
end $$;
