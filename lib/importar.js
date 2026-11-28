// Leitura e organização de planilhas vindas de outros sistemas (Excel, CSV, contatos .vcf).
// Tudo acontece no navegador; o banco recebe linhas já no formato do app.

export const TIPOS_IMPORTACAO = {
  clientes: {
    nome: "Clientes",
    explica: "Nome, celular, e-mail, aniversário e observações.",
    campos: [
      ["nome", "Nome", true],
      ["celular", "Celular / WhatsApp", true],
      ["email", "E-mail"],
      ["aniversario", "Aniversário"],
      ["observacoes", "Observações"],
      ["cliente_desde", "Cliente desde"],
    ],
  },
  servicos: {
    nome: "Serviços",
    explica: "Nome, preço, duração e categoria.",
    campos: [
      ["nome", "Serviço", true],
      ["valor", "Preço"],
      ["duracao", "Duração"],
      ["categoria", "Categoria / tipo"],
      ["descricao", "Descrição"],
    ],
  },
  agendamentos: {
    nome: "Agendamentos",
    explica: "Histórico e horários futuros: data, hora, cliente, serviço.",
    campos: [
      ["data", "Data", true],
      ["hora", "Hora de início", true],
      ["fim", "Hora de fim"],
      ["duracao", "Duração"],
      ["cliente_nome", "Cliente", true],
      ["celular", "Celular da cliente", true],
      ["servico", "Serviço", true],
      ["profissional", "Profissional"],
      ["valor", "Valor"],
      ["status", "Situação (cancelado, faltou…)"],
    ],
  },
};

// nomes de coluna que outros sistemas costumam usar
const SINONIMOS = {
  nome: ["nome", "nome completo", "nome do cliente", "nome da cliente", "cliente", "name", "full name", "contato", "razao social"],
  nome_servico: ["servico", "nome do servico", "procedimento", "nome", "descricao do servico", "item"],
  celular: ["celular", "telefone", "fone", "whatsapp", "whats", "zap", "tel", "telefone celular", "celular 1", "telefone 1", "phone", "mobile", "numero", "contato telefone", "celular whatsapp", "telefone principal"],
  email: ["email", "e mail", "mail", "endereco de email", "correio eletronico"],
  aniversario: ["aniversario", "data de nascimento", "nascimento", "data nascimento", "dt nascimento", "birthday", "birth date", "niver"],
  observacoes: ["observacoes", "observacao", "obs", "anotacoes", "anotacao", "notas", "comentarios", "notes", "informacoes"],
  cliente_desde: ["cliente desde", "data de cadastro", "cadastro", "cadastrado em", "data cadastro", "criado em", "primeira visita", "data de inclusao"],
  valor: ["valor", "preco", "price", "valor r", "preco r", "total", "valor total", "valor cobrado", "valor pago"],
  duracao: ["duracao", "tempo", "minutos", "duracao min", "duracao minutos", "tempo estimado", "tempo de execucao", "duration"],
  categoria: ["categoria", "tipo", "grupo", "area", "categoria do servico", "segmento"],
  descricao: ["descricao", "detalhes", "description"],
  data: ["data", "dia", "data do agendamento", "data agendamento", "data atendimento", "data do atendimento", "date", "data hora", "data e hora", "inicio"],
  hora: ["hora", "horario", "hora inicio", "horario inicio", "hora de inicio", "inicio", "time", "hr"],
  fim: ["fim", "hora fim", "termino", "horario fim", "hora de termino", "hora final", "ate"],
  cliente_nome: ["cliente", "nome", "nome do cliente", "nome da cliente", "nome cliente", "paciente"],
  servico: ["servico", "servicos", "procedimento", "procedimentos", "nome do servico", "item"],
  profissional: ["profissional", "funcionario", "funcionaria", "colaborador", "colaboradora", "atendente", "responsavel", "prestador", "manicure", "staff"],
  status: ["status", "situacao", "estado", "status do agendamento"],
};

export const chave = (s) =>
  String(s ?? "")
    .normalize("NFD")
    .replace(/[̀-ͯ]/g, "")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, " ")
    .trim();

// ---------- leitura de arquivos ----------
function decodificar(buf) {
  let t;
  try {
    t = new TextDecoder("utf-8", { fatal: true }).decode(buf);
  } catch {
    t = new TextDecoder("windows-1252").decode(buf); // Excel brasileiro salva CSV assim
  }
  return t.replace(/^﻿/, "");
}

