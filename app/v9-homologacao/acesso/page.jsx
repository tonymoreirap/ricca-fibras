import {notFound} from 'next/navigation';
import Acesso from '../../acesso/page';
export const dynamic='force-dynamic';
export const metadata={robots:{index:false,follow:false}};
export default function Page(){if(process.env.VERCEL_ENV!=='preview'&&process.env.NODE_ENV!=='development')notFound();return <Acesso/>}
