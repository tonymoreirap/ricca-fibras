-- E-mails automáticos para os salões (clientes da Tons Dellas)
-- Fila no banco + envio pela API do Resend a cada minuto.
-- A chave do Resend fica em interno.segredos ('resend_chave') e é colada pelo Master.

create table if not exists public.emails (
  id uuid primary key default gen_random_uuid(),
  empresa_id uuid references public.empresas(id) on delete cascade,
  tipo text not null,
  referencia text not null,
  para text not null,
  assunto text not null,
  html text not null,
  status text not null default 'pendente' check (status in ('pendente', 'enviado', 'erro', 'expirado')),
  tentativas integer not null default 0,
  erro text,
  provedor_id text,
  criado_em timestamptz not null default now(),
  enviado_em timestamptz,
  unique (empresa_id, tipo, referencia)
);
alter table public.emails enable row level security;
create index if not exists emails_pendentes on public.emails (criado_em) where status = 'pendente';
revoke all on public.emails from anon, authenticated;

-- ---------- utilidades ----------
create or replace function interno.html(p text) returns text
language sql immutable set search_path to '' as $$
  select replace(replace(replace(replace(coalesce(p, ''), '&', '&amp;'), '<', '&lt;'), '>', '&gt;'), '"', '&quot;')
$$;

create or replace function interno.reais(p numeric) returns text
language sql immutable set search_path to '' as $$
  select 'R$ ' || translate(to_char(coalesce(p, 0), 'FM999,999,990.00'), ',.', '.,')
$$;

create or replace function interno.data_br(p date, p_ano boolean default false) returns text
language sql immutable set search_path to '' as $$
  select extract(day from p)::int || ' de '
    || (array['janeiro','fevereiro','março','abril','maio','junho','julho','agosto','setembro','outubro','novembro','dezembro'])[extract(month from p)::int]
    || case when p_ano then ' de ' || extract(year from p)::int else '' end
$$;

create or replace function interno.mes_br(p date) returns text
language sql immutable set search_path to '' as $$
  select (array['janeiro','fevereiro','março','abril','maio','junho','julho','agosto','setembro','outubro','novembro','dezembro'])[extract(month from p)::int]
$$;

create or replace function interno.host_empresa(e public.empresas) returns text
language sql stable set search_path to '' as $$
  select coalesce(nullif(e.dominio, ''), e.slug || '.tonsdellas.com.br')
$$;

-- ---------- moldura do e-mail ----------
-- p_corpo já vem em HTML (montado com interno.html para textos variáveis)
create or replace function interno.email_moldura(
  e public.empresas, p_assunto text, p_previa text, p_titulo text, p_corpo text,
  p_botao text default null, p_link text default null
) returns text
language plpgsql stable set search_path to '' as $$
declare
  v_host text := interno.host_empresa(e);
  v_logo text := case when e.logo ilike 'http%' then e.logo when e.logo like '/%' then 'https://' || v_host || e.logo end;
  v_iniciais text := upper(left(regexp_replace(e.nome, '[^[:alpha:] ]', '', 'g'), 1)
                     || coalesce(left(split_part(regexp_replace(e.nome, '[^[:alpha:] ]', '', 'g'), ' ', 2), 1), ''));
  v_marca text;
  v_botao text := '';
