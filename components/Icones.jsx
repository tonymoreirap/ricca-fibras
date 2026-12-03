// Ícones de interface: traço com degradê dourado (definido em Gradientes.jsx).
const base = (props) => ({
  width: 22,
  height: 22,
  viewBox: "0 0 24 24",
  fill: "none",
  stroke: "url(#g-ouro)",
  strokeWidth: 1.25,
  strokeLinecap: "round",
  strokeLinejoin: "round",
  "aria-hidden": true,
  ...props,
});

// preenchimento suave na cor do salão (segunda "camada" dos ícones)
const suave = { fill: "rgb(var(--ouro-rgb) / 0.12)", stroke: "none" };

export const IconeConversa = (p) => (
  <svg {...base(p)}>
    <path d="M20.5 11.5a8.5 8.5 0 0 1-12.4 7.5L3.5 20.5l1.5-4.3A8.5 8.5 0 1 1 20.5 11.5Z" {...suave} />
    <path d="M20.5 11.5a8.5 8.5 0 0 1-12.4 7.5L3.5 20.5l1.5-4.3A8.5 8.5 0 1 1 20.5 11.5Z" />
    <circle cx="8.5" cy="11.5" r="0.7" fill="url(#g-ouro)" stroke="none" />
    <circle cx="12" cy="11.5" r="0.7" fill="url(#g-ouro)" stroke="none" />
    <circle cx="15.5" cy="11.5" r="0.7" fill="url(#g-ouro)" stroke="none" />
  </svg>
);
export const IconeCalendarioMais = (p) => (
  <svg {...base(p)}>
    <rect x="3.5" y="5" width="17" height="15.5" rx="4" />
    <path d="M3.5 10h17M8 3v4M16 3v4M12 12.6v5.2M9.4 15.2h5.2" />
  </svg>
);
export const IconeCalendario = (p) => (
  <svg {...base(p)}>
    <rect x="3.5" y="5" width="17" height="15.5" rx="4" {...suave} />
    <rect x="3.5" y="5" width="17" height="15.5" rx="4" />
    <path d="M3.5 10h17M8 3v4M16 3v4" />
    <circle cx="8.5" cy="14.5" r="0.9" fill="url(#g-ouro)" stroke="none" />
    <circle cx="12" cy="14.5" r="0.9" fill="url(#g-ouro)" stroke="none" />
    <circle cx="15.5" cy="14.5" r="0.9" fill="url(#g-ouro)" stroke="none" />
  </svg>
);
export const IconeBrilho = (p) => (
  <svg {...base(p)}>
    <path d="M11 2.8l1.9 5.5 5.5 1.9-5.5 1.9L11 17.6l-1.9-5.5-5.5-1.9 5.5-1.9Z" {...suave} />
    <path d="M11 2.8l1.9 5.5 5.5 1.9-5.5 1.9L11 17.6l-1.9-5.5-5.5-1.9 5.5-1.9Z" />
    <path d="M18.4 15.2l.7 1.9 1.9.7-1.9.7-.7 1.9-.7-1.9-1.9-.7 1.9-.7Z" />
  </svg>
);
export const IconeCurso = (p) => (
  <svg {...base(p)}>
    <path d="M2.5 9.5 12 5l9.5 4.5L12 14Z" {...suave} />
    <path d="M2.5 9.5 12 5l9.5 4.5L12 14ZM6.5 11.7v4.2c0 1.3 2.4 2.9 5.5 2.9s5.5-1.6 5.5-2.9v-4.2M21.5 9.5V15" />
  </svg>
);
export const IconeCamera = (p) => (
  <svg {...base(p)}>
    <rect x="3" y="3" width="18" height="18" rx="5.5" />
    <circle cx="12" cy="12" r="4.2" />
    <circle cx="17.3" cy="6.7" r="0.9" fill="url(#g-ouro)" stroke="none" />
  </svg>
);
export const IconeRelogio = (p) => (
  <svg {...base(p)}>
    <circle cx="12" cy="12" r="8.75" />
    <path d="M12 7.25V12l3.25 2" />
  </svg>
);
export const IconeCoroa = (p) => (
  <svg {...base(p)}>
    <path d="M3.5 8.5l4.2 3.6L12 5l4.3 7.1 4.2-3.6-1.6 9.5H5.1Z" {...suave} />
    <path d="M3.5 8.5l4.2 3.6L12 5l4.3 7.1 4.2-3.6-1.6 9.5H5.1ZM5.5 21h13" />
  </svg>
);
export const IconeCasa = (p) => (
  <svg {...base(p)}>
    <path d="M3.5 10.5 12 3.5l8.5 7V19a1.5 1.5 0 0 1-1.5 1.5h-4v-6h-6v6H5A1.5 1.5 0 0 1 3.5 19Z" />
  </svg>
);
export const IconeHistorico = (p) => (
  <svg {...base(p)}>
    <path d="M3.5 12a8.5 8.5 0 1 0 2.5-6" />
    <path d="M3.5 3.5V8H8" />
    <path d="M12 7.5V12l3 2" />
  </svg>
);
export const IconeUsuario = (p) => (
  <svg {...base(p)}>
    <circle cx="12" cy="8" r="4" {...suave} />
    <circle cx="12" cy="8" r="4" />
    <path d="M4 20.5c1.5-3.8 4.5-5.5 8-5.5s6.5 1.7 8 5.5" />
  </svg>
);
export const IconeSeta = (p) => (
  <svg {...base({ width: 18, height: 18, ...p })}>
    <path d="M9 5.5l6.5 6.5L9 18.5" />
  </svg>
);
export const IconeVoltar = (p) => (
  <svg {...base(p)} stroke="currentColor">
    <path d="M15 5.5 8.5 12l6.5 6.5" />
  </svg>
);
export const IconeSair = (p) => (
  <svg {...base(p)}>
    <path d="M14 4h3.5A2.5 2.5 0 0 1 20 6.5v11a2.5 2.5 0 0 1-2.5 2.5H14" />
    <path d="M10 8.2 6.2 12l3.8 3.8M6.5 12H15" />
  </svg>
);