export function lerCSV(texto) {
  const primeira = texto.split(/\r?\n/).find((l) => l.trim()) || "";
  const cont = (c) => primeira.split(c).length;
  const sep = [";", ",", "\t", "|"].sort((a, b) => cont(b) - cont(a))[0];
  const linhas = [];
  let linha = [], campo = "", aspas = false;
  for (let i = 0; i < texto.length; i++) {
    const ch = texto[i];
    if (aspas) {
      if (ch === '"') {
        if (texto[i + 1] === '"') { campo += '"'; i++; } else aspas = false;
      } else campo += ch;
    } else if (ch === '"') aspas = true;
    else if (ch === sep) { linha.push(campo); campo = ""; }
    else if (ch === "\n" || ch === "\r") {
      if (ch === "\r" && texto[i + 1] === "\n") i++;
      linha.push(campo); linhas.push(linha); linha = []; campo = "";
    } else campo += ch;
  }
  if (campo || linha.length) { linha.push(campo); linhas.push(linha); }
  while (linhas.length && !linhas[linhas.length - 1].some((c) => String(c).trim())) linhas.pop();
  return linhas;
}

export function lerVCF(texto) {
  const linhas = [["Nome", "Celular", "E-mail", "Aniversário", "Observações"]];
  const desdobrado = texto.replace(/\r?\n[ \t]/g, ""); // linhas quebradas no padrão vCard
  for (const bloco of desdobrado.split(/BEGIN:VCARD/i).slice(1)) {
    const campos = bloco.split(/\r?\n/);
    const pega = (re) => campos.filter((l) => re.test(l)).map((l) => l.slice(l.indexOf(":") + 1).trim());
    const nome = pega(/^FN[;:]/i)[0] || pega(/^N[;:]/i)[0]?.split(";").filter(Boolean).reverse().join(" ") || "";
    const tels = campos.filter((l) => /^(item\d+\.)?TEL[;:]/i.test(l));
    const cel = tels.find((l) => /CELL|MOBILE|IPHONE|WHATSAPP/i.test(l)) || tels[0] || "";
    const email = pega(/^(item\d+\.)?EMAIL[;:]/i)[0] || "";
    const niver = pega(/^BDAY[;:]/i)[0] || "";
    const nota = pega(/^NOTE[;:]/i)[0] || "";
    if (nome || cel) linhas.push([nome, cel.slice(cel.indexOf(":") + 1).trim(), email, niver, nota.replace(/\\n/g, " ")]);
  }
  return linhas;
}

// devolve [{ nome: "Planilha1", linhas: [[...], ...] }]
export async function lerArquivo(arquivo) {
  const nome = arquivo.name.toLowerCase();
  if (nome.endsWith(".xlsx") || nome.endsWith(".xlsm")) {
    const { default: lerExcel } = await import("read-excel-file/universal");
    const folhas = await lerExcel(arquivo);
    // linhas em branco ficam, para o número da linha bater com o Excel
    return folhas.map((f) => ({ nome: f.sheet, linhas: f.data }));
  }
  if (nome.endsWith(".xls")) {
    throw new Error("Arquivos .xls antigos não abrem aqui. No Excel, use Arquivo → Salvar como → Pasta de trabalho do Excel (.xlsx) ou CSV.");
  }
  const texto = decodificar(await arquivo.arrayBuffer());
  if (nome.endsWith(".vcf") || /BEGIN:VCARD/i.test(texto.slice(0, 200))) return [{ nome: "Contatos", linhas: lerVCF(texto) }];
  return [{ nome: arquivo.name, linhas: lerCSV(texto) }];
}

// acha a linha do cabeçalho (a primeira com mais nomes de coluna conhecidos)
export function acharCabecalho(linhas) {
  const conhecidos = new Set(Object.values(SINONIMOS).flat());
  let melhor = 0, pontos = -1;
  linhas.slice(0, 15).forEach((l, i) => {
    const p = l.filter((c) => typeof c === "string" && conhecidos.has(chave(c))).length;
    if (p > pontos) { pontos = p; melhor = i; }
  });
  return melhor;
}