begin
  v_marca := case when v_logo is not null then
    format('<img src="%s" width="76" height="76" alt="%s" style="display:block;margin:0 auto;width:76px;height:76px;border-radius:50%%;border:1px solid #6b5236;object-fit:cover;background:#2a1c14;">',
           interno.html(v_logo), interno.html(e.nome))
  else
    format('<div style="margin:0 auto;width:76px;height:76px;line-height:76px;border-radius:50%%;border:1px solid #6b5236;background:#2a1c14;font-family:Georgia,''Times New Roman'',serif;font-size:28px;color:#ecd6a6;text-align:center;">%s</div>',
           interno.html(v_iniciais))
  end;
  if p_botao is not null and p_link is not null then
    v_botao := format($b$
      <table role="presentation" cellpadding="0" cellspacing="0" border="0" style="margin:30px 0 6px;"><tr>
        <td style="border-radius:999px;background:#c9a462;background-image:linear-gradient(135deg,#f0d9a4 0%%,#c9a462 45%%,#a67c3e 100%%);">
          <a href="%s" style="display:inline-block;padding:15px 30px;font-family:Arial,Helvetica,sans-serif;font-size:15px;font-weight:bold;color:#22160f;text-decoration:none;border-radius:999px;">%s</a>
        </td></tr></table>$b$, interno.html(p_link), interno.html(p_botao));
  end if;

  return format($h$<!doctype html>
<html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="color-scheme" content="light"><meta name="supported-color-schemes" content="light"><title>%1$s</title></head>
<body style="margin:0;padding:0;background:#efe6da;-webkit-text-size-adjust:100%%;">
<div style="display:none;max-height:0;overflow:hidden;opacity:0;color:#efe6da;">%2$s&#8199;&#847;&#8199;&#847;&#8199;&#847;&#8199;&#847;&#8199;&#847;</div>
<table role="presentation" width="100%%" cellpadding="0" cellspacing="0" border="0" style="background:#efe6da;"><tr><td align="center" style="padding:28px 12px 36px;">
  <table role="presentation" width="100%%" cellpadding="0" cellspacing="0" border="0" style="max-width:560px;background:#fffaf2;border-radius:20px;overflow:hidden;box-shadow:0 18px 40px -24px rgba(60,35,20,.45);">
    <tr><td align="center" style="background:#1d130e;background-image:linear-gradient(160deg,#35251b 0%%,#1a110c 60%%,#2a1c14 100%%);padding:36px 28px 30px;">
      %3$s
      <div style="margin-top:16px;font-family:Georgia,'Times New Roman',serif;font-size:23px;line-height:1.2;color:#f3e0b8;letter-spacing:.3px;">%4$s</div>
      <div style="margin-top:6px;font-family:Arial,Helvetica,sans-serif;font-size:12px;color:#b59f84;letter-spacing:.4px;">%5$s</div>
    </td></tr>
    <tr><td style="height:3px;line-height:3px;font-size:0;background:#c9a462;background-image:linear-gradient(90deg,#7a5a2e,#f0d9a4,#7a5a2e);">&nbsp;</td></tr>
    <tr><td style="padding:36px 34px 34px;font-family:Arial,Helvetica,sans-serif;font-size:15px;line-height:1.65;color:#4a382c;">
      <h1 style="margin:0 0 16px;font-family:Georgia,'Times New Roman',serif;font-weight:normal;font-size:27px;line-height:1.25;color:#2a1b13;">%6$s</h1>
      %7$s
      %8$s
    </td></tr>
    <tr><td style="padding:22px 34px 28px;border-top:1px solid #efe2cf;font-family:Arial,Helvetica,sans-serif;font-size:12px;line-height:1.6;color:#8d7867;">
      <table role="presentation" cellpadding="0" cellspacing="0" border="0"><tr>
        <td style="padding-right:12px;vertical-align:middle;"><img src="https://tonsdellas.com.br/email/tons-dellas.png" width="92" alt="Tons Dellas" style="display:block;width:92px;height:auto;"></td>
        <td style="vertical-align:middle;">Com carinho, equipe Tons Dellas.<br>Dúvidas? É só responder este e-mail.</td>
      </tr></table>
    </td></tr>
  </table>
  <div style="max-width:520px;margin:18px auto 0;font-family:Arial,Helvetica,sans-serif;font-size:11px;line-height:1.6;color:#9c8a7a;">
    Você recebe este e-mail porque o app do %4$s é feito na Tons Dellas.<br>
    <a href="https://tonsdellas.com.br" style="color:#9c8a7a;">tonsdellas.com.br</a>
  </div>
</td></tr></table>
</body></html>$h$,
    interno.html(p_assunto), interno.html(p_previa), v_marca, interno.html(e.nome), interno.html(v_host),
    interno.html(p_titulo), p_corpo, v_botao);
end;
$$;

-- pedacinhos de HTML usados nos modelos
create or replace function interno.email_p(p text) returns text
language sql immutable set search_path to '' as $$
  select '<p style="margin:0 0 14px;">' || p || '</p>'
$$;

-- cartão com linhas rótulo/valor: p = [["Plano","Salão"],["Valor","R$ 229,00"]]
create or replace function interno.email_cartao(p jsonb, p_titulo text default null) returns text
language sql immutable set search_path to '' as $$
  select '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="margin:22px 0 8px;background:#f7eee1;border:1px solid #ecdcc4;border-radius:14px;">'
    || case when p_titulo is not null then '<tr><td colspan="2" style="padding:14px 18px 4px;font-family:Georgia,''Times New Roman'',serif;font-size:16px;color:#2a1b13;">' || interno.html(p_titulo) || '</td></tr>' else '' end
    || coalesce(string_agg(
         '<tr><td style="padding:9px 18px;border-top:' || case when o = 1 and p_titulo is null then '0' else '1px solid #ecdcc4' end || ';font-size:13px;color:#8d7867;">' || interno.html(x->>0)
         || '</td><td align="right" style="padding:9px 18px;border-top:' || case when o = 1 and p_titulo is null then '0' else '1px solid #ecdcc4' end || ';font-size:14px;font-weight:bold;color:#2a1b13;">' || interno.html(x->>1) || '</td></tr>', '' order by o), '')
    || '</table>'
  from jsonb_array_elements(p) with ordinality as t(x, o)
$$;

