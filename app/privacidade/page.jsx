import BarraTopo from "../../components/BarraTopo";
import { empresaDoPedido, plataformaDoPedido } from "../../lib/empresaServidor";
import { Cabecalho, Rodape } from "../../components/site/Moldura";
import { CONTATO } from "../../lib/plataforma";

function PrivacidadeSite() {
  return (
    <div className="st">
      <Cabecalho />
      <main className="st-pagina">
        <div className="st-in st-estreito">
          <h1>Política de privacidade</h1>
          <p className="st-data">Atualizada em 1 de dezembro de 2026</p>
          <p>
            Esta política vale para o site tonsdellas.com.br e para os apps dos salões que usam a plataforma Tons Dellas. Explicamos,
            em linguagem simples, quais dados usamos e por quê, de acordo com a Lei Geral de Proteção de Dados (LGPD).
          </p>
          <h2>Donas de salão</h2>
          <ul>
            <li>Nome, e-mail, WhatsApp e senha (guardada como hash de proteção), para criar e proteger o acesso ao painel.</li>
            <li>Dados do salão: nome, endereço, horários, serviços, preços, chave Pix, logo e fotos, para montar o app.</li>
            <li>Histórico de mensalidades. Os pagamentos são processados pelo Mercado Pago; não recebemos nem guardamos dados de cartão.</li>
          </ul>
          <h2>Clientes dos salões</h2>
          <p>
            Nome, celular, agendamentos, recibos e, se a cliente escolher, o e-mail da conta Google. Cada salão vê apenas as próprias
            clientes. Nesses dados, o salão é o controlador e a Tons Dellas trata as informações em nome dele, só para o app funcionar.
          </p>
          <h2>Vitrine de salões</h2>
          <p>A divulgação é opcional e inclui nome comercial, cidade, estado, categoria e endereço do app. A proprietária pode retirar o estabelecimento do diretório a qualquer momento. Não divulgamos cadastros de clientes nem avaliações privadas.</p>
          <h2>Formulário de contato</h2>
          <p>O formulário permite responder a dúvidas e solicitações. Comunicações promocionais dependem da autorização aplicável; você pode pedir a interrupção dessas comunicações.</p>
          <h2>Com quem compartilhamos</h2>
          <p>
            Não vendemos nem alugamos dados. Eles ficam em serviços de hospedagem contratados pela plataforma (Supabase e Vercel), e os
            pagamentos passam pelo Mercado Pago. O Resend é usado para o envio de e-mails transacionais e, quando escolhido, o Google para autenticação. Senhas são protegidas por hash, não armazenadas em texto legível. Registramos eventos de sessões administrativas e alterações de situação das cobranças para segurança e auditoria, sem guardar senhas ou tokens nesses registros.
          </p>
          <h2>Cookies e armazenamento</h2>
          <p>Usamos armazenamento do navegador para manter o acesso e medir sessões no site institucional. No painel Master, a sessão usa um cookie essencial, HttpOnly, restrito ao domínio e ao HTTPS, com validade de até 24 horas; o armazenamento local contém apenas um marcador de sessão e dados de apresentação, não o token Master. Não usamos cookies de propaganda.</p>
          <h2>Contagem de visitas</h2>
          <p>
            Para saber quantas pessoas visitam o site e os apps dos salões, medimos visitas de forma agregada, com identificadores pseudônimos: guardamos só o dia,
            a página de entrada, de onde a pessoa veio (por exemplo, Instagram) e se foi pelo celular. Não guardamos o IP bruto nem usamos cookies de propaganda. No site institucional, registramos também páginas permitidas, origem da campanha, cliques e atividade aproximada, com identificadores pseudônimos limitados ao dia. A localização é estimada pelo país, estado e cidade da conexão; não pedimos GPS nem endereço exato. Uma marca local guarda somente a data e a classificação de retorno do navegador, sem identificador persistente no servidor. Quando um salão é criado, podemos relacionar a campanha de origem ao cadastro e aos pagamentos. Registramos também categorias de navegador, dispositivo e evidência da origem (link marcado, referência ou aplicativo interno detectado), sem armazenar o cabeçalho bruto. Não capturamos campos de formulários nem senhas.
          </p>
          <p>Para desativar a medição deste navegador, <a href="/?analytics=off">desativar contagem de visitas</a>. Para reativar, <a href="/?analytics=on">reativar contagem</a>. A opção vale neste navegador e não apaga registros anteriores.</p>
          <h2>Seus direitos</h2>
          <p>
            Você pode solicitar confirmação de tratamento, acesso, correção, portabilidade conforme regulamentação, informação sobre compartilhamentos, revogação de consentimento e exclusão, anonimização ou bloqueio quando cabível. Algumas informações podem precisar ser conservadas para obrigações legais ou exercício regular de direitos. Verificamos a identidade antes de entregar dados. Para solicitações relativas às clientes dos salões, encaminhamos ao respectivo controlador. O atendimento é gratuito, sem prejuízo do direito de peticionar à ANPD. Canal de atendimento: WhatsApp {CONTATO.whatsappTexto} ou{" "}
            <a href={`mailto:${CONTATO.email}`}>{CONTATO.email}</a>.
          </p>
        </div>
      </main>
      <Rodape />
    </div>
  );
}

