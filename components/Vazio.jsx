import Link from "next/link";

// Ilustrações em traço fino (SVG inline, sem imagem: não pesam). Usam a cor dourada do salão.
const DESENHOS = {
  agenda: (<><rect x="12" y="16" width="40" height="36" rx="9" /><path d="M12 28h40M23 11v9M41 11v9" /><path d="M32 35l1.7 4.3 4.3 1.7-4.3 1.7L32 47l-1.7-4.3L26 41l4.3-1.7Z" /></>),
  lua: (<><path d="M43 40.5A18 18 0 0 1 24.5 14a18 18 0 1 0 18.5 26.5Z" /><path d="M46 14l1.2 3 3 1.2-3 1.2L46 22.4l-1.2-3-3-1.2 3-1.2ZM52 28l.8 2 2 .8-2 .8-.8 2-.8-2-2-.8 2-.8Z" /></>),
  ok: (<><circle cx="32" cy="32" r="19" /><path d="M23.5 32.5l6 6 11.5-13" /><path d="M50 12l.9 2.3 2.3.9-2.3.9L50 18.4l-.9-2.3-2.3-.9 2.3-.9Z" /></>),
  clientes: (<><circle cx="26" cy="26" r="9" /><path d="M10 50c1-9 7-14 16-14s15 5 16 14" /><circle cx="44" cy="23" r="6" /><path d="M46 36c6 .8 9.5 5 10.5 12" /></>),
  etiqueta: (<><path d="M10 33V17a6 6 0 0 1 6-6h16l22 22a6 6 0 0 1 0 8.5L42.5 53.5a6 6 0 0 1-8.5 0Z" /><circle cx="21" cy="22" r="3" /></>),
  relogio: (<><circle cx="32" cy="33" r="19" /><path d="M32 21v12l8 5" /><path d="M24 9h16" /></>),
  recibo: (<><path d="M16 9h32v46l-5.3-4-5.3 4-5.4-4-5.3 4-5.4-4L16 55Z" /><path d="M24 22h16M24 31h16M24 40h9" /></>),
};

export default function Vazio({ tipo = "agenda", titulo, children, acao }) {
  const Acao = acao?.href ? Link : "button";
  return (
    <div className="vazio-lindo" role="status">
      <span className="vazio-arte" aria-hidden="true">
        <svg viewBox="0 0 64 64" width="64" height="64" fill="none" stroke="currentColor" strokeWidth="1.3" strokeLinecap="round" strokeLinejoin="round">{DESENHOS[tipo] || DESENHOS.agenda}</svg>
      </span>
      {titulo && <h3>{titulo}</h3>}
      {children && <p>{children}</p>}
      {acao && <Acao className="vazio-acao" {...(acao.href ? { href: acao.href } : { type: "button", onClick: acao.onClick })}>{acao.texto}</Acao>}
    </div>
  );
}
