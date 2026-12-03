// Blocos de carregamento: mostram a forma da tela enquanto os dados chegam.
export default function Esqueleto({ destaque = true, cartoes = 2, linhas = 3 }) {
  return (
    <div className="esq-tela" role="status" aria-label="Carregando">
      <div className="esq-topo">
        <span className="esq esq-foto" />
        <span className="esq-topo-texto">
          <span className="esq esq-linha esq-curta" />
          <span className="esq esq-linha esq-titulo" />
        </span>
      </div>
      {destaque && <div className="esq esq-destaque" />}
      {cartoes > 0 && (
        <div className="esq-par">
          {Array.from({ length: cartoes }, (_, i) => <div key={i} className="esq esq-cartao" />)}
        </div>
      )}
      <div className="esq-lista">
        {Array.from({ length: linhas }, (_, i) => <div key={i} className="esq esq-item" />)}
      </div>
    </div>
  );
}
