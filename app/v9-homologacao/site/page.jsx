import {notFound} from 'next/navigation';
import Site from '../../../components/site/Site';
import {rpc} from '../../../lib/supabase';
export const dynamic='force-dynamic';
export const metadata={robots:{index:false,follow:false}};
export default async function Page(){if(process.env.VERCEL_ENV!=='preview'&&process.env.NODE_ENV!=='development')notFound();const d=await rpc('planos_publicos',undefined,'tonsdellas.com.br').catch(()=>({planos:[]}));return <div className="p9-preview-site"><div className="p9-review-note">Homologação visual V9 · telas de exemplo, sem dados reais</div><Site planos={d.planos||[]} preview/></div>}