// adivinha qual coluna vai em cada campo
export function mapearColunas(tipo, cabecalho) {
  const cols = cabecalho.map((c) => chave(c));
  const usados = new Set();
  const mapa = {};
  for (const [campo] of TIPOS_IMPORTACAO[tipo].campos) {
    const nomes = (tipo === "servicos" && campo === "nome" ? SINONIMOS.nome_servico : SINONIMOS[campo]) || [campo];
    let idx = -1;
    for (const n of nomes) {
      idx = cols.findIndex((c, i) => !usados.has(i) && c === n);
      if (idx >= 0) break;
    }
    if (idx < 0) for (const n of nomes) {
      idx = cols.findIndex((c, i) => !usados.has(i) && n.length > 3 && (c.startsWith(n + " ") || c.endsWith(" " + n)));
      if (idx >= 0) break;
    }
    if (idx >= 0) { mapa[campo] = idx; usados.add(idx); }
  }
  return mapa;
}

// ---------- valores ----------
const dois = (n) => String(n).padStart(2, "0");

export function celular(v, ddd = "") {
  let d = String(v ?? "").replace(/\D/g, "");
  if (!d) return "";
  if (/^55\d{10,11}$/.test(d)) d = d.slice(2);
  if (/^0\d{10,11}$/.test(d)) d = d.slice(1);
  if (/^0\d{2}\d{10,11}$/.test(d)) d = d.slice(3); // 0 + operadora + DDD + número
  if (d.length === 8 || d.length === 9) d = ddd + (d.length === 8 && /^[6-9]/.test(d) ? "9" + d : d);
  if (d.length === 10 && /^[6-9]/.test(d[2])) d = d.slice(0, 2) + "9" + d.slice(2); // celular antigo sem o 9
  return /^\d{10,11}$/.test(d) ? d : "";
}

export function numero(v) {
  if (typeof v === "number") return v;
  let s = String(v ?? "").replace(/[^\d,.-]/g, "");
  if (!s) return null;
  if (s.includes(",") && s.includes(".")) s = s.lastIndexOf(",") > s.lastIndexOf(".") ? s.replace(/\./g, "").replace(",", ".") : s.replace(/,/g, "");
  else if (s.includes(",")) s = s.replace(",", ".");
  else if (/^\d{1,3}(\.\d{3})+$/.test(s)) s = s.replace(/\./g, "");
  const n = Number(s);
  return Number.isFinite(n) ? Math.round(n * 100) / 100 : null;
}

// Date do Excel chega em UTC com a hora "de parede"
const isoDeDate = (d) => `${d.getUTCFullYear()}-${dois(d.getUTCMonth() + 1)}-${dois(d.getUTCDate())}`;
const horaDeDate = (d) => `${dois(d.getUTCHours())}:${dois(d.getUTCMinutes())}`;

export function data(v, { semAno = false } = {}) {
  if (v instanceof Date && !isNaN(v)) return isoDeDate(v);
  if (typeof v === "number" && v > 20000 && v < 80000) return isoDeDate(new Date(Math.round((v - 25569) * 864e5)));
  const s = String(v ?? "").trim();
  let m = s.match(/^(\d{4})-(\d{1,2})-(\d{1,2})/);
  if (m) return valida(+m[1], +m[2], +m[3]);
  m = s.match(/^(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{2,4})/);
  if (m) {
    let a = +m[3];
    if (a < 100) a += a > 40 ? 1900 : 2000;
    return valida(a, +m[2], +m[1]);
  }
  m = s.match(/^(\d{1,2})[/.\-](\d{1,2})$/);
  if (m && semAno) return valida(1904, +m[2], +m[1]); // aniversário sem ano (1904 aceita 29/02)
  m = s.match(/^(\d{4})(\d{2})(\d{2})$/); // vCard: 19900315
  if (m) return valida(+m[1], +m[2], +m[3]);
  return "";
}
function valida(a, m, d) {
  const x = new Date(Date.UTC(a, m - 1, d));
  return x.getUTCFullYear() === a && x.getUTCMonth() === m - 1 && x.getUTCDate() === d ? `${a}-${dois(m)}-${dois(d)}` : "";
}

export function hora(v) {
  if (v instanceof Date && !isNaN(v)) return horaDeDate(v);
  if (typeof v === "number" && v >= 0 && v < 1) { const min = Math.round(v * 1440); return `${dois(Math.floor(min / 60))}:${dois(min % 60)}`; }
  const s = String(v ?? "").trim().toLowerCase();
  const m = s.match(/(\d{1,2})\s*(?:[:h]\s*(\d{2})?)/) || s.match(/^(\d{1,2})$/);
  if (!m) return "";
  const h = +m[1], mi = +(m[2] || 0);
  return h < 24 && mi < 60 ? `${dois(h)}:${dois(mi)}` : "";
}