-- números grandes lado a lado: p = [["12","atendimentos"],["R$ 1.200","faturados"]]
create or replace function interno.email_numeros(p jsonb) returns text
language sql immutable set search_path to '' as $$
  select '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="margin:22px 0 10px;"><tr>'
    || string_agg('<td align="center" width="' || (100 / jsonb_array_length(p)) || '%" style="padding:14px 4px;background:#f7eee1;border:1px solid #ecdcc4;border-radius:14px;">'
         || '<div style="font-family:Georgia,''Times New Roman'',serif;font-size:21px;line-height:1.2;color:#8a6430;white-space:nowrap;">' || interno.html(x->>0) || '</div>'
         || '<div style="margin-top:4px;font-size:12px;line-height:1.35;color:#8d7867;">' || interno.html(x->>1) || '</div></td>'
         || (case when o < jsonb_array_length(p) then '<td width="6" style="font-size:0;">&nbsp;</td>' else '' end), '' order by o)
    || '</tr></table>'
  from jsonb_array_elements(p) with ordinality as t(x, o)
$$;

create or replace function interno.email_passos(p text[]) returns text
language sql immutable set search_path to '' as $$
  select '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="margin:8px 0 4px;">'
    || string_agg('<tr><td width="34" valign="top" style="padding:8px 0;"><div style="width:26px;height:26px;line-height:26px;border-radius:50%;background:#2a1c14;color:#f0d9a4;font-family:Georgia,serif;font-size:14px;text-align:center;">' || o || '</div></td>'
         || '<td style="padding:8px 0 8px 6px;font-size:14px;line-height:1.5;color:#4a382c;">' || x || '</td></tr>', '' order by o)
    || '</table>'
  from unnest(p) with ordinality as t(x, o)
$$;

-- ---------- modelos ----------
-- devolve {assunto, html} de cada tipo de e-mail
create or replace function interno.email_montar(p_emp uuid, p_tipo text, d jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path to '' as $$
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
      || case when e.situacao = 'teste' then interno.email_p('<span style="font-size:13px;color:#8d7867;">São 7 dias com tudo liberado, sem cartão. Se gostar, assine pelo painel em Meu plano, por Pix ou cartão.</span>') else '' end;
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
        || case when coalesce((d->>'credito_dias')::int, 0) > 0 then ', e os dias que sobravam do plano anterior viraram ' || (d->>'credito_dias') || ' dias a mais no novo.' else '.' end);
    else
      v_assunto := 'Pagamento recebido · obrigada, ' || e.nome;
      v_titulo := case when (d->>'meses')::int = 12 then 'Obrigada por mais um ano com a gente.' else 'Obrigada por mais um mês com a gente.' end;
      v_corpo := interno.email_p('Recebemos seu pagamento, ' || interno.html(v_dona) || '. Seguimos cuidando da tecnologia para você cuidar do que faz de melhor: suas clientes.');
    end if;
    v_corpo := v_corpo || interno.email_cartao(jsonb_build_array(
        jsonb_build_array('Plano', v_plano_nome || case when (d->>'meses')::int = 12 then ' · anual' else ' · mensal' end),
        jsonb_build_array('Valor pago', interno.reais((d->>'valor')::numeric)),
        jsonb_build_array('Forma', case d->>'forma' when 'pix' then 'Pix' when 'credit_card' then 'Cartão de crédito' when 'debit_card' then 'Cartão de débito' when 'manual' then 'Pagamento direto' else coalesce(nullif(d->>'forma', ''), 'Mercado Pago') end),
        jsonb_build_array('Válido até', interno.data_br((d->>'valido_ate')::date, true)),
        jsonb_build_array('Comprovante', upper(left(coalesce(d->>'cobranca', ''), 8)))), 'Seu comprovante')
      || interno.email_p('<span style="font-size:13px;color:#8d7867;">Guarde este e-mail como comprovante. O histórico completo fica no painel, em Meu plano.</span>');
    v_botao := 'Ver meu plano'; v_link := v_painel || '/plano';

  elsif p_tipo = 'vencimento' then
    v_dias := (d->>'dias')::int;
    v_assunto := case when v_dias > 0 then 'Sua assinatura vence em ' || v_dias || ' dias' else 'Sua assinatura venceu · ' || e.nome end;
    v_previa := 'Renove pelo painel em um minuto, por Pix ou cartão.';
    v_titulo := case when v_dias > 0 then 'Um lembrete carinhoso, ' || v_dona || '.' else v_dona || ', sua assinatura está em aberto.' end;
    v_corpo := case when v_dias > 0 then
        interno.email_p('A assinatura do <strong>' || interno.html(e.nome) || '</strong> vence em <strong>' || interno.data_br(coalesce(e.vence_em, interno.hoje() + v_dias)) || '</strong>. Para o app continuar recebendo agendamentos sem parar, é só renovar pelo painel.')
      else
        interno.email_p('O pagamento que venceu em <strong>' || interno.data_br(coalesce(e.vence_em, interno.hoje() + v_dias)) || '</strong> ainda não chegou. O app segue no ar por mais alguns dias, mas depois disso suas clientes não conseguem agendar.')
      end
      || interno.email_cartao(jsonb_build_array(
           jsonb_build_array('Plano', v_plano_nome || case when e.ciclo = 'anual' then ' · anual' else ' · mensal' end),
           jsonb_build_array('Valor', interno.reais(case when e.ciclo = 'anual' then interno.valor_anual(e.id, e.plano) else interno.valor_mensal(e.id, e.plano) end)),
           jsonb_build_array('Vencimento', interno.data_br(coalesce(e.vence_em, interno.hoje() + v_dias), true))))
      || interno.email_p('<span style="font-size:13px;color:#8d7867;">Se você já pagou, pode ignorar este aviso. A confirmação chega em alguns minutos.</span>');
    v_botao := 'Renovar agora'; v_link := v_painel || '/plano';

  elsif p_tipo = 'teste_acabando' then
    v_dias := (d->>'dias')::int;
    v_assunto := case when v_dias > 0 then 'Seu teste grátis acaba em ' || v_dias || ' dias' else 'Hoje é o último dia do seu teste' end;
    v_previa := 'Assine pelo painel para manter o app do ' || e.nome || ' no ar.';
    v_titulo := case when v_dias > 0 then 'Gostando do app, ' || v_dona || '?' else 'Último dia de teste, ' || v_dona || '.' end;
    v_corpo := interno.email_p('Seu teste grátis vai até <strong>' || interno.data_br(coalesce(e.teste_ate, interno.hoje() + v_dias)) || '</strong>. Para o app do <strong>' || interno.html(e.nome) || '</strong> continuar no ar, com tudo o que você já configurou, é só escolher um plano no painel.')
      || interno.email_cartao(jsonb_build_array(
           jsonb_build_array('Plano escolhido', v_plano_nome),
           jsonb_build_array('Mensal', interno.reais(interno.valor_mensal(e.id, e.plano)) || '/mês'),
           jsonb_build_array('Anual, 1º ano', interno.reais(interno.valor_anual(e.id, e.plano)) || ' · 2 meses grátis')))
      || interno.email_p('<span style="font-size:13px;color:#8d7867;">Paga por Pix ou cartão, pelo Mercado Pago. O anual pode ser parcelado em até 12x. Sem fidelidade.</span>');
    v_botao := 'Escolher meu plano'; v_link := v_painel || '/plano';

  elsif p_tipo = 'resumo_mensal' then
    v_assunto := 'Seu ' || (d->>'mes_nome') || ' no ' || e.nome;
    v_previa := coalesce(d->>'atendimentos', '0') || ' atendimentos · ' || interno.reais((d->>'faturado')::numeric) || ' faturados · ' || coalesce(d->>'novas', '0') || ' clientes novas';
    v_titulo := 'Seu ' || (d->>'mes_nome') || ', ' || v_dona || '.';
    v_corpo := interno.email_p(case when coalesce((d->>'atendimentos')::int, 0) > 0
        then 'Um resumo rapidinho de como foi o mês no <strong>' || interno.html(e.nome) || '</strong>. Cada número aqui é uma cliente bem cuidada.'
        else 'O mês foi tranquilo no app do <strong>' || interno.html(e.nome) || '</strong>. Que tal colocar o link na bio do Instagram e mandar para as clientes? Quanto mais gente conhece, mais a agenda enche sozinha.' end)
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
$$;

