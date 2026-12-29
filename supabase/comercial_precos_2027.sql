-- Comercial 2027. Executar em transação, após homologação. Sem alterar recursos ou cobranças emitidas.
create table interno.preco_contratado_2027 (
 empresa_id uuid primary key references public.empresas(id) on delete cascade,
 plano text not null references public.planos(codigo),
 mensal numeric not null check(mensal>0),
 anual_inicial numeric not null check(anual_inicial>0),
 anual_renova numeric not null check(anual_renova>0)
);
alter table interno.preco_contratado_2027 enable row level security;
revoke all on interno.preco_contratado_2027 from public, anon, authenticated;
-- Preserva a tabela de preços vigente para assinaturas existentes, inclusive a carência atual.
insert into interno.preco_contratado_2027
select e.id,e.plano,p.preco,coalesce(p.preco_anual,p.preco*10),coalesce(p.preco_anual_renova,p.preco*11)
from public.empresas e join public.planos p on p.codigo=e.plano
where e.situacao in ('ativa','atrasada') and (e.vence_em is null or e.vence_em>=interno.hoje()-7) and p.preco>0;
update public.planos set preco=case codigo when 'essencial' then 59.90 when 'profissional' then 119.90 when 'salao' then 199.90 end,
 preco_anual=case codigo when 'essencial' then 599.00 when 'profissional' then 1199.00 when 'salao' then 1999.00 end,
 preco_anual_renova=case codigo when 'essencial' then 658.90 when 'profissional' then 1318.90 when 'salao' then 2198.90 end
where codigo in ('essencial','profissional','salao');

create function interno.preco_oferta_2027(p_codigo text,p_preco numeric,p_dia date)
returns numeric language sql immutable set search_path='' as $$
 select case when p_codigo='essencial' and p_dia<=date '2027-01-31' then 49.90 else p_preco end
$$;
revoke all on function interno.preco_oferta_2027(text,numeric,date) from public,anon,authenticated;


CREATE OR REPLACE FUNCTION interno.json_plano(pl planos)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select jsonb_build_object('codigo', pl.codigo, 'nome', pl.nome, 'descricao', pl.descricao, 'preco', interno.preco_oferta_2027(pl.codigo,pl.preco,interno.hoje()),
    'preco_anual', case when pl.codigo='essencial' and interno.hoje()<=date '2027-01-31' then 499.00 else coalesce(pl.preco_anual, pl.preco * 10) end, 'preco_anual_renova', case when pl.codigo='essencial' and interno.hoje()<=date '2027-01-31' then 548.90 else coalesce(pl.preco_anual_renova, pl.preco * 11) end, 'promocao_ate', case when pl.codigo='essencial' and interno.hoje()<=date '2027-01-31' then '2027-01-31' end,
    'profissionais', pl.profissionais, 'extra_profissional', pl.extra_profissional, 'recursos', to_jsonb(pl.recursos));
$function$
;

CREATE OR REPLACE FUNCTION interno.valor_mensal(p_emp uuid,p_plano text)
RETURNS numeric LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO '' AS $$
 select coalesce(l.mensal,interno.preco_oferta_2027(pl.codigo,pl.preco,interno.hoje()))
 + case when pl.extra_profissional>0 then e.profissionais_extra*pl.extra_profissional else 0 end
 from public.empresas e cross join public.planos pl
 left join interno.preco_contratado_2027 l on l.empresa_id=p_emp and l.plano=pl.codigo and exists(select 1 from public.empresas x where x.id=p_emp and x.plano=l.plano and x.situacao in ('ativa','atrasada') and (x.vence_em is null or x.vence_em>=interno.hoje()-7))
 where e.id=p_emp and pl.codigo=p_plano
$$;

