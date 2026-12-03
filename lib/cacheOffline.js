// Guarda a última tela carregada para mostrar quando a internet falha.
// Fica só no aparelho de quem entrou e é apagado ao sair da conta.
const P = "rica:cache:";

export function guardarCache(chave, dados) {
  try { localStorage.setItem(P + chave, JSON.stringify({ t: Date.now(), dados })); } catch {}
}

export function lerCache(chave) {
  try {
    const x = JSON.parse(localStorage.getItem(P + chave) || "null");
    return x && x.dados ? x : null;
  } catch { return null; }
}

export function limparCaches() {
  try { Object.keys(localStorage).filter((k) => k.startsWith(P)).forEach((k) => localStorage.removeItem(k)); } catch {}
}