-- coloca um e-mail na fila (não repete o mesmo tipo+referência para o mesmo salão)
create or replace function interno.email_enfileirar(p_emp uuid, p_tipo text, p_ref text, d jsonb default '{}'::jsonb, p_para text default null)
returns uuid
language plpgsql security definer set search_path to '' as $$
declare v_para text := p_para; m jsonb; v_id uuid;
begin
  if v_para is null then
    select email into v_para from public.contas
    where empresa_id = p_emp and papel = 'admin' and email is not null and not demo order by criado_em limit 1;
  end if;
  if v_para is null or v_para !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then return null; end if;
  if exists (select 1 from public.emails where empresa_id = p_emp and tipo = p_tipo and referencia = p_ref) then return null; end if;
  m := interno.email_montar(p_emp, p_tipo, d);
  insert into public.emails (empresa_id, tipo, referencia, para, assunto, html)
  values (p_emp, p_tipo, p_ref, v_para, m->>'assunto', m->>'html')
  on conflict (empresa_id, tipo, referencia) do nothing
  returning id into v_id;
  return v_id;
exception when others then
  raise warning 'email_enfileirar(%): %', p_tipo, sqlerrm;
  return null;
end;
$$;

-- envia o que estiver na fila (cron a cada minuto)
create or replace function interno.emails_enviar(p_limite int default 20) returns integer
language plpgsql security definer set search_path to '' as $$
declare
  v_chave text; v_de text; v_resp text; r public.emails; x record; n int := 0; v_corpo jsonb;
