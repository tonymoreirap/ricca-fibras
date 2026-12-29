import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const read=p=>readFileSync(new URL('../'+p,import.meta.url),'utf8');
test('recovery: tenant, existing verified identity, bounded attempts, one-time challenge and session revocation',()=>{
 const sql=read('supabase/cliente_recuperacao_v911.sql');
 for(const x of ["empresa_id=emp and papel='cliente'","google_sub is not null and lower(google_email)=em","x.tentativas>=5","x.expira_em<=now()","x.usado_em is not null","x.identidade_hash is distinct from","delete from public.sessoes where conta_id=v.id","revoke all on interno.cliente_recuperacao_v911","enable row level security"])assert.ok(sql.includes(x),x);
 const ui=read('components/RecoverAccess.jsx');assert.ok(ui.includes('cliente_recuperar_solicitar_v911'));assert.ok(ui.includes('cliente_recuperar_confirmar_v911'));
});
test('premium routes integrate existing data and keep booking validation',()=>{
 const c=read('app/cliente/page.jsx'), b=read('components/Agendamento.jsx'), a=read('app/admin/page.jsx'), e=read('components/comercial/ExperienceClient.jsx');
 assert.ok(c.includes('cliente-atalhos'));assert.ok(c.includes('ativos'));
 assert.ok(b.includes('td-stepper'));assert.ok(b.includes('vagasVisiveis'));assert.ok(b.includes('rpc(equipe.length ? "agendar_com" : "agendar"'));
 assert.ok(a.includes('setAba("manut")'));assert.ok(a.includes('Precisa da sua atenção'));assert.ok(e.includes('d.clube.saldo'));assert.ok(e.includes("get('aba')"));
});

test('commercial landing: one purchase action per plan and one mobile Salão trial',()=>{
 const grade=read('components/site/GradePlanos.jsx'), site=read('components/site/Site.jsx'), css=read('app/site.css'), moldura=read('components/site/Moldura.jsx'), criar=read('app/criar/CriarSalao.jsx');
 assert.equal((grade.match(/<a className=/g)||[]).length,1);
 assert.ok(grade.includes('&contratar=1') && grade.includes('&ciclo=anual'));
 assert.ok(!grade.includes('Testar 15 dias grátis'));
 assert.ok(site.includes('className="st-barra-celular" href="/criar?plano=salao"'));
 assert.ok(site.includes('ctaHref="/criar?plano=salao"'));
 assert.ok(moldura.includes('href={ctaHref}'));
 assert.ok(css.includes('.st-home .st-cab .st-botao-p, .st-home .st-teste-desktop { display: none; }'));
 assert.ok(criar.includes('setPlano(p)') && criar.includes('setPlanoFixo(true)') && criar.includes('setContratar(q.get("contratar") === "1")'));
});