export const IconeOlho = ({ fechado, ...p }) => (
  <svg {...base(p)}>
    <path d="M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12Z" />
    <circle cx="12" cy="12" r="3" />
    {fechado && <path d="M4 20 20 4" />}
  </svg>
);
export const IconeMais = (p) => (
  <svg {...base(p)}>
    <rect x="3.5" y="3.5" width="17" height="17" rx="6" {...suave} />
    <rect x="3.5" y="3.5" width="17" height="17" rx="6" />
    <path d="M12 8.2v7.6M8.2 12h7.6" />
  </svg>
);
export const IconeBusca = (p) => (
  <svg {...base(p)}>
    <circle cx="11" cy="11" r="6.5" />
    <path d="m16 16 4.5 4.5" />
  </svg>
);
export const IconeCheck = (p) => (
  <svg {...base(p)}>
    <path d="m5 12.5 4.5 4.5L19 7.5" />
  </svg>
);
export const IconeCadeado = (p) => (
  <svg {...base(p)}>
    <rect x="4.5" y="10.5" width="15" height="10" rx="2.5" />
    <path d="M8 10.5V8a4 4 0 0 1 8 0v2.5" />
    <circle cx="12" cy="15.5" r="1.2" fill="url(#g-ouro)" />
  </svg>
);
export const IconeRecibo = (p) => (
  <svg {...base(p)}>
    <path d="M6 3.5h12v17l-2-1.4-2 1.4-2-1.4-2 1.4-2-1.4-2 1.4Z" />
    <path d="M9 8h6M9 11.5h6M9 15h3.5" />
  </svg>
);

export const IconeSino = (p) => (
  <svg {...base(p)}>
    <path d="M6 16.5V11a6 6 0 0 1 12 0v5.5l1.6 2H4.4Z" {...suave} />
    <path d="M6 16.5V11a6 6 0 0 1 12 0v5.5l1.6 2H4.4ZM10 21a2.2 2.2 0 0 0 4 0" />
  </svg>
);