begin
  select valor into v_chave from interno.segredos where chave = 'resend_chave';
  if coalesce(v_chave, '') = '' then return 0; end if;
  v_de := coalesce((select valor from interno.segredos where chave = 'email_remetente'), 'Tons Dellas <ola@tonsdellas.com.br>');
  v_resp := (select valor from interno.segredos where chave = 'email_responder');
  update public.emails set status = 'expirado' where status = 'pendente' and criado_em < now() - interval '3 days';

  for r in select * from public.emails where status = 'pendente' order by criado_em limit p_limite for update skip locked loop
    v_corpo := jsonb_build_object('from', v_de, 'to', jsonb_build_array(r.para), 'subject', r.assunto, 'html', r.html)
      || case when coalesce(v_resp, '') <> '' then jsonb_build_object('reply_to', v_resp) else '{}'::jsonb end;
    begin
      perform extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS', '10000');
      select status, content into x from extensions.http((
        'POST', 'https://api.resend.com/emails',
        array[extensions.http_header('Authorization', 'Bearer ' || v_chave), extensions.http_header('Idempotency-Key', r.id::text)],
        'application/json', v_corpo::text)::extensions.http_request);
      if x.status between 200 and 299 then
        update public.emails set status = 'enviado', enviado_em = now(), tentativas = tentativas + 1, erro = null,
          provedor_id = (x.content::jsonb->>'id') where id = r.id;
        n := n + 1;
      else
        update public.emails set tentativas = tentativas + 1,
          erro = left(coalesce(x.content::jsonb->>'message', x.content), 300),
          status = case when tentativas + 1 >= 5 or x.status in (401, 403, 422) then 'erro' else 'pendente' end
        where id = r.id;
        if x.status in (401, 403) then exit; end if; -- chave errada: para de tentar os outros
      end if;
    exception when others then
      update public.emails set tentativas = tentativas + 1, erro = left(sqlerrm, 300),
        status = case when tentativas + 1 >= 5 then 'erro' else 'pendente' end where id = r.id;
    end;
  end loop;
  return n;
end;
$$;

-- ---------- gatilhos ----------
-- boas-vindas quando nasce a conta da dona
create or replace function interno.email_boas_vindas() returns trigger
language plpgsql security definer set search_path to '' as $$
begin
  if new.papel = 'admin' and not new.demo and new.empresa_id is not null and new.email is not null
     and not exists (select 1 from public.contas c where c.empresa_id = new.empresa_id and c.papel = 'admin' and c.id <> new.id) then
    perform interno.email_enfileirar(new.empresa_id, 'boas_vindas', 'conta-' || new.id, '{}'::jsonb, new.email);
  end if;
  return new;
end;
$$;
drop trigger if exists contas_email_boas_vindas on public.contas;
create trigger contas_email_boas_vindas after insert on public.contas
  for each row execute function interno.email_boas_vindas();

-- comprovante quando uma cobrança é paga
-- (roda antes de cobranca_paga atualizar a empresa, então e.* ainda é o estado anterior)
create or replace function interno.email_cobranca_paga() returns trigger
language plpgsql security definer set search_path to '' as $$
declare e public.empresas; v_motivo text; v_credito int := 0;
begin
  if new.status = 'paga' and old.status is distinct from 'paga' then
    select * into e from public.empresas where id = new.empresa_id;
    if not exists (select 1 from public.cobrancas c where c.empresa_id = new.empresa_id and c.status = 'paga' and c.id <> new.id) then
      v_motivo := 'primeiro';
    elsif e.plano is distinct from new.plano then
      v_motivo := 'troca';
      if e.vence_em is not null and new.valido_ate is not null then
        v_credito := greatest(0, new.valido_ate - (interno.hoje() + make_interval(months => coalesce(new.meses, 1)))::date);
      end if;
    else
      v_motivo := 'renovacao';
    end if;
    perform interno.email_enfileirar(new.empresa_id, 'pagamento', 'cobranca-' || new.id, jsonb_build_object(
      'motivo', v_motivo, 'plano', new.plano, 'valor', new.valor, 'meses', coalesce(new.meses, 1),
      'forma', new.forma, 'valido_ate', new.valido_ate, 'cobranca', new.id, 'credito_dias', v_credito));
  end if;
  return new;
end;
$$;
drop trigger if exists cobrancas_email_paga on public.cobrancas;
create trigger cobrancas_email_paga after update of status on public.cobrancas
  for each row execute function interno.email_cobranca_paga();

