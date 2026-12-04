"use client";

// Passo a passo para a dona preparar cada forma de receber o sinal.
// Os nomes dos menus podem mudar no site de cada empresa; o texto avisa isso.
const TUTORIAIS = [
  {
    id: "mp",
    titulo: "Mercado Pago",
    sub: "Pix confirmado sozinho e cartão",
    link: ["https://www.mercadopago.com.br/developers", "Abrir o Mercado Pago Developers"],
    passos: [
      "Entre no Mercado Pago Developers com a conta que recebe o dinheiro do salão.",
      "Toque em “Suas integrações” e crie uma aplicação (pode ter o nome do salão).",
      "Dentro da aplicação, abra Produção > Credenciais de produção e preencha os dados do negócio para ativar.",
      "Copie o Access Token de produção. Ele começa com APP_USR-.",
      "Cadastre uma chave Pix na sua conta Mercado Pago: sem ela a opção Pix não aparece para a cliente.",
    ],
    aviso: "O Access Token dá acesso à sua conta. Nunca envie por WhatsApp ou e-mail; ele só vai colado aqui no app.",
  },
  {
    id: "ip",
    titulo: "InfinitePay",
    sub: "Pix sem taxa e cartão em até 12x",
    pronto: true,
    link: ["https://app.infinitepay.io/external-checkout", "Abrir o Checkout da InfinitePay"],
    passos: [
      "Abra o Checkout da InfinitePay pelo botão abaixo (ou no app, em Configurações do Checkout).",
      "Ligue a opção “Habilitar checkout integrado”. Vale na hora, sem aprovação.",
      "Anote a sua InfiniteTag, o seu nome de usuário da InfinitePay, sem o $.",
      "Volte aqui, escolha InfinitePay, cole a InfiniteTag e toque em “Testar conexão”.",
      "Salve. Pronto: o sinal passa a ser pago pelo link da InfinitePay e o horário é confirmado sozinho.",
      "Opcional, mas recomendado: nas mesmas Configurações do Checkout, crie uma chave de API (ela começa com inchk_ e só aparece uma vez, então copie na hora). Cole no campo “Chave de API” e salve. Assim a cliente não precisa digitar endereço para pagar.",
    ],
    aviso: "A InfiniteTag é só o seu nome de usuário. A chave de API é secreta: nunca envie por WhatsApp, só cole aqui.",
  },
  {
    id: "outros",
    titulo: "Nubank, outras maquininhas e bancos",
    sub: "Você recebe e dá baixa no app",
    passos: [
      "Esses meios não têm conexão simples com sistemas de agendamento.",
      "Continue recebendo normalmente e, ao concluir o atendimento, escolha no app como a cliente pagou.",
      "O sinal por Pix com a sua chave segue funcionando: você confere no banco e confirma o horário.",
    ],
  },
];

export default function TutoriaisRecebimento() {
  return (
    <div className="tutoriais">
      {TUTORIAIS.map((t) => (
        <details key={t.id} className="tutorial">
          <summary>
            <span><strong>{t.titulo}</strong><small>{t.sub}</small></span>
            {!t.pronto && <span className="tutorial-breve">Em breve</span>}
          </summary>
          <ol>{t.passos.map((p) => <li key={p}>{p}</li>)}</ol>
          {t.aviso && <p className="tutorial-aviso">{t.aviso}</p>}
          {t.link && <a className="acao" href={t.link[0]} target="_blank" rel="noopener noreferrer">{t.link[1]}</a>}
        </details>
      ))}
    </div>
  );
}