export function minutos(v) {
  if (v instanceof Date && !isNaN(v)) return v.getUTCHours() * 60 + v.getUTCMinutes();
  if (typeof v === "number") return v > 0 && v < 1 ? Math.round(v * 1440) : Math.round(v);
  const s = String(v ?? "").trim().toLowerCase();
  let m = s.match(/^(\d{1,2}):(\d{2})/);
  if (m) return +m[1] * 60 + +m[2];
  m = s.match(/(\d+)\s*h(?:oras?)?\s*(\d+)?/);
  if (m) return +m[1] * 60 + +(m[2] || 0);
  m = s.match(/(\d+)/);
  return m ? +m[1] : null;
}

// transforma as linhas da planilha em objetos do app
export function organizar(tipo, linhas, inicio, mapa, { ddd = "" } = {}) {
  const pega = (l, campo) => (mapa[campo] == null || mapa[campo] === "" ? "" : l[mapa[campo]]);
  const saida = [];
  for (let i = inicio + 1; i < linhas.length; i++) {
    const l = linhas[i] || [];
    const n = i + 1; // número da linha como aparece no Excel
    if (tipo === "clientes") {
      saida.push({
        linha: n,
        nome: String(pega(l, "nome") ?? "").trim(),
        celular: celular(pega(l, "celular"), ddd),
        email: String(pega(l, "email") ?? "").trim(),
        aniversario: data(pega(l, "aniversario"), { semAno: true }),
        observacoes: String(pega(l, "observacoes") ?? "").trim(),
        cliente_desde: data(pega(l, "cliente_desde")),
      });
    } else if (tipo === "servicos") {
      saida.push({
        linha: n,
        nome: String(pega(l, "nome") ?? "").trim(),
        valor: numero(pega(l, "valor")),
        duracao_min: minutos(pega(l, "duracao")),
        categoria: String(pega(l, "categoria") ?? "").trim(),
        descricao: String(pega(l, "descricao") ?? "").trim(),
      });
    } else {
      const bruto = pega(l, "data");
      const h = hora(pega(l, "hora")) || (typeof bruto === "string" && /\d{1,2}[:h]\d{2}/.test(bruto) ? hora(bruto.replace(/^\S+\s+/, "")) : bruto instanceof Date && (bruto.getUTCHours() || bruto.getUTCMinutes()) ? horaDeDate(bruto) : "");
      saida.push({
        linha: n,
        data: data(bruto),
        hora: h,
        fim: hora(pega(l, "fim")),
        duracao_min: minutos(pega(l, "duracao")),
        cliente_nome: String(pega(l, "cliente_nome") ?? "").trim(),
        celular: celular(pega(l, "celular"), ddd),
        servico: String(pega(l, "servico") ?? "").trim(),
        profissional: String(pega(l, "profissional") ?? "").trim(),
        valor: numero(pega(l, "valor")),
        status: String(pega(l, "status") ?? "").trim(),
      });
    }
  }
  return saida.filter((o) => Object.entries(o).some(([k, v]) => k !== "linha" && v !== "" && v != null));
}

// problemas que dá para ver antes de mandar
export function problemas(tipo, o) {
  const p = [];
  if (tipo === "clientes" && !o.celular) p.push("sem celular");
  if (tipo === "servicos" && !o.nome) p.push("sem nome");
  if (tipo === "agendamentos") {
    if (!o.data) p.push("data");
    if (!o.hora) p.push("hora");
    if (!o.celular) p.push("celular");
    if (!o.servico) p.push("serviço");
  }
  return p;
}

// planilha modelo em CSV (abre no Excel em português)
export function modeloCSV(tipo) {
  const modelos = {
    clientes: [["Nome", "Celular", "E-mail", "Aniversário", "Observações", "Cliente desde"],
      ["Maria da Silva", "(85) 99999-1234", "maria@email.com", "15/03/1990", "Alergia a acetona", "10/01/2023"]],
    servicos: [["Serviço", "Preço", "Duração", "Categoria", "Descrição"],
      ["Alongamento em fibra", "180,00", "2h", "Unhas", "Fibra de vidro com esmaltação em gel"]],
    agendamentos: [["Data", "Hora", "Cliente", "Celular", "Serviço", "Profissional", "Valor", "Situação"],
      ["25/11/2026", "14:30", "Maria da Silva", "(85) 99999-1234", "Alongamento em fibra", "Luana", "180,00", "Concluído"]],
  };
  return "﻿" + modelos[tipo].map((l) => l.map((c) => `"${c}"`).join(";")).join("\r\n");
}
