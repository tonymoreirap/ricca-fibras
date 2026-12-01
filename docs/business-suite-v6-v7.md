# Central de crescimento — primeira entrega integrada V6/V7
- CRM e recuperação: clientes reais, histórico concluído, faixa de inatividade, reserva futura e autorização comercial declarada pelo administrador. A confirmação no sistema não substitui a evidência externa de autorização. Sem disparo automático.
- Estoque: cadastro e movimentos atômicos, sem saldo negativo. Sem baixa automática ou apuração contábil.
- Lista de espera: pedido e acompanhamento manual, sem reserva automática.
- Pacotes: controle de vendas confirmadas externamente e consumo de sessões vinculadas a atendimentos elegíveis. Não cria cobrança nem altera caixa ou valor do agendamento; evitar duplicar receitas. Não inclui catálogo de venda online.
- Avaliação: uma nota por atendimento concluído, somente cliente elegível, resultados privados agregados.
- Vitrine: opt-in do salão; nome comercial, localidade, categoria e endereço do app. Sem notas públicas, ranking ou pagamento intermediado.
- Radar Master: receita anualizada estimada, salões sem agendamento criado em 30 dias, distribuição dos salões optantes, fila financeira.
- Radar do salão: regras determinísticas, não IA generativa.
## Não concluído
Backup real e restauração isolada, proteção HttpOnly de outros perfis, confirmação de pagamento real, programa de pontos e recompensas, indicações, portfólio com autorização de imagem, consumo automático por serviço, encaixe automático, venda e conciliação online de pacotes, custo/lucro por serviço integrado, avaliações públicas moderadas, gestão multiunidade e notificações automáticas adicionais. Módulos novos não alteram valores ou regras dos planos atuais nesta entrega.
## Testes
Os testes SQL em supabase/tests/business_suite_v6_test.sql devem rodar apenas em transação com rollback e banco isolado sempre que possível. Validam o caminho básico com dois salões, estoque negativo, consentimento, espera, resgate único, avaliação do próprio atendimento e publicação opt-in. Testar no navegador com perfil admin e cliente antes de considerar a entrega homologada.
## Reversão
Reverter o commit de frontend ou deployment pela esteira existente. As tabelas e funções aditivas permanecem para preservar registros; não usar DROP em produção.