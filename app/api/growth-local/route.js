export const dynamic='force-dynamic';
export function GET(req){
 const host=(req.headers.get('x-forwarded-host')||req.headers.get('host')||'').split(',')[0].trim().toLowerCase();
 if(!['tonsdellas.com.br','www.tonsdellas.com.br'].includes(host))return Response.json({}, {headers:{'Cache-Control':'private, no-store'}});
 const read=(key)=>{try{return decodeURIComponent(req.headers.get(key)||'')}catch{return ''}};
 const country=read('x-vercel-ip-country').toUpperCase(),region=read('x-vercel-ip-country-region').toUpperCase(),city=read('x-vercel-ip-city');
 return Response.json({pais:/^[A-Z]{2}$/.test(country)?country:null,uf:/^[A-Z0-9]{1,3}$/.test(region)?region:null,cidade:/^[\p{L} .'-]{1,80}$/u.test(city)?city:null},{headers:{'Cache-Control':'private, no-store'}});
}