-- lembretes diários: vencimento chegando, vencido, teste acabando; e o resumo do mês no dia 1
create or replace function interno.emails_diarios() returns integer
language plpgsql security definer set search_path to '' as $$
declare e public.empresas; v_hoje date := interno.hoje(); n int := 0; v_ini timestamptz; v_fim timestamptz; v_mes date; d jsonb; v_antes int;
begin
  -- quem paga: tem pelo menos uma cobrança paga
  for e in select x.* from public.empresas x
           where x.situacao in ('ativa', 'atrasada') and x.vence_em is not null
             and exists (select 1 from public.cobrancas c where c.empresa_id = x.id and c.status = 'paga') loop
    v_antes := (case when e.ciclo = 'anual' then 7 else 3 end);
    if e.situacao = 'ativa' and e.vence_em - v_hoje = v_antes then
      if interno.email_enfileirar(e.id, 'vencimento', 'antes-' || e.vence_em, jsonb_build_object('dias', e.vence_em - v_hoje)) is not null then n := n + 1; end if;
    elsif e.vence_em = v_hoje - 1 then
      if interno.email_enfileirar(e.id, 'vencimento', 'depois-' || e.vence_em, jsonb_build_object('dias', 0)) is not null then n := n + 1; end if;
    end if;
  end loop;

  for e in select * from public.empresas where situacao = 'teste' and teste_ate in (v_hoje, v_hoje + 2) loop
    if interno.email_enfileirar(e.id, 'teste_acabando', 'teste-' || e.teste_ate || '-' || (e.teste_ate - v_hoje),
         jsonb_build_object('dias', e.teste_ate - v_hoje)) is not null then n := n + 1; end if;
  end loop;

  if extract(day from v_hoje) = 1 then
    v_mes := (v_hoje - interval '1 month')::date;
    v_ini := (date_trunc('month', v_mes)::timestamp) at time zone 'America/Fortaleza';
    v_fim := (date_trunc('month', v_hoje)::timestamp) at time zone 'America/Fortaleza';
    for e in select * from public.empresas where situacao = 'ativa' and ativa loop
      d := jsonb_build_object(
        'mes_nome', interno.mes_br(v_mes), 'mes_num', extract(month from v_mes)::int, 'mes_atual', interno.mes_br(v_hoje),
        'atendimentos', (select count(*) from public.agendamentos a where a.empresa_id = e.id and not a.demo and a.status = 'concluido' and a.inicio >= v_ini and a.inicio < v_fim),
        'faturado', (select coalesce(sum(a.valor), 0) from public.agendamentos a where a.empresa_id = e.id and not a.demo and a.status = 'concluido' and a.inicio >= v_ini and a.inicio < v_fim),
        'novas', (select count(*) from (select a.cliente_celular from public.agendamentos a where a.empresa_id = e.id and not a.demo and a.status = 'concluido'
                    group by a.cliente_celular having min(a.inicio) >= v_ini and min(a.inicio) < v_fim) z),
        'pelo_app', (select count(*) from public.agendamentos a where a.empresa_id = e.id and not a.demo and a.criado_por = 'cliente' and a.criado_em >= v_ini and a.criado_em < v_fim),
        'visitas', (select count(distinct (v.dia, v.visitante)) from public.visitas v where v.empresa_id = e.id and v.dia >= date_trunc('month', v_mes)::date and v.dia < date_trunc('month', v_hoje)::date),
        'proximos', (select count(*) from public.agendamentos a where a.empresa_id = e.id and not a.demo and a.status in ('aguardando_sinal', 'aguardando_confirmacao', 'confirmado')
                       and a.inicio >= now() and a.inicio < ((date_trunc('month', v_hoje) + interval '1 month')::timestamp at time zone 'America/Fortaleza')));
      if interno.email_enfileirar(e.id, 'resumo_mensal', to_char(v_mes, 'YYYY-MM'), d) is not null then n := n + 1; end if;
    end loop;
  end if;
  return n;
end;
$$;

-- ---------- Master ----------
create or replace function public.master_email_info(p_token text) returns jsonb
language plpgsql security definer set search_path to '' as $$
declare m public.contas;
begin
  m := interno.so_master(p_token);
  return jsonb_build_object(
    'configurado', exists (select 1 from interno.segredos where chave = 'resend_chave' and coalesce(valor, '') <> ''),
    'remetente', coalesce((select valor from interno.segredos where chave = 'email_remetente'), 'Tons Dellas <ola@tonsdellas.com.br>'),
    'responder', coalesce((select valor from interno.segredos where chave = 'email_responder'), m.email),
    'meu_email', m.email,
    'enviados_30d', (select count(*) from public.emails where status = 'enviado' and enviado_em > now() - interval '30 days'),
    'pendentes', (select count(*) from public.emails where status = 'pendente'),
    'erros', (select count(*) from public.emails where status = 'erro' and criado_em > now() - interval '30 days'),
    'ultimos', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'empresa', p.nome, 'tipo', x.tipo, 'para', x.para,
        'assunto', x.assunto, 'status', x.status, 'erro', x.erro, 'criado_em', x.criado_em, 'enviado_em', x.enviado_em) order by x.criado_em desc)
      from (select * from public.emails order by criado_em desc limit 40) x left join public.empresas p on p.id = x.empresa_id), '[]'::jsonb));
end;
$$;

create or replace function public.master_email_salvar(p_token text, p jsonb) returns jsonb
language plpgsql security definer set search_path to '' as $$
declare m public.contas; v text;
begin
  m := interno.so_master(p_token);
  v := btrim(coalesce(p->>'chave', ''));
  if v <> '' then
    if v !~ '^re_[A-Za-z0-9_]{10,}$' then return jsonb_build_object('ok', false, 'erro', 'Essa não parece uma chave do Resend. Ela começa com re_.'); end if;
    insert into interno.segredos (chave, valor) values ('resend_chave', v) on conflict (chave) do update set valor = excluded.valor;
  end if;
  if p ? 'remetente' then
    v := btrim(coalesce(p->>'remetente', ''));
    if v !~ '^[^<>]{2,60} <[^@\s<>]+@tonsdellas\.com\.br>$' then
      return jsonb_build_object('ok', false, 'erro', 'Use o formato: Tons Dellas <ola@tonsdellas.com.br>');
    end if;
    insert into interno.segredos (chave, valor) values ('email_remetente', v) on conflict (chave) do update set valor = excluded.valor;
  end if;
  if p ? 'responder' then
    v := lower(btrim(coalesce(p->>'responder', '')));
    if v !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then return jsonb_build_object('ok', false, 'erro', 'Confira o e-mail para respostas.'); end if;
    insert into interno.segredos (chave, valor) values ('email_responder', v) on conflict (chave) do update set valor = excluded.valor;
  end if;
  if p->>'remover' = 'chave' then delete from interno.segredos where chave = 'resend_chave'; end if;
  return jsonb_build_object('ok', true);
