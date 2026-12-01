import Link from 'next/link';
import {Brand,Waves,Tiles,Trust} from '../../components/premium/PremiumBrand';
import AcessoSalao from '../../components/premium/AcessoSalao';
export const metadata={title:'Acessar · Tons Dellas'};
export default function Acesso(){return <main className="p9-surface p9-welcome"><Waves/><Brand platform/><p className="p9-kicker">Plataforma premium para salões</p><h1>Transforme seu salão em uma <em>experiência irresistível.</em></h1><p className="p9-copy">Agenda online, pagamentos, resultados, relacionamento com clientes e presença digital em um só app.</p><Tiles items={ [['calendar','Agenda online'],['trend','Resultados e gestão'],['users','Relacionamento com clientes']] }/><AcessoSalao/><Link className="p9-rolelink" href="/explorar">Sou cliente · encontrar meu salão</Link><Trust items={ [['calendar','7 dias grátis'],['wallet','Pix e cartão'],['shield','Acesso seguro']] }/><Link href="/" className="p9-rolelink">Voltar ao site</Link></main>}
