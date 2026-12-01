begin;

-- Test fixtures. Always roll back.
do $test$
declare e uuid; b uuid; u uuid; c uuid; otherc uuid; tok text; ct text; ot text; aid uuid; pid uuid; r jsonb; rid uuid; pic text:=encode(decode('ffd8ffe0000000000000000000000000000000000000','hex'),'base64');
begin
 insert into public.empresas(slug,nome,situacao) values('fixture-exp-a','Fixture A','teste') returning id into e;
 insert into public.empresas(slug,nome,situacao) values('fixture-exp-b','Fixture B','teste') returning id into b;
 perform set_config('app.empresa',e::text,true);
 insert into public.contas(papel,nome,empresa_id,email) values('admin','Fixture',e,'fixture-exp@example.invalid') returning id into u;
 insert into public.contas(papel,nome,empresa_id,celular,verificado) values('cliente','Fixture cliente',e,'00000000001',true) returning id into c;
 insert into public.contas(papel,nome,empresa_id,celular,verificado) values('cliente','Fixture outra',e,'00000000002',true) returning id into otherc;
 tok:=interno.nova_sessao(u,1);ct:=interno.nova_sessao(c,1);ot:=interno.nova_sessao(otherc,1);
 insert into public.servicos_agenda(codigo,empresa_id,nome,valor,duracao_min) values('fixture',e,'Fixture',100,30);
 insert into public.agendamentos(codigo,empresa_id,servico,servico_nome,cliente_nome,cliente_celular,inicio,fim,valor,sinal,status,conta_id) values('FIXTURE-EXP-1',e,'fixture','Fixture','Fixture cliente','00000000001',now()-interval '30 minutes',now(),100,0,'concluido',c) returning id into aid;
 if not (public.admin_experience(tok)->>'ok')::boolean then raise exception 'admin read';end if;
 if jsonb_array_length(public.cliente_experience(ct)->'agenda')<>1 or jsonb_array_length(public.cliente_experience(ot)->'agenda')<>0 then raise exception 'client isolation';end if;
 perform public.admin_experience_acao(tok,'diario',jsonb_build_object('id',aid,'produtos','Fixture','cuidados','Fixture','estilo','Nude'));
 begin perform public.admin_experience_acao(tok,'foto',jsonb_build_object('id',aid,'lado','antes','base64',pic));raise exception 'no consent failure';exception when others then if sqlerrm='no consent failure' then raise;end if;end;
 perform public.cliente_experience_acao(ct,'perfil','{"fotos":true,"estilo":"Nude"}');
 perform public.admin_experience_acao(tok,'foto',jsonb_build_object('id',aid,'lado','antes','base64',pic));
 if not (public.cliente_experience_foto(ct,aid,'antes')->>'ok')::boolean then raise exception 'photo not readable';end if;
 if (public.cliente_experience_foto(ot,aid,'antes')->>'ok')::boolean then raise exception 'photo leak';end if;
 perform public.cliente_experience_acao(ct,'perfil','{"fotos":false,"estilo":"Nude"}');
 if (public.cliente_experience_foto(ct,aid,'antes')->>'ok')::boolean or exists(select 1 from interno.exp_diario where agendamento_id=aid and antes is not null) then raise exception 'revocation';end if;
 perform public.admin_experience_acao(tok,'clube','{"ativo":true,"pontos":10,"custo":10,"beneficio":"Fixture","meta":1000}');
 if (public.cliente_experience(ct)->'clube'->>'saldo')::int<>10 then raise exception 'points';end if;
 perform public.cliente_experience_acao(ct,'resgate','{}');
 if (public.cliente_experience(ct)->'clube'->>'saldo')::int<>0 then raise exception 'reserved points';end if;
 begin perform public.cliente_experience_acao(ct,'resgate','{}');raise exception 'duplicate redeem';exception when others then if sqlerrm='duplicate redeem' then raise;end if;end;
 select id into rid from interno.exp_resgates where conta_id=c;
 perform public.admin_experience_acao(tok,'resgate',jsonb_build_object('id',rid,'estado','recusado'));
 if (public.cliente_experience(ct)->'clube'->>'saldo')::int<>10 then raise exception 'return points';end if;
 perform public.cliente_experience_acao(ct,'pedido',jsonb_build_object('tipo','encaixe','dia',interno.hoje()+1,'texto','Fixture'));
 select id into pid from interno.exp_pedidos where conta_id=c;
 perform public.admin_experience_acao(tok,'pedido',jsonb_build_object('id',pid,'estado','respondido','resposta','Fixture'));
 if (public.cliente_experience(ct)->'pedidos'->0->>'estado')<>'respondido' then raise exception 'reply';end if;
 if jsonb_array_length(public.cliente_experience(ot)->'pedidos')<>0 then raise exception 'request leak';end if;
 perform set_config('app.empresa',b::text,true);
 begin perform public.admin_experience(tok);raise exception 'tenant leak';exception when others then if sqlerrm='tenant leak' then raise;end if;end;
 begin perform public.cliente_experience(ct);raise exception 'client tenant leak';exception when others then if sqlerrm='client tenant leak' then raise;end if;end;
 if has_table_privilege('anon','interno.exp_diario','select') or has_table_privilege('authenticated','interno.exp_resgates','insert') then raise exception 'public grants';end if;
end $test$;
select 'PASS: private diary, consent, revocation, tenant and client isolation, loyalty, redemption, requests' result;
rollback;
