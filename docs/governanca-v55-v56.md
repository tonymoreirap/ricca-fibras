# Tons Dellas — V5.5 e V5.6: procedimentos operacionais
## V5.5 — Recuperação
Estado inicial: evidência de backup e restauração não verificada. A central não cria backups e não é ferramenta de restauração.
1. Verificar plano, retenção, data e disponibilidade dos backups em https://supabase.com/dashboard/project/tgqtmklnnpgvitnbkjnt/database/backups . Não contratar plano sem aprovação.
2. Para cópia independente, usar exportação PostgreSQL consistente por canal administrativo autorizado, incluindo esquemas, funções, dados, extensões e permissões necessárias. Proteger com criptografia, acesso mínimo, inventário e retenção aprovada; nunca enviar dumps, senhas, tokens ou dados pessoais para GitHub, logs ou chat.
3. Verificar separadamente os objetos de Storage e os arquivos armazenados no banco. O backup de banco não inclui os objetos da API Storage. Manter cópia criptografada de objetos quando existirem.
4. Registrar versão do código, migrações e configuração de infraestrutura; credenciais apenas no gerenciador seguro existente.
5. Restaurar em projeto isolado, sem apontar DNS ou produção; desativar envios de email, cobrança, cron financeiro e integrações externas no ambiente restaurado antes de permitir execução. Validar integridade, isolamento dos salões, login, agendamento e cobranças simuladas.
6. Registrar evidência no Master somente após verificar resultado. Medir RPO (perda de dados) e RTO (tempo de recuperação); metas propostas 24h e 4h, não garantidas. Validar periodicidade e custo com responsável.
7. Em incidente, preservar evidências, avaliar impacto, suspender alterações concorrentes, decidir recuperação com responsável e conferir consistência financeira antes de reabrir. Rollback Vercel não recupera banco; nunca reverter banco de produção automaticamente.
Referência: https://supabase.com/docs/guides/platform/backups

## V5.6 — Privacidade
- Receber demandas pelo canal de contato publicado ou pelo salão controlador. Registrar somente protocolo interno, categoria, canal, prazo e estado na central. Dados pessoais e prova de identidade permanecem em canal restrito separado, não no protocolo.
- Confirmar identidade e legitimidade de representação; não solicitar senha ou códigos MFA. Responder com entrega segura, sem dados de terceiros. Encaminhar ao controlador quando necessário.
- Para confirmação e acesso, resposta simplificada imediata ou declaração completa até 15 dias conforme art. 19 da LGPD. Outros prazos variam conforme direito, regulamentação e caso. Não usar prazo único automático. Registrar justificativa de eventual negativa e informar recurso/canais.
- Exclusão/anônimização: verificar obrigações legais, dados de terceiros, backups e retenção; aprovar e testar operação antes de executar. Não apagar automaticamente ao concluir protocolo.
- Revisar bases legais, política de retenção por categoria, contratos com operadores/suboperadores, transferências internacionais e canal do responsável. Aprovação jurídica/operacional pendente. Não se trata de certificação LGPD.
- Incidentes: registrar data de conhecimento, escopo, contenção, risco e decisões em registro restrito; coordenar com controlador. Quando houver risco ou dano relevante, observar comunicação à ANPD e titulares em três dias úteis, conforme Resolução CD/ANPD 15/2024, ressalvadas regras específicas.
- Revisar permissões e rotinas existentes, manter dados mínimos e excluir com aprovação. Não ativar novas purgas nesta entrega.
Referências:
https://www.gov.br/anpd/pt-br/assuntos/titular-de-dados-1/direito-dos-titulares
https://www.gov.br/anpd/pt-br/canais_atendimento/agente-de-tratamento/comunicado-de-incidente-de-seguranca-cis
