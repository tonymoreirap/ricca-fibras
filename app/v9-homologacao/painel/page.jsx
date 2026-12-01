import {notFound} from 'next/navigation';
import PreviewPainel from '../../../components/premium/PreviewPainel';
export const dynamic='force-dynamic';
export const metadata={robots:{index:false,follow:false}};
export default function Page(){if(process.env.VERCEL_ENV!=='preview'&&process.env.NODE_ENV!=='development')notFound();return <PreviewPainel/>}
