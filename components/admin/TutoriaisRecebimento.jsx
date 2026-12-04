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
    link: ["https://www.infinitepay.io/desenvolvedores", "Abrir a área de desenvolvedores"],
    passos: [
      "Entre no app ou no painel da InfinitePay.",
      "Abra o Checkout e ligue a opção “Habilitar checkout integrado”. Sem isso a conexão não funciona.",
      "Se o painel mostrar um token de acesso para o checkout, copie para colar aqui.",
    ],
    aviso: "A conexão com a InfinitePay ainda será conferida na documentação deles antes de ficar disponível.",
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
            <span className="tutorial-breve">Em breve</span>
          </summary>
          <ol>{t.passos.map((p) => <li key={p}>{p}</li>)}</ol>
          {t.aviso && <p className="tutorial-aviso">{t.aviso}</p>}
          {t.link && <a className="acao" href={t.link[0]} target="_blank" rel="noopener noreferrer">{t.link[1]}</a>}
        </details>
      ))}
    </div>
  );
}
