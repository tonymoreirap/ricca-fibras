// Public marker is not a credential. Real Master token lives only in HttpOnly cookie.
export const MASTER_MARKER="__tons_master_cookie_v53__";
export const LOGIN_RPC=new Set(["admin_entrar","admin_mfa_confirmar","admin_primeiro_acesso","admin_entrar_passe","google_entrar"]);
export const MASTER_RPC=new Set(["admin_agendar","admin_agendar_com","admin_arquivo_salvar","admin_cliente_convite","admin_cliente_salvar","admin_concluir_passados","admin_confirmacoes","admin_conta_confirmar","admin_curso","admin_curso_novas","admin_despesa_excluir","admin_despesa_salvar","admin_despesas","admin_empresa_salvar","admin_equipe","admin_equipe_acesso","admin_equipe_comissao","admin_equipe_salvar","admin_inscricao_status","admin_liberar_senha","admin_limpar_exemplos","admin_mensalidade","admin_mensalidade_ciclo","admin_mensalidade_info","admin_mensalidade_verificar","admin_meu_plano","admin_painel","admin_profissional_salvar","admin_promocao_excluir","admin_promocao_salvar","admin_promocao_visivel","admin_promocoes","admin_push_remover","admin_push_salvar","admin_push_teste","admin_resultados","admin_servico_excluir","admin_servico_mover","admin_servico_salvar","admin_servico_visivel","admin_servicos","admin_status","admin_turma_salvar","admin_visitas","master_cobranca_info","master_cobranca_salvar","master_comercial_eventos","master_comercial_perfis","master_comercial_verificacao","master_contatos","master_email_dominio","master_email_info","master_email_previa","master_email_salvar","master_email_teste","master_empresa_acao","master_empresa_plano","master_empresa_salvar","master_empresas","master_growth","master_growth_canais","master_growth_crm","master_growth_historico","master_growth_resumo","master_importacao_desfazer","master_importacoes","master_importar","master_mfa_ativar","master_mfa_iniciar","master_mfa_status","master_novo_acesso","master_painel","master_planos_salvar","master_security_status","master_governanca_status","master_governanca_recuperacao","master_governanca_caso","master_governanca_caso_status","master_mp_webhook_status","master_mp_webhook_config","master_visitas"]);
export function allowedOrigin(origin,host,site,development=false) {
 if(typeof origin!=="string"||typeof host!=="string"||!host||!/^[a-z0-9.-]+(?::[0-9]+)?$/i.test(host))return false;
 if(site&&site!=="same-origin")return false;
 if(origin==="https://"+host)return true;
 return development&&/^localhost(?::[0-9]+)?$|^127\.0\.0\.1(?::[0-9]+)?$|^[a-z0-9-]+\.localhost(?::[0-9]+)?$/i.test(host)&&origin==="http://"+host;
}
export function sanitizeArgs(args) {
 if(!args||typeof args!=="object"||Array.isArray(args)||Object.prototype.hasOwnProperty.call(args,"p_token")||Object.keys(args).some(k=>!/^p(?:_[a-z0-9_]+)?$/.test(k)))return null;
 return {...args};
}