CREATE OR REPLACE FUNCTION interno.valor_anual(p_emp uuid,p_plano text)
RETURNS numeric LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO '' AS $$
 select round(case when l.empresa_id is not null then
 (case when e.anual_promo_usado then l.anual_renova else l.anual_inicial end) * interno.valor_mensal(e.id,pl.codigo)/nullif(l.mensal,0)
 when pl.codigo='essencial' and interno.hoje()<=date '2027-01-31' then
 case when e.anual_promo_usado then 548.90 else 499.00 end
 else (case when e.anual_promo_usado then coalesce(pl.preco_anual_renova,pl.preco*11) else coalesce(pl.preco_anual,pl.preco*10) end)
 * interno.valor_mensal(e.id,pl.codigo)/nullif(pl.preco,0) end,2)
 from public.empresas e cross join public.planos pl
 left join interno.preco_contratado_2027 l on l.empresa_id=p_emp and l.plano=pl.codigo and exists(select 1 from public.empresas x where x.id=p_emp and x.plano=l.plano and x.situacao in ('ativa','atrasada') and (x.vence_em is null or x.vence_em>=interno.hoje()-7))
 where e.id=p_emp and pl.codigo=p_plano
$$;

CREATE OR REPLACE FUNCTION interno.criar_salao_comercial_legado(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_nome  text := btrim(coalesce(p->>'nome', ''));
  v_slug  text := interno.slug_de(p->>'slug');
  v_dona  text := btrim(coalesce(p->>'dona_nome', ''));
  v_email text := lower(btrim(coalesce(p->>'email', '')));
  v_whats text := regexp_replace(coalesce(p->>'whatsapp', ''), '\D', '', 'g');
  v_senha text := coalesce(p->>'senha', '');
  v_plano text := coalesce(nullif(p->>'plano', ''), 'profissional');
  v_paleta text := coalesce(nullif(p->>'paleta', ''), 'cafe-ouro');
  v_ip text := interno.ip_do_pedido();
  v_iph text; v_teste boolean; e public.empresas; c public.contas; v_passe text;
begin
  if char_length(v_nome) not between 2 and 60 then return jsonb_build_object('ok', false, 'campo', 'nome', 'erro', 'Informe o nome do salão.'); end if;
  if char_length(v_slug) < 3 or interno.slug_reservado(v_slug) then
    return jsonb_build_object('ok', false, 'campo', 'slug', 'erro', 'Escolha outro endereço (pelo menos 3 letras).');
  end if;
  if exists (select 1 from public.empresas where slug = v_slug) then
    return jsonb_build_object('ok', false, 'campo', 'slug', 'erro', 'Esse endereço já tem dona. Escolha outro.');
  end if;
  if char_length(v_dona) < 2 then return jsonb_build_object('ok', false, 'campo', 'dona_nome', 'erro', 'Informe o seu nome.'); end if;
  if v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then return jsonb_build_object('ok', false, 'campo', 'email', 'erro', 'Confira o e-mail.'); end if;
  if exists (select 1 from public.contas where email = v_email) then
    return jsonb_build_object('ok', false, 'campo', 'email', 'erro', 'Esse e-mail já tem um painel. Use outro ou entre pelo endereço do seu salão.',
                              'outro_endereco', interno.endereco_da_conta(v_email));
  end if;
  if v_whats ~ '^[0-9]{10,11}$' then v_whats := '55' || v_whats; end if;
  if v_whats !~ '^55[0-9]{10,11}$' then return jsonb_build_object('ok', false, 'campo', 'whatsapp', 'erro', 'Informe o WhatsApp com DDD.'); end if;
  if char_length(v_senha) < 8 then return jsonb_build_object('ok', false, 'campo', 'senha', 'erro', 'A senha precisa ter pelo menos 8 caracteres.'); end if;
  if not exists (select 1 from public.planos where codigo = v_plano and visivel) then v_plano := 'profissional'; end if;
  if v_paleta !~ '^[a-z-]{3,24}$' then v_paleta := 'cafe-ouro'; end if;

  if v_ip is not null then
    v_iph := interno.hash(v_ip);
    if (select count(*) from interno.cadastros where ip_hash = v_iph and criado_em > now() - interval '24 hours') >= 3 then
      return jsonb_build_object('ok', false, 'erro', 'Muitos salões criados desta internet hoje. Fale com a gente pelo WhatsApp.');
    end if;
  end if;
  if (select count(*) from interno.cadastros where criado_em > now() - interval '1 hour') >= 20 then
    return jsonb_build_object('ok', false, 'erro', 'Muitos cadastros agora. Tente de novo em alguns minutos.');
  end if;

  v_teste := coalesce(p->>'contratar_agora','false') <> 'true' and not exists (select 1 from public.empresas x where x.config->>'whatsapp' = v_whats);
  begin
    insert into public.empresas (slug, nome, modulos, config, paleta, plano, origem, situacao, teste_ate)
    values (v_slug, v_nome, '{"agenda": true, "curso": false, "rede": false, "promocoes": true, "natal": true}'::jsonb,
            jsonb_build_object('contato', split_part(v_dona, ' ', 1), 'titulo', v_nome, 'ola', 'Olá, seja bem-vinda',
                               'whatsapp', v_whats, 'instagram', ''),
            v_paleta, v_plano, 'cadastro', case when v_teste then 'teste' else 'suspensa' end, case when v_teste then interno.hoje() + 15 end)
    returning * into e;
    if p->>'ciclo' = 'anual' then update public.empresas set ciclo='anual' where id=e.id returning * into e; end if;
  exception when unique_violation then
    return jsonb_build_object('ok', false, 'campo', 'slug', 'erro', 'Esse endereço acabou de ser escolhido. Tente outro.');
  end;
  insert into public.horario_funcionamento (empresa_id, dia_semana, abre, fecha)
  select e.id, d, '09:00', '18:00' from generate_series(2, 6) d;
  insert into public.contas (empresa_id, papel, nome, email, senha_hash)
  values (e.id, 'admin', v_dona, v_email, interno.senha_hash(v_senha)) returning * into c;
  insert into interno.cadastros (ip_hash) values (v_iph);

  v_passe := encode(extensions.gen_random_bytes(24), 'hex');
  insert into interno.passes (hash, conta_id, empresa_id, expira) values (interno.hash(v_passe), c.id, e.id, now() + interval '10 minutes');
  delete from interno.passes where expira < now();

  return jsonb_build_object('ok', true, 'slug', e.slug, 'endereco', 'https://' || e.slug || '.tonsdellas.com.br',
                            'passe', v_passe, 'teste_ate', e.teste_ate, 'plano', e.plano, 'pagar', not v_teste, 'teste', v_teste);
end;
$function$
;

CREATE OR REPLACE FUNCTION interno.email_montar(p_emp uuid, p_tipo text, d jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  e public.empresas;
  v_dona text;
  v_host text;
  v_painel text;
  v_plano_nome text;
  v_assunto text; v_previa text; v_titulo text; v_corpo text; v_botao text; v_link text;
  v_dias int;
  v_dicas text[] := array[
    'Janeiro é mês de recomeço: mande uma mensagem para as clientes que não aparecem há 60 dias. No painel, em Resultados, você encontra a lista pronta com o botão do WhatsApp.',
    'Fevereiro tem Carnaval: abra horários extras antes do feriado e avise no Instagram com o link do seu app.',
    'Março é mês das mulheres: que tal uma promoção com data marcada? Ela aparece sozinha no seu app e some quando acaba.',
    'Abril é um bom mês para revisar preços. Veja em Resultados quais serviços dão mais lucro e quais ocupam a agenda sem retorno.',
    'Maio tem Dia das Mães: ofereça um vale-presente ou um pacote mãe e filha e divulgue o link do app nos stories.',
    'Junho é mês de festa: lembretes automáticos ajudam a diminuir faltas quando a agenda fica cheia.',
    'Julho é férias: aproveite para conhecer melhor suas clientes. Anote o aniversário delas na ficha e mande um carinho no dia.',
    'Agosto é um mês mais calmo em muitos salões. Use os horários livres da linha do tempo para encaixar manutenções.',
    'Setembro é primavera: renove as fotos dos seus trabalhos no app. Cliente compra com os olhos.',
    'Outubro já cheira a fim de ano: abra a agenda de dezembro mais cedo para as clientes fiéis garantirem horário.',
    'Novembro tem Black Friday: um preço especial por poucos dias, com data de início e fim, cria pressa boa.',
    'Dezembro é o mês mais cheio do ano: confirme os sinais pelo painel e deixe a agenda trabalhar por você.'
  ];
begin
  select * into e from public.empresas where id = p_emp;
  if not found then raise exception 'Salão não encontrado.'; end if;
  select split_part(nome, ' ', 1) into v_dona from public.contas
  where empresa_id = e.id and papel = 'admin' order by criado_em limit 1;
  v_dona := coalesce(v_dona, e.nome);
  v_host := interno.host_empresa(e);
  v_painel := 'https://' || v_host || '/admin';
  select nome into v_plano_nome from public.planos where codigo = coalesce(d->>'plano', e.plano);
  v_plano_nome := coalesce(v_plano_nome, 'Tons Dellas');

  if p_tipo = 'boas_vindas' then
    v_assunto := e.nome || ', seu app está no ar';
    v_previa := 'Seu endereço, seu painel e os primeiros passos para receber agendamentos.';
    v_titulo := 'Seja muito bem-vinda, ' || v_dona || '.';
    v_corpo := interno.email_p('O app do <strong>' || interno.html(e.nome) || '</strong> já está no ar. Suas clientes podem ver seus serviços e marcar horário sozinhas, a qualquer hora do dia.')
      || interno.email_cartao(jsonb_build_array(
           jsonb_build_array('Endereço do seu app', v_host),
           jsonb_build_array('Seu painel', v_host || '/admin'),
           case when e.situacao = 'teste' and e.teste_ate is not null
             then jsonb_build_array('Teste grátis até', interno.data_br(e.teste_ate))
             else jsonb_build_array('Plano', v_plano_nome) end))
      || interno.email_p('<strong style="color:#2a1b13;">Para começar bem, três passos rápidos:</strong>')
      || interno.email_passos(array[
           'Confira seus <strong>serviços e preços</strong> no painel, em Serviços.',
           'Ajuste seus <strong>dias e horários</strong> de atendimento em Meu salão.',
           'Coloque o link <strong>' || interno.html(v_host) || '</strong> na bio do Instagram e mande para as clientes.'])
      || case when e.situacao = 'teste' then interno.email_p('<span style="font-size:13px;color:#6b584a;">Seu período de teste tem tudo liberado, sem cartão. Se gostar, assine pelo painel em Meu plano, por Pix ou cartão.</span>') else '' end;
    v_botao := 'Abrir meu painel'; v_link := v_painel;

  elsif p_tipo = 'pagamento' then
    v_previa := 'Plano ' || v_plano_nome || ' · ' || interno.reais((d->>'valor')::numeric) || ' · válido até ' || interno.data_br((d->>'valido_ate')::date, true);
    if d->>'motivo' = 'primeiro' then
      v_assunto := 'Assinatura confirmada · ' || e.nome;
      v_titulo := 'Sua assinatura está ativa, ' || v_dona || '.';
      v_corpo := interno.email_p('Recebemos seu pagamento e o app do <strong>' || interno.html(e.nome) || '</strong> segue no ar, sem interrupção. Obrigada por confiar o seu salão à Tons Dellas.');
    elsif d->>'motivo' = 'troca' then
      v_assunto := 'Plano atualizado · ' || e.nome;
      v_titulo := 'Seu plano agora é ' || v_plano_nome || '.';
      v_corpo := interno.email_p('Tudo certo com a mudança de plano. Os recursos novos já estão liberados no seu painel'
        || (case when coalesce((d->>'credito_dias')::int, 0) > 0 then ', e os dias que sobravam do plano anterior viraram ' || (d->>'credito_dias') || ' dias a mais no novo.' else '.' end));
    else
      v_assunto := 'Pagamento recebido · obrigada, ' || e.nome;
      v_titulo := (case when (d->>'meses')::int = 12 then 'Obrigada por mais um ano com a gente.' else 'Obrigada por mais um mês com a gente.' end);
      v_corpo := interno.email_p('Recebemos seu pagamento, ' || interno.html(v_dona) || '. Seguimos cuidando da tecnologia para você cuidar do que faz de melhor: suas clientes.');
    end if;
    v_corpo := v_corpo || interno.email_cartao(jsonb_build_array(
        jsonb_build_array('Plano', v_plano_nome || (case when (d->>'meses')::int = 12 then ' · anual' else ' · mensal' end)),
        jsonb_build_array('Valor pago', interno.reais((d->>'valor')::numeric)),
        jsonb_build_array('Forma', (case d->>'forma' when 'pix' then 'Pix' when 'credit_card' then 'Cartão de crédito' when 'debit_card' then 'Cartão de débito' when 'manual' then 'Pagamento direto' else coalesce(nullif(d->>'forma', ''), 'Mercado Pago') end)),
        jsonb_build_array('Válido até', interno.data_br((d->>'valido_ate')::date, true)),
        jsonb_build_array('Comprovante', upper(left(coalesce(d->>'cobranca', ''), 8)))), 'Seu comprovante')
      || interno.email_p('<span style="font-size:13px;color:#6b584a;">Guarde este e-mail como comprovante. O histórico completo fica no painel, em Meu plano.</span>');
    v_botao := 'Ver meu plano'; v_link := v_painel || '/plano';

  elsif p_tipo = 'vencimento' then
    v_dias := (d->>'dias')::int;
    v_assunto := (case when v_dias > 0 then 'Sua assinatura vence em ' || v_dias || ' dias' else 'Sua assinatura venceu · ' || e.nome end);
    v_previa := 'Renove pelo painel em um minuto, por Pix ou cartão.';
    v_titulo := (case when v_dias > 0 then 'Um lembrete carinhoso, ' || v_dona || '.' else v_dona || ', sua assinatura está em aberto.' end);
    v_corpo := (case when v_dias > 0 then
        interno.email_p('A assinatura do <strong>' || interno.html(e.nome) || '</strong> vence em <strong>' || interno.data_br(coalesce(e.vence_em, interno.hoje() + v_dias)) || '</strong>. Para o app continuar recebendo agendamentos sem parar, é só renovar pelo painel.')
      else
        interno.email_p('O pagamento que venceu em <strong>' || interno.data_br(coalesce(e.vence_em, interno.hoje() + v_dias)) || '</strong> ainda não chegou. O app segue no ar por mais alguns dias, mas depois disso suas clientes não conseguem agendar.')
      end)
      || interno.email_cartao(jsonb_build_array(
           jsonb_build_array('Plano', v_plano_nome || (case when e.ciclo = 'anual' then ' · anual' else ' · mensal' end)),
           jsonb_build_array('Valor', interno.reais((case when e.ciclo = 'anual' then interno.valor_anual(e.id, e.plano) else interno.valor_mensal(e.id, e.plano) end))),
           jsonb_build_array('Vencimento', interno.data_br(coalesce(e.vence_em, interno.hoje() + v_dias), true))))
      || interno.email_p('<span style="font-size:13px;color:#6b584a;">Se você já pagou, pode ignorar este aviso. A confirmação chega em alguns minutos.</span>');
    v_botao := 'Renovar agora'; v_link := v_painel || '/plano';

  elsif p_tipo = 'teste_acabando' then
    v_dias := (d->>'dias')::int;
    v_assunto := (case when v_dias > 0 then 'Seu teste grátis acaba em ' || v_dias || ' dias' else 'Hoje é o último dia do seu teste' end);
    v_previa := 'Assine pelo painel para manter o app do ' || e.nome || ' no ar.';
    v_titulo := (case when v_dias > 0 then 'Gostando do app, ' || v_dona || '?' else 'Último dia de teste, ' || v_dona || '.' end);
    v_corpo := interno.email_p('Seu teste grátis vai até <strong>' || interno.data_br(coalesce(e.teste_ate, interno.hoje() + v_dias)) || '</strong>. Para o app do <strong>' || interno.html(e.nome) || '</strong> continuar no ar, com tudo o que você já configurou, é só escolher um plano no painel.')
      || interno.email_cartao(jsonb_build_array(
           jsonb_build_array('Plano escolhido', v_plano_nome),
           jsonb_build_array('Mensal', interno.reais(interno.valor_mensal(e.id, e.plano)) || '/mês'),
           jsonb_build_array('Anual, 1º ano', interno.reais(interno.valor_anual(e.id, e.plano)) || ' · 2 meses grátis')))
      || interno.email_p('<span style="font-size:13px;color:#6b584a;">Paga por Pix ou cartão, pelo Mercado Pago. O anual pode ser parcelado em até 12x. Sem fidelidade.</span>');
    v_botao := 'Escolher meu plano'; v_link := v_painel || '/plano';

  elsif p_tipo = 'resumo_mensal' then
    v_assunto := 'Seu ' || (d->>'mes_nome') || ' no ' || e.nome;
    v_previa := coalesce(d->>'atendimentos', '0') || ' atendimentos · ' || interno.reais((d->>'faturado')::numeric) || ' faturados · ' || coalesce(d->>'novas', '0') || ' clientes novas';
    v_titulo := 'Seu ' || (d->>'mes_nome') || ', ' || v_dona || '.';
    v_corpo := interno.email_p((case when coalesce((d->>'atendimentos')::int, 0) > 0
        then 'Um resumo rapidinho de como foi o mês no <strong>' || interno.html(e.nome) || '</strong>. Cada número aqui é uma cliente bem cuidada.'
        else 'O mês foi tranquilo no app do <strong>' || interno.html(e.nome) || '</strong>. Que tal colocar o link na bio do Instagram e mandar para as clientes? Quanto mais gente conhece, mais a agenda enche sozinha.' end))
      || interno.email_numeros(jsonb_build_array(
           jsonb_build_array(coalesce(d->>'atendimentos', '0'), 'atendimentos concluídos'),
           jsonb_build_array(replace(interno.reais((d->>'faturado')::numeric), ',00', ''), 'faturados'),
           jsonb_build_array(coalesce(d->>'novas', '0'), 'clientes novas')))
      || interno.email_cartao(jsonb_build_array(
           jsonb_build_array('Visitas ao seu app', coalesce(d->>'visitas', '0')),
           jsonb_build_array('Agendados pelas clientes', coalesce(d->>'pelo_app', '0')),
           jsonb_build_array('Já marcados para ' || (d->>'mes_atual'), coalesce(d->>'proximos', '0'))))
      || '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="margin:22px 0 4px;"><tr><td style="padding:18px 20px;background:#2a1c14;border-radius:14px;font-size:14px;line-height:1.6;color:#eadcc8;">'
      || '<div style="margin-bottom:6px;font-family:Georgia,''Times New Roman'',serif;font-size:16px;color:#f0d9a4;">Recadinho do mês</div>'
      || interno.html(v_dicas[coalesce((d->>'mes_num')::int % 12 + 1, extract(month from interno.hoje())::int)]) || '</td></tr></table>';
    v_botao := 'Ver meus resultados'; v_link := v_painel || '/resultados';

  else
    raise exception 'Tipo de e-mail desconhecido: %', p_tipo;
  end if;

  return jsonb_build_object('assunto', v_assunto,
    'html', interno.email_moldura(e, v_assunto, v_previa, v_titulo, v_corpo, v_botao, v_link));
end;
$function$
;

CREATE OR REPLACE FUNCTION interno.cobranca_paga(p_id uuid, p_pagamento text, p_forma text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  c public.cobrancas; e public.empresas; v_hoje date := interno.hoje();
  v_base date; v_credito integer := 0; v_ate date; v_antigo numeric; v_novo numeric;
begin
  if p_pagamento is null and p_forma is distinct from 'manual' then return false; end if;
  if p_pagamento is not null and p_pagamento !~ '^[0-9]+$' then return false; end if;
  if p_pagamento is not null then perform pg_advisory_xact_lock(hashtextextended('mp-payment:'||p_pagamento,0)); end if;
  select * into c from public.cobrancas where id=p_id;
  if not found then return false; end if;
  select * into e from public.empresas where id=c.empresa_id for update;
  select * into c from public.cobrancas where id=p_id and estornada_em is null and status in ('pendente','cancelada') for update;
  if not found then return false; end if;
  if p_pagamento is not null and exists(select 1 from public.cobrancas where mp_pagamento=p_pagamento and id<>p_id) then return false; end if;

  if e.situacao = 'ativa' and e.vence_em is not null and e.vence_em > v_hoje and e.plano is distinct from c.plano then
    v_antigo := coalesce(interno.valor_mensal(e.id, e.plano), 0);
    v_novo := coalesce(interno.valor_mensal(e.id, c.plano), 0);
    if v_novo > 0 then v_credito := floor((e.vence_em - v_hoje) * v_antigo / v_novo); end if;
    v_base := v_hoje;
  elsif e.situacao = 'teste' then
    v_base := greatest(v_hoje, coalesce(e.teste_ate, v_hoje));
  elsif e.situacao in ('ativa', 'atrasada') and e.vence_em is not null and e.vence_em >= v_hoje - 7 then
    v_base := e.vence_em;
  else
    v_base := v_hoje;
  end if;
  v_ate := (v_base + make_interval(months => coalesce(c.meses, 1)))::date + v_credito;

  update public.cobrancas set status = 'paga', mp_pagamento = p_pagamento, forma = p_forma, pago_em = now(), valido_ate = v_ate
  where id = p_id;
  -- Remove benefício anterior quando a continuidade/mesmo plano é interrompida.
  delete from interno.preco_contratado_2027 where empresa_id=e.id
    and (plano is distinct from c.plano or e.situacao not in ('ativa','atrasada') or (e.vence_em is not null and e.vence_em<v_hoje-7));
  -- O preço da preferência emitida durante a campanha é respeitado até a aprovação.
  if c.plano='essencial' and (c.criado_em at time zone 'America/Fortaleza')::date<=date '2027-01-31'
     and ((c.meses=1 and c.valor=49.90) or (c.meses=12 and c.valor in (499.00,548.90))) then
    insert into interno.preco_contratado_2027 (empresa_id,plano,mensal,anual_inicial,anual_renova)
    values(e.id,'essencial',49.90,499.00,548.90) on conflict(empresa_id) do nothing;
  end if;
  update public.empresas set plano = c.plano, situacao = 'ativa', ativa = true, vence_em = v_ate, atualizado_em = now(),
    ciclo = case when coalesce(c.meses, 1) = 12 then 'anual' else 'mensal' end,
    anual_promo_usado = anual_promo_usado or coalesce(c.meses, 1) = 12
  where id = c.empresa_id;
  update public.cobrancas set status = 'cancelada' where empresa_id = c.empresa_id and status = 'pendente' and id <> p_id;
  return true;
end;
$function$
;

CREATE OR REPLACE FUNCTION interno.atualizar_situacoes()
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  update public.empresas set situacao = 'suspensa', vence_em = coalesce(vence_em, teste_ate)
    where situacao = 'teste' and teste_ate is not null and teste_ate < interno.hoje() and origem = 'cadastro';
  update public.empresas set situacao = 'atrasada', vence_em = coalesce(vence_em, teste_ate)
    where situacao = 'teste' and teste_ate is not null and teste_ate < interno.hoje();
  update public.empresas set situacao = 'atrasada'
    where situacao = 'ativa' and vence_em is not null and vence_em < interno.hoje();
  update public.empresas set situacao = 'suspensa'
    where situacao = 'atrasada' and vence_em is not null and vence_em < interno.hoje() - 7;
  delete from interno.preco_contratado_2027 l using public.empresas e where l.empresa_id=e.id and (e.situacao='suspensa' or e.plano<>l.plano);
$function$
;

CREATE OR REPLACE FUNCTION public.admin_meu_plano(p_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare e public.empresas;
begin
  perform interno.dona_atual(p_token);
  select * into e from public.empresas where id = interno.empresa_atual();
  return jsonb_build_object(
    'plano', (select interno.json_plano(p) || jsonb_build_object('preco', interno.valor_mensal(e.id,p.codigo),'preco_anual',interno.valor_anual(e.id,p.codigo)) from public.planos p where p.codigo = e.plano),
    'situacao', e.situacao, 'teste_ate', e.teste_ate, 'vence_em', e.vence_em, 'ciclo', e.ciclo, 'origem', e.origem,
    'recursos', to_jsonb(interno.recursos_empresa(e.id)), 'cortesias', to_jsonb(e.cortesias))
    || public.planos_publicos();
end;
$function$
;

CREATE OR REPLACE FUNCTION public.admin_mensalidade_ciclo(p_token text, p_plano text, p_ciclo text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v public.contas; e public.empresas; c public.cobrancas; pl public.planos;
  v_meses integer := case when p_ciclo = 'anual' then 12 else 1 end;
  v_valor numeric; v_site text; j jsonb; v_expira timestamptz;
begin
  v := interno.dona_atual(p_token);
  if p_ciclo is null or p_ciclo not in ('mensal','anual') then return jsonb_build_object('ok',false,'erro','Ciclo inválido.'); end if;
  select * into e from public.empresas where id = interno.empresa_atual();
  if not found then return jsonb_build_object('ok',false,'erro','Empresa inválida.'); end if;
  perform pg_advisory_xact_lock(hashtextextended('checkout:'||e.id::text,0));
  select * into pl from public.planos where codigo = coalesce(nullif(p_plano, ''), e.plano) and visivel;
  if not found then return jsonb_build_object('ok', false, 'erro', 'Plano inválido.'); end if;
  if not exists (select 1 from interno.segredos where chave = 'mp_token' and valor <> '') then
    return jsonb_build_object('ok', false, 'erro', 'Pagamento pelo app ainda não está disponível. Fale com a Tons Dellas.');
  end if;
  v_valor := case when v_meses = 12 then interno.valor_anual(e.id, pl.codigo) else interno.valor_mensal(e.id, pl.codigo) end;
  if v_valor is null or v_valor <= 0 then return jsonb_build_object('ok', false, 'erro', 'Valor do plano não configurado.'); end if;

  select * into c from public.cobrancas x
  where x.empresa_id = e.id and x.status = 'pendente' and x.plano = pl.codigo and x.valor = v_valor and x.meses = v_meses
    and x.link is not null and x.criado_em > now() - interval '24 hours'
  order by x.criado_em desc limit 1;
  if found then return jsonb_build_object('ok', true, 'link', c.link, 'id', c.id, 'valor', c.valor, 'meses', c.meses); end if;

  v_expira := now() + interval '3 days';
  if pl.codigo='essencial' and interno.hoje()<=date '2027-01-31' and not exists(select 1 from interno.preco_contratado_2027 l where l.empresa_id=e.id and l.plano=pl.codigo and l.mensal=49.90 and e.plano=l.plano and e.situacao in ('ativa','atrasada') and (e.vence_em is null or e.vence_em>=interno.hoje()-7)) and ((v_meses=1 and v_valor=49.90) or (v_meses=12 and v_valor in (499.00,548.90))) then
    v_expira := least(v_expira, timestamptz '2027-02-01 00:00:00 America/Fortaleza');
  end if;
  insert into public.cobrancas (empresa_id, plano, valor, meses) values (e.id, pl.codigo, v_valor, v_meses) returning * into c;
  v_site := 'https://' || coalesce(e.dominio, e.slug || '.tonsdellas.com.br');
  j := interno.mp('POST', '/checkout/preferences', jsonb_strip_nulls(jsonb_build_object(
    'items', jsonb_build_array(jsonb_build_object(
      'id', 'plano-' || pl.codigo || case when v_meses = 12 then '-anual' else '' end,
      'title', 'Tons Dellas · Plano ' || pl.nome || case when v_meses = 12 then ' · anual (12 meses)' else ' · 1 mês' end,
      'description', 'Assinatura do app ' || e.nome, 'quantity', 1, 'currency_id', 'BRL', 'unit_price', v_valor)),
    'external_reference', c.id::text,
    'payer', case when v.email is not null then jsonb_build_object('email', v.email, 'name', v.nome) else null end,
    'payment_methods', jsonb_build_object('installments', case when v_meses = 12 then 12 else 1 end),
    'back_urls', jsonb_build_object(
      'success', v_site || '/admin/plano?pagamento=' || c.id,
      'pending', v_site || '/admin/plano?pagamento=' || c.id,
      'failure', v_site || '/admin/plano?pagamento=' || c.id),
    'auto_return', 'approved',
    'statement_descriptor', 'TONSDELLAS',
    'expires', true,
    'expiration_date_to', to_char(v_expira at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.000"Z"'))));
  if coalesce(j->>'id','')='' or coalesce(j->>'init_point','') !~ '^https://([a-z0-9-]+[.])*mercadopago[.]com([.]br)?/' then raise exception 'Checkout inválido. Tente novamente.'; end if;
  update public.cobrancas set link = j->>'init_point', mp_preferencia = j->>'id' where id = c.id;
  return jsonb_build_object('ok', true, 'link', j->>'init_point', 'id', c.id, 'valor', v_valor, 'meses', v_meses);
end;
$function$
;