// ---- ícones novos do menu e dos painéis ----
export const IconePainel = (p) => (
  <svg {...base(p)}>
    <rect x="3.5" y="3.5" width="7.5" height="7.5" rx="2.4" {...suave} />
    <rect x="3.5" y="3.5" width="7.5" height="7.5" rx="2.4" />
    <rect x="13" y="3.5" width="7.5" height="7.5" rx="2.4" />
    <rect x="3.5" y="13" width="7.5" height="7.5" rx="2.4" />
    <rect x="13" y="13" width="7.5" height="7.5" rx="2.4" />
  </svg>
);
export const IconeSalao = (p) => (
  <svg {...base(p)}>
    <path d="M7 4h10l3.8 5L12 20.5 3.2 9Z" {...suave} />
    <path d="M7 4h10l3.8 5L12 20.5 3.2 9ZM3.2 9h17.6M9.6 4 12 9l2.4-5M12 9v11.5" />
  </svg>
);
export const IconeClientes = (p) => (
  <svg {...base(p)}>
    <circle cx="9" cy="8.2" r="3.6" {...suave} />
    <circle cx="9" cy="8.2" r="3.6" />
    <path d="M2.8 20c.5-3.7 3.2-5.7 6.2-5.7s5.7 2 6.2 5.7" />
    <path d="M15.6 4.9a3.3 3.3 0 0 1 0 6.2M18 14.6c2 .6 3.3 2.3 3.6 4.9" />
  </svg>
);
export const IconePromocao = (p) => (
  <svg {...base(p)}>
    <path d="M3.5 12.2V6a2.5 2.5 0 0 1 2.5-2.5h6.2l8.3 8.3a2.5 2.5 0 0 1 0 3.5l-5.2 5.2a2.5 2.5 0 0 1-3.5 0Z" {...suave} />
    <path d="M3.5 12.2V6a2.5 2.5 0 0 1 2.5-2.5h6.2l8.3 8.3a2.5 2.5 0 0 1 0 3.5l-5.2 5.2a2.5 2.5 0 0 1-3.5 0Z" />
    <circle cx="8" cy="8" r="1.3" />
  </svg>
);
export const IconeEscudo = (p) => (
  <svg {...base(p)}>
    <path d="M12 3l7.5 2.8v5.6c0 4.6-3.1 8.1-7.5 9.6-4.4-1.5-7.5-5-7.5-9.6V5.8Z" {...suave} />
    <path d="M12 3l7.5 2.8v5.6c0 4.6-3.1 8.1-7.5 9.6-4.4-1.5-7.5-5-7.5-9.6V5.8ZM8.8 12l2.2 2.2 4.2-4.4" />
  </svg>
);
export const IconeGrafico = (p) => (
  <svg {...base(p)}>
    <path d="M4 20V4M4 20h16" />
    <path d="M7.5 15l3.5-4 3 2.5 5-6" />
    <circle cx="19" cy="7.5" r="1.2" />
  </svg>
);

/* ---------- ilustrações dos serviços (48×48, ouro + rosé) ---------- */
const ilus = { width: 48, height: 48, viewBox: "0 0 48 48", fill: "none", "aria-hidden": true };
const contorno = { stroke: "url(#g-ouro-48)", strokeWidth: 1.6, strokeLinecap: "round", strokeLinejoin: "round" };

const Unha = ({ x = 0, y = 0, s = 1 }) => (
  <g transform={`translate(${x} ${y}) scale(${s})`}>
    <path
      d="M24 5c7.5 0 11.5 8.5 11.5 19v13.5a4.5 4.5 0 0 1-4.5 4.5H17a4.5 4.5 0 0 1-4.5-4.5V24C12.5 13.5 16.5 5 24 5Z"
      fill="url(#g-rose-48)"
      {...contorno}
    />
    <path d="M18.5 21c1-6 2.6-9.5 5-11" stroke="#fff" strokeOpacity="0.7" strokeWidth="2" strokeLinecap="round" />
  </g>
);

