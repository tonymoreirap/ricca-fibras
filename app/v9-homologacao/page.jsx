import Link from 'next/link';
import {notFound} from 'next/navigation';
import {Brand,Waves} from '../../components/premium/PremiumBrand';
export const dynamic='force-dynamic';
export const metadata={title:'Homologação visual V9',robots:{index:false,follow:false}};
export default function Page(){if(process.env.VERCEL_ENV!=='preview'&&process.env.NODE_ENV!=='development')notFound();return <main className="p9-welcome p9-surface"><Waves/><Brand platform/><p className="p9-kicker">Homologação visual · V9</p><h1>Premium Edition</h1><p className="p9-copy">Ambiente separado. Nenhum dado real de atendimento será alterado. Os números de demonstração são ilustrativos.</p><div className="p9-actions"><Link className="p9-primary" href="/v9-homologacao/acesso">1 · Entrada premium</Link><Link className="p9-outline" href="/v9-homologacao/painel">2 · Painel e paletas</Link><Link className="p9-outline" href="/v9-homologacao/site">3 · Site institucional</Link></div></main>}