export const metadata = { title: "Política de privacidade" };

export default async function Privacidade() {
  if (await plataformaDoPedido()) return <PrivacidadeSite />;
  const s = await empresaDoPedido();
  const salao = s?.nome || "o salão";
  return (
    <div className="app">
      <BarraTopo voltar="/" />
      <main className="tela privacidade">
        <h1>Política de privacidade</h1>
        <p className="privacidade-data">Atualizada em 1 de dezembro de 2026</p>

        <p>
          Este app é usado por {salao} para agendamentos, recibos e acompanhamento das clientes. A plataforma é a Tons Dellas
          (tonsdellas.com.br), responsável pela tecnologia. Aqui explicamos, em linguagem simples, quais dados usamos e por quê.
        </p>

        <h2>Dados que coletamos</h2>
        <ul>
          <li>Nome e celular, para identificar você e enviar confirmações pelo WhatsApp.</li>
          <li>E-mail e nome da sua conta Google, só se você escolher entrar com o Google.</li>
          <li>Agendamentos, valores, sinais pagos e recibos.</li>
          <li>Senha, guardada como hash de proteção, não em texto legível.</li>
        </ul>

        <h2>Para que usamos</h2>
        <ul>
          <li>Marcar, confirmar e lembrar seus horários.</li>
          <li>Mostrar seu histórico, recibos e a data da próxima manutenção.</li>
          <li>Permitir que você entre no app com segurança.</li>
        </ul>

        <h2>Com quem compartilhamos</h2>
        <p>
          Não vendemos nem alugamos seus dados. Eles ficam em serviços de hospedagem contratados pela plataforma (Supabase e
          Vercel) e só o salão em que você é cliente tem acesso a eles. Cada salão da plataforma vê apenas as próprias clientes.
        </p>

        <h2>Relacionamento, pacotes e avaliações</h2>
        <p>O salão pode registrar pedidos de encaixe, pacotes de serviços, atendimentos associados e avaliações privadas. Mensagens comerciais exigem autorização registrada; você pode solicitar a revogação ao salão. A avaliação é limitada ao atendimento elegível e não é divulgada na vitrine pública.</p>
        <h2>Minha Beleza e diário privado</h2>
        <p>Clientes com cadastro confirmado podem registrar preferências, solicitações, benefícios e indicações, e acessar fichas e fotos de atendimentos vinculados. O diário fotográfico depende de autorização específica e é privado. A revogação remove as fotos do diário ativo, sem apagar cópias já baixadas ou compartilhadas pela cliente; cópias de segurança seguem a retenção aplicável. Uma arte para compartilhar só é gerada no dispositivo mediante escolha da cliente. O código de indicação não contém nome ou telefone; pontos dependem de atendimento elegível. Não há publicação automática de fotos em redes sociais.</p>
        <h2>Login com Google</h2>
        <p>
          Ao entrar com o Google, recebemos apenas seu nome, e-mail e um identificador da conta. Não temos acesso à sua senha
          do Google, aos seus e-mails, contatos ou arquivos.
        </p>

        <h2>Seus direitos (LGPD)</h2>
        <p>
          O salão é o controlador dos dados de atendimento; a Tons Dellas atua como operadora quando trata esses dados em seu nome. Você pode pedir confirmação de tratamento, acesso, correção, portabilidade quando aplicável, revogação do consentimento, informações sobre compartilhamento e eliminação quando cabível. A identidade poderá ser verificada; informações necessárias a obrigações legais podem ser mantidas. Fale com o salão pelo WhatsApp
          {s?.whatsapp ? ` (${s.contato})` : ""} ou escreva para tonymoreirap@gmail.com.
        </p>
      </main>
    </div>
  );
}
