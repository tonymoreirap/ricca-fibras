begin;

-- Run in an isolated environment or inside a transaction that is always rolled back.
do $test$
declare e uuid; b uuid; u uuid; cli uuid; othercli uuid; tok text; ct text; ot text; aid uuid; pid uuid; iid uuid; wid uuid; r jsonb;
begin
 insert into public.empresas(slug,nome,situacao) values('fixture-suite-a','Fixture A','teste') returning id into e;
 insert into public.empresas(slug,nome,situacao) values('fixture-suite-b','Fixture B','teste') returning id into b;
 perform set_config('app.empresa',e::text,true);
 insert into public.contas(papel,nome,empresa_id,email) values('admin','Fixture',e,'fixture-suite@example.invalid') returning id into u;
 insert into public.contas(papel,nome,empresa_id,celular,verificado) values('cliente','Fixture cliente',e,'00000000001',true) returning id into cli;
 insert into public.contas(papel,nome,empresa_id,celular,verificado) values('cliente','Fixture outra',e,'00000000002',true) returning id into othercli;
 tok:=interno.nova_sessao(u,1);ct:=interno.nova_sessao(cli,1);ot:=interno.nova_sessao(othercli,1);
 insert into public.servicos_agenda(codigo,empresa_id,nome,valor,duracao_min) values('fixture',e,'Fixture',100,30);
 insert into public.agendamentos(codigo,empresa_id,servico,servico_nome,cliente_nome,cliente_celular,inicio,fim,valor,sinal,status,conta_id)
 values('FIXTURE-SUITE-1',e,'fixture','Fixture','Fixture cliente','00000000001',now()-interval '1 minute',now(),100,0,'concluido',cli) returning id into aid;
 r:=public.admin_suite(tok);
 if (r->>'total_clientes')::int<>2 then raise exception 'crm totals';end if;
 if (select (x->>'marketing')::boolean from jsonb_array_elements(r->'clientes') x where x->>'celular'='00000000001') then raise exception 'marketing opt-in default';end if;
 if not (public.admin_suite_acao(tok,'marketing','{"celular":"00000000001","autorizado":true}')->>'ok')::boolean then raise exception 'marketing';end if;
 if not (public.admin_suite_acao(tok,'espera',jsonb_build_object('celular','00000000001','servico','Fixture','dia',interno.hoje()+1))->>'ok')::boolean then raise exception 'waiting';end if;
 select id into wid from interno.suite_espera where empresa_id=e;
 if not (public.admin_suite_acao(tok,'espera_status',jsonb_build_object('id',wid,'estado','contatado'))->>'ok')::boolean then raise exception 'wait transition';end if;
 if not (public.admin_suite_acao(tok,'insumo','{"nome":"Fixture","unidade":"un","minimo":2,"custo":1}')->>'ok')::boolean then raise exception 'stock create';end if;
 select id into iid from interno.suite_insumos where empresa_id=e;
 if not (public.admin_suite_acao(tok,'movimento',jsonb_build_object('id',iid,'quantidade',5))->>'ok')::boolean then raise exception 'stock entry';end if;
 if (public.admin_suite_acao(tok,'movimento',jsonb_build_object('id',iid,'quantidade',-6))->>'ok')::boolean then raise exception 'negative stock';end if;
 if not (public.admin_suite_pacote(tok,'criar',jsonb_build_object('celular','00000000001','nome','Fixture','sessoes',2,'valor',100,'validade',interno.hoje()+30))->>'ok')::boolean then raise exception 'package create';end if;
 select id into pid from interno.suite_pacotes where empresa_id=e;
 if not (public.admin_suite_pacote(tok,'resgatar',jsonb_build_object('id',pid,'agendamento',aid))->>'ok')::boolean then raise exception 'redemption';end if;
 if (public.admin_suite_pacote(tok,'resgatar',jsonb_build_object('id',pid,'agendamento',aid))->>'ok')::boolean then raise exception 'double redemption';end if;
 if (select usadas from interno.suite_pacotes where id=pid)<>1 then raise exception 'balance';end if;
 if (public.cliente_suite_avaliar(ot,aid,5)->>'ok')::boolean then raise exception 'foreign review';end if;
 if not (public.cliente_suite_avaliar(ct,aid,5)->>'ok')::boolean then raise exception 'review';end if;
 if (public.cliente_suite_avaliar(ct,aid,1)->>'ok')::boolean then raise exception 'duplicate review';end if;
 if (public.admin_suite_extras(tok)->'avaliacoes'->>'media')::numeric<>5 then raise exception 'review average';end if;
 if exists(select 1 from jsonb_array_elements(public.suite_vitrine_publica()) v where v->>'slug'='fixture-suite-a') then raise exception 'default public';end if;
 perform public.admin_suite_acao(tok,'vitrine','{"publicada":true,"cidade":"Fixture","uf":"CE","categoria":"unhas"}');
 if not exists(select 1 from jsonb_array_elements(public.suite_vitrine_publica()) v where v->>'slug'='fixture-suite-a') then raise exception 'listing';end if;
 perform set_config('app.empresa',b::text,true);
 begin perform public.admin_suite(tok);raise exception 'tenant leak';exception when others then if sqlerrm='tenant leak' then raise;end if;end;
 begin perform public.admin_suite_pacote(tok,'resgatar',jsonb_build_object('id',pid,'agendamento',aid));raise exception 'package tenant leak';exception when others then if sqlerrm='package tenant leak' then raise;end if;end;
 if has_table_privilege('anon','interno.suite_avaliacoes','select') or has_table_privilege('anon','interno.suite_clientes','select') then raise exception 'public data';end if;
end $test$;
select 'PASS: CRM, consent, waitlist, inventory, packages, duplicate redemption, reviews, opt-in, tenant isolation' result;
rollback;
