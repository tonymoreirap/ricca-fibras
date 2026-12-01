"use client";
import Link from "next/link";
import GrowthIcon from "../comercial/GrowthIcon";
import {real,hora,hojeISO,FUSO} from "../../lib/formato";
const diaDe=(d)=>new Intl.DateTimeFormat("en-CA",{timeZone:FUSO}).format(new Date(d));
const curta=(d)=>new Date(d).toLocaleDateString("pt-BR",{timeZone:FUSO,day:"2-digit",month:"short"}).replace(".","");
export default function PremiumOverview({salao,resumo,proximos,irSecao,aoNovoHorario,aoDetalhe}){
return <>
        <section className="kpis" aria-label="Resumo">
          <div className="kpi vidro">
            <span className="p9-kpi-icon"><GrowthIcon name="calendar"/></span><span>Agenda de hoje</span>
            <strong>{resumo.hoje}</strong>
            <small>{resumo.hoje === 1 ? "atendimento" : "atendimentos"}</small>
          </div>
          <button type="button" className={`kpi vidro ${resumo.pendentes ? "kpi-alerta" : ""}`} onClick={() => irSecao("sinais")}>
            <span className="p9-kpi-icon"><GrowthIcon name="wallet"/></span><span>Sinais pendentes</span>
            <strong>{resumo.pendentes}</strong>
            <small>aguardando Pix</small>
          </button>
          <div className="kpi vidro">
            <span className="p9-kpi-icon"><GrowthIcon name="trend"/></span><span>Recebido no mês</span>
            <strong className="kpi-valor">{real(resumo.recebido_mes)}</strong>
            <small>sinais e concluídos</small>
          </div>
          <div className="kpi vidro">
            <span className="p9-kpi-icon"><GrowthIcon name="chart"/></span><span>Previsto no mês</span>
            <strong className="kpi-valor">{real(resumo.previsto_mes)}</strong>
            <small>todos os horários</small>
          </div>
        </section>

        <section className="p9-experience">{salao.fotoCapa&&<img src={salao.fotoCapa} alt="" loading="lazy"/>}<h2>Experiência do cliente</h2><p>Encante, fidelize e acompanhe a evolução de cada cliente.</p><div className="p9-shortcuts"><Link href="/admin/experiencia?aba=radar"><GrowthIcon name="trend" size={18}/>Resultados</Link><Link href="/admin/experiencia?aba=diario"><GrowthIcon name="pages" size={18}/>Ficha e diário</Link><Link href="/admin/experiencia?aba=clube"><GrowthIcon name="gift" size={18}/>Beauty Club</Link></div></section>
        <section><h2 className="p9-section-title">Ações rápidas</h2><div className="p9-quick"><button type="button" onClick={aoNovoHorario}><GrowthIcon name="calendar" size={24}/>Novo horário</button><button type="button" onClick={()=>irSecao("sinais")}><GrowthIcon name="wallet" size={24}/>Cobrar sinal</button><Link href="/admin/crescimento?aba=crm"><GrowthIcon name="campaign" size={24}/>Campanha</Link><Link href="/admin/resultados"><GrowthIcon name="chart" size={24}/>Relatórios</Link></div></section>
        <section><div style={{display:"flex",alignItems:"center",justifyContent:"space-between",gap:10}}><h2 className="p9-section-title">Próximos atendimentos</h2><button type="button" className="link-botao" onClick={()=>irSecao("agenda")}>Ver agenda →</button></div><div className="p9-next">{proximos.length?proximos.map(a=><button type="button" key={a.codigo} onClick={()=>aoDetalhe(a.codigo)}><span className="p9-initial" aria-hidden="true">{a.cliente_nome?.[0]||"C"}</span><span className="p9-next-text"><strong>{a.cliente_nome}</strong><small>{a.servico_nome}</small></span><time dateTime={a.inicio}>{diaDe(a.inicio)===hojeISO()?"Hoje":curta(a.inicio)} · {hora(a.inicio)}</time></button>):<p className="p9-empty">Nenhum atendimento futuro confirmado ou em análise. Sua próxima reserva aparecerá aqui.</p>}</div></section>

</>
}