end;
$$;

-- exemplo de dados para prévia e teste
create or replace function interno.email_exemplo(p_emp uuid, p_tipo text) returns jsonb
language sql stable security definer set search_path to '' as $$
  select case p_tipo
    when 'pagamento' then jsonb_build_object('motivo', 'renovacao', 'plano', e.plano, 'valor', coalesce(interno.valor_mensal(e.id, e.plano), 119),
      'meses', 1, 'forma', 'pix', 'valido_ate', interno.hoje() + 30, 'cobranca', gen_random_uuid())
    when 'vencimento' then jsonb_build_object('dias', 3)
    when 'teste_acabando' then jsonb_build_object('dias', 2)
    when 'resumo_mensal' then jsonb_build_object('mes_nome', interno.mes_br((interno.hoje() - interval '1 month')::date),
      'mes_num', extract(month from interno.hoje() - interval '1 month')::int, 'mes_atual', interno.mes_br(interno.hoje()),
      'atendimentos', 64, 'faturado', 7840, 'novas', 11, 'pelo_app', 38, 'visitas', 412, 'proximos', 23)
    else '{}'::jsonb end
  from public.empresas e where e.id = p_emp
$$;

create or replace function public.master_email_previa(p_token text, p_tipo text, p_empresa uuid default null) returns jsonb
language plpgsql security definer set search_path to '' as $$
declare v_emp uuid := p_empresa; m jsonb;
begin
  perform interno.so_master(p_token);
  if v_emp is null then select id into v_emp from public.empresas order by criado_em limit 1; end if;
  m := interno.email_montar(v_emp, p_tipo, interno.email_exemplo(v_emp, p_tipo));
  return m;
end;
$$;

create or replace function public.master_email_teste(p_token text, p_tipo text, p_empresa uuid default null) returns jsonb
language plpgsql security definer set search_path to '' as $$
declare mm public.contas; v_emp uuid := p_empresa; v_id uuid; r public.emails;
begin
  mm := interno.so_master(p_token);
  if not exists (select 1 from interno.segredos where chave = 'resend_chave' and coalesce(valor, '') <> '') then
    return jsonb_build_object('ok', false, 'erro', 'Cole primeiro a chave do Resend.');
  end if;
  if v_emp is null then select id into v_emp from public.empresas order by criado_em limit 1; end if;
  v_id := interno.email_enfileirar(v_emp, p_tipo, 'teste-' || gen_random_uuid(), interno.email_exemplo(v_emp, p_tipo), mm.email);
  if v_id is null then return jsonb_build_object('ok', false, 'erro', 'Não foi possível montar o e-mail.'); end if;
  update public.emails set assunto = '[Teste] ' || assunto where id = v_id;
  perform interno.emails_enviar(5);
  select * into r from public.emails where id = v_id;
  return jsonb_build_object('ok', r.status = 'enviado', 'status', r.status, 'para', r.para,
    'erro', case when r.status <> 'enviado' then coalesce(r.erro, 'Ainda na fila. Confira em alguns minutos.') end);
end;
$$;