export function IlustracaoServico({ tipo, tamanho = 48 }) {
  const t = { ...ilus, width: tamanho, height: tamanho };
  switch (tipo) {
    case "fibra":
      return (
        <svg {...t}>
          <Unha />
          <path d="M16 33c4-4 10-6 16-5.5M16.5 37c4.5-3 9.5-4.3 15-4M17 29c3.5-3.8 8.5-6 14-6" stroke="url(#g-ouro-48)" strokeWidth="1" strokeLinecap="round" opacity="0.95" />
          <path d="M39 6.5l.9 2.6 2.6.9-2.6.9-.9 2.6-.9-2.6-2.6-.9 2.6-.9Z" fill="url(#g-ouro-48)" />
        </svg>
      );
    case "manutencao":
      return (
        <svg {...t}>
          <Unha x={9} y={9} s={0.62} />
          <path d="M40 22a16 16 0 0 1-28.5 10" {...contorno} />
          <path d="M8 26A16 16 0 0 1 36.5 16" {...contorno} />
          <path d="M37.5 10.5l-1 5.6-5.4-1.4M10.5 37.5l1-5.6 5.4 1.4" {...contorno} />
        </svg>
      );
    case "gel":
      return (
        <svg {...t}>
          <rect x="19" y="4" width="10" height="14" rx="2.5" fill="url(#g-ouro-48)" />
          <path d="M20.5 8h7M20.5 11.5h7" stroke="#6b4a24" strokeOpacity="0.35" strokeWidth="1" />
          <path d="M14 22a4 4 0 0 1 4-4h12a4 4 0 0 1 4 4v15.5a6.5 6.5 0 0 1-6.5 6.5h-7A6.5 6.5 0 0 1 14 37.5Z" fill="url(#g-rose-48)" {...contorno} />
          <path d="M18.5 24v10" stroke="#fff" strokeOpacity="0.65" strokeWidth="2.2" strokeLinecap="round" />
          <path d="M38.5 26c1.8 2.4 2.7 4 2.7 5.2a2.7 2.7 0 0 1-5.4 0c0-1.2.9-2.8 2.7-5.2Z" fill="url(#g-ouro-48)" />
        </svg>
      );
    case "manicure":
      return (
        <svg {...t}>
          <Unha x={2} y={8} s={0.72} />
          <Unha x={17} y={4} s={0.72} />
          <path d="M8 43.5 41 10.5" stroke="url(#g-ouro-48)" strokeWidth="3.2" strokeLinecap="round" />
          <path d="M14 37.5l1.3 1.3M19 32.5l1.3 1.3M24 27.5l1.3 1.3M29 22.5l1.3 1.3M34 17.5l1.3 1.3" stroke="#6b4a24" strokeOpacity="0.45" strokeWidth="0.9" />
        </svg>
      );
    case "sobrancelha":
      return (
        <svg {...t}>
          <path d="M5 21c6-8.5 19-11 33-5.5 1.8.7 3.4 1.8 4.5 3.2-11-2.6-23.4-1.6-37.5 2.3Z" fill="url(#g-ouro-48)" />
          <path d="M8 33c4.5-5.5 9.8-8 16-8s11.5 2.5 16 8c-4.5 5.5-9.8 8-16 8S12.5 38.5 8 33Z" {...contorno} />
          <circle cx="24" cy="33" r="4.8" fill="url(#g-rose-48)" {...contorno} />
          <circle cx="22.5" cy="31.5" r="1.2" fill="#fff" fillOpacity="0.8" />
          <path d="M12 39.5l-2 3M17 41l-1 3.2M24 41.8v3.3M31 41l1 3.2M36 39.5l2 3" {...contorno} strokeWidth="1.3" />
        </svg>
      );
    case "curso":
      return (
        <svg {...t}>
          <path d="M4 18 24 8l20 10-20 10Z" fill="url(#g-ouro-48)" />
          <path d="M12 23v9.5c0 3.3 5.4 6 12 6s12-2.7 12-6V23" {...contorno} />
          <path d="M44 18v11" {...contorno} />
          <circle cx="44" cy="31" r="2" fill="url(#g-rose-48)" />
        </svg>
      );
    case "cilios":
      return (
        <svg {...t}>
          <path d="M6 26c5.5 6.5 11.5 9.5 18 9.5S36.5 32.5 42 26" {...contorno} />
          <path d="M6 26c5.5-6 11.5-9 18-9s12.5 3 18 9" stroke="url(#g-rose-48)" strokeWidth="1.6" fill="none" />
          <circle cx="24" cy="26" r="5.2" fill="url(#g-rose-48)" {...contorno} />
          <circle cx="22.5" cy="24.6" r="1.2" fill="#fff" fillOpacity="0.8" />
          <path d="M9 22.5 6 18M13.5 19.5l-2-4.8M18.5 17.6l-1-5.2M24 17v-5.4M29.5 17.6l1-5.2M34.5 19.5l2-4.8M39 22.5l3-4.5" stroke="url(#g-ouro-48)" strokeWidth="1.6" strokeLinecap="round" />
        </svg>
      );
    case "tesoura":
      return (
        <svg {...t}>
          <circle cx="13" cy="35" r="6" {...contorno} />
          <circle cx="13" cy="13" r="6" {...contorno} />
          <path d="M17.5 31 42 9M17.5 17 42 39" stroke="url(#g-ouro-48)" strokeWidth="2.6" strokeLinecap="round" />
          <circle cx="27" cy="24" r="1.8" fill="url(#g-rose-48)" />
        </svg>
      );
    case "batom":
      return (
        <svg {...t}>
          <path d="M19 6.5 29 4v13H19Z" fill="url(#g-rose-48)" {...contorno} />
          <rect x="16.5" y="17" width="15" height="6" rx="1.5" fill="url(#g-ouro-48)" />
          <rect x="14.5" y="23" width="19" height="21" rx="3" {...contorno} />
          <path d="M18.5 27v12" stroke="#fff" strokeOpacity="0.5" strokeWidth="2" strokeLinecap="round" />
          <path d="M40 10l.9 2.6 2.6.9-2.6.9-.9 2.6-.9-2.6-2.6-.9 2.6-.9Z" fill="url(#g-ouro-48)" />
        </svg>
      );
    case "flor":
      return (
        <svg {...t}>
          <path d="M24 8c4.5 4.5 5.5 11.5 0 18-5.5-6.5-4.5-13.5 0-18Z" fill="url(#g-rose-48)" {...contorno} />
          <path d="M8 18c6.4-.4 12 3.5 16 10.5-8 1.8-14-2.4-16-10.5ZM40 18c-6.4-.4-12 3.5-16 10.5 8 1.8 14-2.4 16-10.5Z" fill="url(#g-rose-48)" fillOpacity="0.75" {...contorno} />
          <path d="M6 34c7 5 29 5 36 0" {...contorno} />
          <path d="M11 40c5 2.6 21 2.6 26 0" stroke="url(#g-ouro-48)" strokeWidth="1.4" strokeLinecap="round" fill="none" />
        </svg>
      );
    case "brilho":
      return (
        <svg {...t}>
          <path d="M22 6l3.2 10.3L35.5 19.5l-10.3 3.2L22 33l-3.2-10.3L8.5 19.5l10.3-3.2Z" fill="url(#g-ouro-48)" />
          <path d="M37 29l1.6 5 5 1.6-5 1.6-1.6 5-1.6-5-5-1.6 5-1.6Z" fill="url(#g-rose-48)" />
          <path d="M11 33.5l.9 2.6 2.6.9-2.6.9-.9 2.6-.9-2.6-2.6-.9 2.6-.9Z" fill="url(#g-ouro-48)" />
        </svg>
      );
    default:
      return null;
  }
}

export const ICONES_SERVICO = [
  ["fibra", "Fibra"], ["manutencao", "Manutenção"], ["gel", "Gel"], ["manicure", "Manicure"], ["sobrancelha", "Sobrancelha"],
  ["cilios", "Cílios"], ["tesoura", "Cabelo"], ["batom", "Maquiagem"], ["flor", "Spa"], ["brilho", "Outro"],
];
