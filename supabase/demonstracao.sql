-- Salão de demonstração (demo.tonsdellas.com.br): a visitante percorre o app como cliente,
-- mas nenhum horário é reservado e nenhuma conta é criada.
-- Aplicar uma vez. Idempotente.

insert into public.empresas (slug, nome, plano, situacao, ativa, origem, paleta, modulos, nota_master, config)
select 'demo', 'Studio Demo', 'salao', 'ativa', true, 'master', 'lavanda',
       '{"agenda": true, "promocoes": false, "curso": false, "rede": false, "natal": false}'::jsonb,
       'Salão de demonstração do site. Não reserva horários de verdade.',
       jsonb_build_object(
         'demonstracao', true,
         'ola', 'Olá, seja bem-vinda',
         'titulo', 'Studio Demo: unhas com a sua cara.',
         'frase', 'Este é um salão de exemplo do Tons Dellas. Escolha um serviço e experimente o agendamento.',
         'contato', 'Equipe Demo',
         'instagram', 'tonsdellas.app',
         'agenda', jsonb_build_object('sinal', false, 'cancelar_horas', 2))
where not exists (select 1 from public.empresas where slug = 'demo');

-- um gatilho já cria uma profissional com o nome do contato (ou do salão): vira a "Bia"
update public.equipe q set nome = 'Bia'
from public.empresas e where e.slug = 'demo' and q.empresa_id = e.id and q.nome in ('Studio Demo', 'Equipe Demo');

insert into public.equipe (empresa_id, nome, ordem, ativo)
select e.id, 'Camila', 1, true from public.empresas e
where e.slug = 'demo' and not exists (select 1 from public.equipe q where q.empresa_id = e.id and q.nome = 'Camila');

insert into public.horario_funcionamento (empresa_id, dia_semana, abre, fecha)
select e.id, d, '09:00', '19:00'
from public.empresas e, generate_series(1, 6) as d
where e.slug = 'demo' and not exists (select 1 from public.horario_funcionamento h where h.empresa_id = e.id);

insert into public.servicos_agenda (empresa_id, codigo, nome, valor, duracao_min, sinal_pct, ativo, ordem, ciclo_dias, descricao, icone, visivel, destaque, selo)
select e.id, x.codigo, x.nome, x.valor, x.dur, x.sinal, true, x.ordem, x.ciclo, x.descr, x.icone, true, x.destaque, x.selo
from public.empresas e,
     (values
       ('demo-fibra', 'Alongamento em fibra', 170::numeric, 120, 20::numeric, 1, 25, 'Unhas longas, finas e resistentes, com aparência natural.', 'fibra', true, 'Mais pedido'),
       ('demo-manutencao', 'Manutenção', 130::numeric, 90, 20::numeric, 2, 25, 'Preenchimento do crescimento e reforço da estrutura.', 'manutencao', false, null),
       ('demo-gel', 'Esmaltação em gel', 70::numeric, 60, 20::numeric, 3, 21, 'Brilho e cor que duram semanas.', 'gel', false, null),
       ('demo-sobrancelha', 'Design de sobrancelhas', 45::numeric, 30, 20::numeric, 4, 30, 'Desenho que valoriza o seu olhar.', 'sobrancelha', false, null)
     ) as x(codigo, nome, valor, dur, sinal, ordem, ciclo, descr, icone, destaque, selo)
where e.slug = 'demo'
on conflict (empresa_id, codigo) do nothing;

-- Agendar: no salão de demonstração, devolve um aviso e não grava nada
create or replace function public.agendar_com(p_servico text, p_inicio timestamp with time zone, p_nome text, p_celular text, p_senha text, p_token text, p_profissional uuid)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  v public.contas; v_token text; v_erro text; v_reg public.agendamentos;
  v_cel text := interno.celular(p_celular); v_sem_sessao boolean := false; v_hist boolean;
  v_autenticada boolean := false; v_status text; v_cobra boolean;
begin
  if coalesce((select e.config->>'demonstracao' from public.empresas e where e.id = interno.empresa_atual()), '') = 'true' then
    return jsonb_build_object('ok', false, 'demo', true,
      'erro', 'Este é um salão de demonstração: o caminho é o mesmo do app real, mas nenhum horário foi reservado. Para ter o app do seu salão, crie o seu grátis por 7 dias.');
  end if;

  if coalesce(p_token, '') <> '' then
    select c.* into v from public.sessoes s join public.contas c on c.id = s.conta_id
    where s.token_hash = interno.hash(p_token) and s.expira_em > now() and c.papel = 'cliente';
    v_autenticada := v.id is not null;
  end if;

  if v.id is null then
    if v_cel is null then return jsonb_build_object('ok', false, 'erro', 'Celular inválido.'); end if;
    select * into v from public.contas where papel = 'cliente' and celular = v_cel;
    if found and v.senha_hash is not null then
      v_erro := interno.senha_ok(v, p_senha);
      if v_erro is not null then
        return jsonb_build_object('ok', false, 'erro', 'Esse celular já tem conta. ' || v_erro, 'tem_conta', true);
      end if;
      v_token := interno.nova_sessao(v.id, 90);
      v_autenticada := true;
    elsif found then
      v_sem_sessao := true;
    else
      v_hist := interno.tem_historico(v_cel);
      insert into public.contas (papel, nome, celular, senha_hash)
      values ('cliente', btrim(p_nome), v_cel, interno.senha_hash(p_senha)) returning * into v;
      if v_hist then perform interno.marcar_confirmacao(v.id); end if;
      v_token := interno.nova_sessao(v.id, 90);
    end if;
  end if;

  v_cobra := interno.cobra_sinal()
    and coalesce((select s.sinal_pct from public.servicos_agenda s where s.codigo = p_servico), 0) > 0;
  v_status := case
    when v_cobra then 'aguardando_sinal'
    when v_autenticada and interno.cliente_confiavel(v.id) then 'confirmado'
    else 'aguardando_confirmacao' end;

  v_reg := interno.inserir_agendamento_eq(p_servico, p_inicio, coalesce(nullif(btrim(p_nome), ''), v.nome), v.celular, v.id,
                                          'cliente', v_status, p_profissional);
  return jsonb_build_object('ok', true, 'token', v_token, 'nome', v.nome, 'sem_sessao', v_sem_sessao,
    'agendamento', interno.json_agendamento(v_reg));
end;
$function$;