-- domínio no Resend: ver registros de DNS e pedir verificação
create or replace function public.master_email_dominio(p_token text, p_acao text default 'ver') returns jsonb
language plpgsql security definer set search_path to '' as $$
declare v_chave text; x record; l jsonb; v_id text; dom jsonb;
begin
  perform interno.so_master(p_token);
  select valor into v_chave from interno.segredos where chave = 'resend_chave';
  if coalesce(v_chave, '') = '' then return jsonb_build_object('ok', false, 'erro', 'Cole primeiro a chave do Resend.'); end if;
  perform extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS', '10000');
  select status, content into x from extensions.http(('GET', 'https://api.resend.com/domains',
    array[extensions.http_header('Authorization', 'Bearer ' || v_chave)], null, null)::extensions.http_request);
  if (x.status = 401 or x.status = 403) and x.content like '%restricted_api_key%' then
    return jsonb_build_object('ok', false, 'erro', 'Essa chave do Resend só tem permissão para enviar. Para eu cadastrar o domínio, crie outra chave em API Keys com a permissão "Full access" e cole no lugar desta.');
  end if;
  if x.status = 401 or x.status = 403 then return jsonb_build_object('ok', false, 'erro', 'O Resend recusou a chave. Crie uma nova chave com "Full access" e cole de novo.'); end if;
  if x.status >= 300 then return jsonb_build_object('ok', false, 'erro', 'O Resend não respondeu (código ' || x.status || ').'); end if;
  l := x.content::jsonb->'data';
  select z->>'id' into v_id from jsonb_array_elements(coalesce(l, '[]'::jsonb)) z where z->>'name' = 'tonsdellas.com.br' limit 1;
  if v_id is null and p_acao in ('criar', 'verificar') then
    select status, content into x from extensions.http(('POST', 'https://api.resend.com/domains',
      array[extensions.http_header('Authorization', 'Bearer ' || v_chave)], 'application/json',
      jsonb_build_object('name', 'tonsdellas.com.br', 'region', 'sa-east-1')::text)::extensions.http_request);
    if x.status >= 300 then return jsonb_build_object('ok', false, 'erro', left(coalesce(x.content::jsonb->>'message', x.content), 200)); end if;
    v_id := x.content::jsonb->>'id';
  end if;
  if v_id is null then return jsonb_build_object('ok', true, 'existe', false); end if;
  if p_acao = 'verificar' then
    perform extensions.http(('POST', 'https://api.resend.com/domains/' || v_id || '/verify',
      array[extensions.http_header('Authorization', 'Bearer ' || v_chave)], 'application/json', '{}')::extensions.http_request);
  end if;
  select status, content into x from extensions.http(('GET', 'https://api.resend.com/domains/' || v_id,
    array[extensions.http_header('Authorization', 'Bearer ' || v_chave)], null, null)::extensions.http_request);
  dom := x.content::jsonb;
  return jsonb_build_object('ok', true, 'existe', true, 'status', dom->>'status',
    'registros', coalesce((select jsonb_agg(jsonb_build_object('tipo', r->>'type', 'nome', r->>'name', 'valor', r->>'value',
       'prioridade', r->>'priority', 'status', r->>'status')) from jsonb_array_elements(dom->'records') r), '[]'::jsonb));
end;
$$;

revoke all on function public.master_email_info(text), public.master_email_salvar(text, jsonb), public.master_email_previa(text, text, uuid),
  public.master_email_teste(text, text, uuid), public.master_email_dominio(text, text) from public;
grant execute on function public.master_email_info(text), public.master_email_salvar(text, jsonb), public.master_email_previa(text, text, uuid),
  public.master_email_teste(text, text, uuid), public.master_email_dominio(text, text) to anon, authenticated;

select cron.unschedule(jobid) from cron.job where jobname in ('emails-enviar', 'emails-diarios');
select cron.schedule('emails-enviar', '* * * * *', 'select interno.emails_enviar()');
select cron.schedule('emails-diarios', '17 12 * * *', 'select interno.emails_diarios()');

-- pagamento recebido por fora (Pix direto, dinheiro): vira uma cobrança paga de verdade,
-- assim entra na receita do Master e a dona recebe o comprovante por e-mail
create or replace function interno.pagamento_manual(p_emp uuid, p_meses int) returns void
language plpgsql security definer set search_path to '' as $$
declare e public.empresas; v_id uuid; v_valor numeric;
begin
  select * into e from public.empresas where id = p_emp;
  v_valor := case when p_meses = 12 then interno.valor_anual(e.id, e.plano) else interno.valor_mensal(e.id, e.plano) end;
  v_valor := coalesce(nullif(v_valor, 0), (select case when p_meses = 12 then coalesce(preco_anual, preco * 10) else preco end from public.planos where codigo = e.plano));
  insert into public.cobrancas (empresa_id, plano, valor, status, meses)
  values (e.id, e.plano, v_valor, 'pendente', p_meses) returning id into v_id;
  perform interno.cobranca_paga(v_id, null, 'manual');
end;
$$;

create or replace function pg_temp.trocar(p_fn regprocedure, p_de text, p_para text) returns void language plpgsql as $t$
declare d text := pg_get_functiondef(p_fn);
begin if position(p_de in d)=0 then raise exception 'trecho não encontrado em %: %', p_fn, left(p_de,80); end if;
execute replace(d, p_de, p_para); end; $t$;

select pg_temp.trocar('public.master_empresa_acao(text,uuid,jsonb)'::regprocedure,
$a$  elsif v_acao = 'pago_anual' then
    update public.empresas set situacao = 'ativa', ativa = true, ciclo = 'anual', anual_promo_usado = true,
      vence_em = (greatest(coalesce(vence_em, v_hoje), v_hoje) + interval '12 months')::date, atualizado_em = now()
    where id = e.id returning * into e;
  elsif v_acao = 'pago_mensal' then
    update public.empresas set situacao = 'ativa', ativa = true, ciclo = 'mensal',
      vence_em = (greatest(coalesce(vence_em, v_hoje), v_hoje) + interval '1 month')::date, atualizado_em = now()
    where id = e.id returning * into e;$a$,
$b$  elsif v_acao in ('pago_anual', 'pago_mensal') then
    perform interno.pagamento_manual(e.id, case when v_acao = 'pago_anual' then 12 else 1 end);
    select * into e from public.empresas where id = e.id;$b$);
