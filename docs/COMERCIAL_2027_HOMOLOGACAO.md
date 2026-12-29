# Comercial 2027 — homologação e rollback
Base main: 9a144364823e452586ca2d6604d01fdadd5c2795.
Supabase: tgqtmklnnpgvitnbkjnt. Vercel: tonsdellas / prj_EHbnomcRs5MMIlIAxouy5dtZpPbE.
## Ordem de implantação
1. Aprovar CI da PR (build e regressão). Não mesclar enquanto checkout real de teste e revisão SQL estiverem pendentes.
2. Homologar a migração em banco separado. A execução isolada usa PostgreSQL PGlite 0.6.4 e um stub de Mercado Pago sem chamadas externas. Executar com `npm install --no-save --package-lock=false @electric-sql/pglite@0.6.4` e `node scripts/homologacao-comercial-2027.mjs`. Não são credenciais nem pagamentos reais.
3. Validar integração Mercado Pago sandbox, com conta de teste, preço BRL, Pix e cartão; não confirmar pagamento real. Validar isolamento, sessão e OTP real do cadastro em ambiente não produtivo.
4. Confirmar 3 aliases da Vercel e ponto de retorno. Aplicar migração em transação e publicar frontend apenas após testes. O workflow de main promove automaticamente; manter PR em draft até a aprovação.
5. Testar site, cadastro, checkout, área do salão, webhook e assinaturas anteriores.
## Regras
Preço de renovação anterior preservado por empresa/plano; preço promocional adquirido por checkout emitido dentro do prazo e pago conforme a preferência, com expiração limitada a 01/02/2027 00:00 de Fortaleza. O benefício segue o plano em continuidade, incluindo a carência vigente de sete dias. Teste não reserva o preço. Teste de 15 dias para novos cadastros elegíveis; não alterar testes já concedidos. Mantidos os ciclos anuais 10/11 mensalidades e extras. 
## Rollback
Antes de liberar novas contratações: reverter o deployment para a versão anterior confirmada nos três aliases, restaurar funções e preços via supabase/rollback/comercial_precos_2027_rollback.sql em transação. Depois de qualquer venda nova: não executar rollback integral; preservar os contratos, cobranças e pagamentos; aplicar correção progressiva no banco e voltar exclusivamente o frontend se necessário. 
## Evidência local
16 verificações passaram no PostgreSQL isolado, incluindo 31/01 e 01/02, teste de 15 dias, contratação imediata, preço no payload, renovação promocional, perda da promoção após suspensão e ciclo anual. Não equivale à homologação Mercado Pago real.

## Evidências externas — 29/12/2026
- Conta vendedor de teste confirmada por API; 5 preferências sandbox aceitas: R$ 49,90, R$ 119,90, R$ 199,90, R$ 499,00 anual e R$ 59,90 pós-campanha. Execução 52581436675. Conta de teste lista cartões ativos, mas não Pix.
- Consulta GET ao catálogo de meios da conta real: Pix, Mastercard, Visa, Elo e Amex ativos. Nenhum pagamento executado.
- Checkout real avulso de homologação, com dados fictícios, sem vínculo a cliente, expiração de oito minutos e callbacks neutros: interface exibiu R$ 49,90, Pix e novo cartão. Preferência 226527732-eec55a13-e310-418b-b153-ca4df5b82f92. A página foi fechada sem pressionar Pagar. Nenhuma cobrança persistida no Tons Dellas.
- A confirmação de pagamento ponta a ponta não foi realizada, por não efetuar cobrança. Validação de valores e meios de pagamento concluída, complementando testes SQL.
