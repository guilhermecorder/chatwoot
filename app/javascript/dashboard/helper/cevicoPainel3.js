// 🧊 MEU PAINEL 3 (item 438, 30/11/2026) — a lógica pura do ambiente de AÇÃO
// ("na ponta dos dedos"): temperatura de cada paciente do vigia do
// agendamento, ordem da fila, rótulos curtos, quem resolve, a mensagem
// sugerida e a dica de cada estágio, o elogio do dia e o jogo do dia.
// Nada aqui fala com o servidor: as telas (components-next/cevico/painel3)
// passam as linhas de CrmAPI.getSchedulingWatch e recebem o pronto.

// ── TEMPERATURA ──────────────────────────────────────────────────────────
// O servidor manda `temperatura` (quente | morno | frio). Enquanto ele não
// manda (linha antiga), vale a MESMA regra do servidor, pelas horas desde
// `desde` (quando o paciente ficou sem consulta).
export const TEMPERATURAS = ['quente', 'morno', 'frio'];

// cor nunca sozinha: cada temperatura tem ícone e palavra (Dr. Henrique é daltônico)
// 💎 item 442 (30/11 noite, ele: "a gente está chamando de quente, tem até um
// foguinho… valeria mais a pena chamar de OPORTUNIDADE, porque daí a
// oportunidade verde combina"): a chave `quente` (dados do servidor, classe
// .p3-quente) continua; muda só o que a pessoa lê e vê. Ícone = joia
// (i-lucide-gem): o alvo e as faíscas já são da IA na Conversas 2.0.
// `vazio` = a frase da lista sem ninguém (concorda em gênero: "Nenhuma
// oportunidade aqui.").
// 🔥 item 445 (01/12/2026, ele: "vamos manter o padrão. O foguinho é o
// quente, o gelinho é o frio. O frio eu deixaria até um cinza… e alguma
// outra coisa amarela [para o morno]… o sol não é uma boa… tipo um
// chazinho, xicrinha"): volta o QUENTE com foguinho vermelho, morno com
// xícara amarela e frio com gelinho cinza. Vale para o Painel 3 e a
// Conversas 2.0 (a ordem de toque continua: quente → morno → frio).
export const TEMP_INFO = {
  quente: {
    rotulo: 'Quente',
    plural: 'Quentes',
    icone: 'i-lucide-flame',
    classe: 'p3-quente',
    vazio: 'Nenhum quente aqui.',
  },
  morno: {
    rotulo: 'Morno',
    plural: 'Mornos',
    icone: 'i-lucide-coffee',
    classe: 'p3-morno',
    vazio: 'Nenhum morno aqui.',
  },
  frio: {
    rotulo: 'Frio',
    plural: 'Frios',
    icone: 'i-lucide-snowflake',
    classe: 'p3-frio',
    vazio: 'Nenhum frio aqui.',
  },
};

// quem estava a um passo de marcar esfria devagar (24 h quente, 72 h morno)
const MOTIVOS_URGENTES = [
  'reservou_sem_gravar',
  'a_um_passo',
  'agendar_agora',
  'horario_recusado',
  'pediu_humano',
];
// [quente até, morno até] em horas
const DECAIMENTO = {
  urgente: [24, 72],
  sem_resposta: [6, 48],
  outro: [null, 48],
};

const horasDesde = (row, now) => {
  const inicio = Date.parse(row?.desde || row?.detectado_at || '');
  if (Number.isNaN(inicio)) return Infinity;
  return (new Date(now).getTime() - inicio) / 3600000;
};

const faixaDe = motivo => {
  if (MOTIVOS_URGENTES.includes(motivo)) return DECAIMENTO.urgente;
  if (motivo === 'sem_resposta') return DECAIMENTO.sem_resposta;
  return DECAIMENTO.outro;
};

export const temperaturaDe = (row, now = new Date()) => {
  if (TEMPERATURAS.includes(row?.temperatura)) return row.temperatura;
  const horas = horasDesde(row, now);
  const [quenteAte, mornoAte] = faixaDe(row?.motivo);
  if (quenteAte !== null && horas < quenteAte) return 'quente';
  if (horas < mornoAte) return 'morno';
  return 'frio';
};

// mais quente primeiro; dentro da mesma temperatura, quem espera há mais tempo
export const ordenarPorTemperatura = (rows, now = new Date()) =>
  (rows || [])
    .map(row => ({ row, t: TEMPERATURAS.indexOf(temperaturaDe(row, now)) }))
    .sort((a, b) => {
      if (a.t !== b.t) return a.t - b.t;
      return horasDesde(b.row, now) - horasDesde(a.row, now);
    })
    .map(({ row }) => row);

export const contarTemperaturas = (rows, now = new Date()) =>
  (rows || []).reduce(
    (acc, row) => {
      acc[temperaturaDe(row, now)] += 1;
      return acc;
    },
    { quente: 0, morno: 0, frio: 0 }
  );

// ── ESTÁGIO EM POUCAS PALAVRAS + QUEM RESOLVE ────────────────────────────
export const MOTIVOS_P3 = {
  a_um_passo: 'A um passo',
  reservou_sem_gravar: 'Falta gravar',
  horario_recusado: 'Horário ocupado',
  sem_resposta: 'Sem resposta',
  agendar_agora: 'Quer agendar',
  retomar: 'Retomar conversa',
  negado: 'Pedido negado',
  nao_atende: 'Fora do horário',
  pediu_humano: 'Pediu uma pessoa',
  equipe: 'Precisa de você',
};

export const rotuloCurto = row =>
  MOTIVOS_P3[row?.motivo] || row?.rotulo || 'Em aberto';

// 'gente' = uma pessoa da equipe precisa agir; 'ia' = a IA dá conta
export const quemResolve = row =>
  row?.tipo === 'equipe' || row?.precisa_gente ? 'gente' : 'ia';

// ── MENSAGEM SUGERIDA ────────────────────────────────────────────────────
// Textos PROVISÓRIOS: o Guilherme vai trocar pelo padrão dele. Tudo num mapa
// só para trocar fácil. [nome] = primeiro nome do paciente; [atendente] =
// primeiro nome de quem está logado. Nada é enviado sozinho: o texto só
// aparece escrito no balão da conversa.
export const SUGESTOES_P3 = {
  a_um_passo:
    'Oi, [nome]! Vi que você escolheu um horário e faltou só confirmar. Posso deixar reservado para você?',
  reservou_sem_gravar:
    'Oi, [nome]! Passando para confirmar a sua consulta. Me confirma o dia e o horário que combinamos, por favor?',
  horario_recusado:
    'Oi, [nome]! Aquele horário acabou de ser preenchido. Tenho outras opções bem próximas. Posso te mandar?',
  sem_resposta:
    'Oi, [nome]! Desculpe a demora. Estou aqui para te ajudar a marcar a sua avaliação. Qual dia fica melhor para você?',
  agendar_agora:
    'Oi, [nome]! Vamos marcar a sua avaliação? Me diz o melhor dia e período que eu já vejo um horário.',
  retomar:
    'Oi, [nome]! Ficou alguma dúvida sobre a avaliação? Posso te ajudar a escolher um horário.',
  negado:
    'Oi, [nome]! Revi a agenda e consigo te oferecer outras opções. Quer que eu mande?',
  nao_atende:
    'Oi, [nome]! Nesse dia não temos atendimento, mas tenho horários bem próximos. Posso sugerir dois?',
  pediu_humano:
    'Oi, [nome]! Aqui é [atendente], da CEVICO. Estou com a sua conversa. Como posso te ajudar?',
  equipe:
    'Oi, [nome]! Aqui é [atendente], da CEVICO. Vi a sua mensagem e vou te ajudar agora.',
  // motivo que ainda não tem texto próprio
  padrao:
    'Oi, [nome]! Posso te ajudar a marcar a sua avaliação? Me diz o melhor dia para você.',
};

// "maria da silva" → "Maria"; telefone, emoji ou o "Paciente" padrão → ''
export const primeiroNome = nome => {
  const limpo = String(nome || '')
    .replace(/[^\p{L}\p{M}\s'-]/gu, ' ')
    .trim()
    .split(/\s+/)
    .find(parte => /\p{L}/u.test(parte));
  if (!limpo || limpo.toLowerCase() === 'paciente') return '';
  return limpo.charAt(0).toUpperCase() + limpo.slice(1).toLowerCase();
};

export const sugestaoPara = (row, atendente = '') => {
  const modelo = SUGESTOES_P3[row?.motivo] || SUGESTOES_P3.padrao;
  const nome = primeiroNome(row?.name);
  const quem = primeiroNome(atendente) || 'a equipe';
  const comNome = nome
    ? modelo.replace(/\[nome\]/g, nome)
    : modelo.replace(/,\s*\[nome\]/g, '').replace(/\[nome\]/g, '');
  return comNome.replace(/\[atendente\]/g, quem);
};

// ── DICA DE CADA ESTÁGIO (uma frase, para a coluna de ajuda) ─────────────
export const DICAS_P3 = {
  a_um_passo: 'Já escolheu o horário. Só confirme e grave.',
  reservou_sem_gravar: 'A IA prometeu reservar. Grave na Agenda e confirme.',
  horario_recusado: 'O horário lotou. Ofereça dois bem próximos.',
  sem_resposta: 'Ficou sem resposta. Peça desculpas e ofereça um dia.',
  agendar_agora: 'Quer marcar. Mande dois horários para escolher.',
  retomar: 'Parou no meio. Retome com uma pergunta simples.',
  negado: 'Pediu algo que não temos. Ofereça o mais perto.',
  nao_atende: 'Dia sem atendimento. Sugira dois horários próximos.',
  pediu_humano: 'Quer falar com gente. Diga o seu nome primeiro.',
  equipe: 'A IA chamou você. Leia a conversa e responda.',
  padrao: 'Leia a conversa e ofereça um horário.',
};

export const dicaPara = row => DICAS_P3[row?.motivo] || DICAS_P3.padrao;

// Retorno dele de 30/11: "o mínimo do mínimo de texto". No cartãozinho
// "Para este caso" cabe uma linha de até 8 palavras; a dica que passa disso
// fica só com a ÚLTIMA frase, que é a ação ("Peça desculpas e ofereça um
// dia."). A primeira frase repete o rótulo do card.
export const dicaCurta = (row, maxPalavras = 8) => {
  const dica = dicaPara(row);
  if (dica.split(/\s+/).length <= maxPalavras) return dica;
  const frases = dica.match(/[^.!?]+[.!?]?/g) || [dica];
  return frases[frases.length - 1].trim();
};

// ── ORIENTAÇÃO POR TEMPERATURA (retorno dele de 30/11) ───────────────────
// Uma linha curta por temperatura, no cartãozinho "Por temperatura".
export const ORIENTACAO_TEMP = {
  quente: 'Responda agora e ofereça horário',
  morno: 'Retome com uma pergunta',
  frio: 'Mensagem curta, sem insistir',
};

// ── ORDEM DE TOQUE (item 442, 30/11 noite) ───────────────────────────────
// Ele: "as cores são uma ferramenta de orientação: o verde é o que ela
// precisa tocar primeiro, o amarelo é menos e o vermelho o menos
// prioritário". Oportunidade (chave `quente`) = verde = 1º; morno = amarelo
// = 2º; frio = vermelho = 3º. O número vai junto da cor, do ícone e da
// palavra (nunca só a cor).
export const ORDEM_TOQUE = {
  quente: { ordem: 1, titulo: 'Quentes primeiro' },
  morno: { ordem: 2, titulo: 'Mornos depois' },
  frio: { ordem: 3, titulo: 'Frios por último' },
};

// ── O QUE CADA PESSOA VÊ NO PAINEL 3 (item 442) ──────────────────────────
// Dois nós do catálogo de acessos decidem (não o papel de administrador):
//   • `inicio.indicadores` ("Painel completo"): números da jornada,
//     macroindicadores e gráficos de métricas. Sem ele = o painel SIMPLES
//     da equipe: cabeçalho, jogo do dia, cards de ação e orientações;
//   • `cifrao` ("Valores em R$"): qualquer valor em dinheiro. Sem ele, o
//     bloco de dinheiro some (nada de "R$ —").
// O administrador tem tudo e pode ligar "Ver como a equipe", que simula a
// pessoa sem os dois nós.
export const acessoDoPainel = ({
  ehAdmin = false,
  indicadores = false,
  cifrao = false,
  verComoEquipe = false,
} = {}) => {
  if (ehAdmin && verComoEquipe) return { completo: false, cifrao: false };
  return {
    completo: !!(ehAdmin || indicadores),
    cifrao: !!(ehAdmin || cifrao),
  };
};

// ── CORES DOS MOTIVOS (donut "Motivos em aberto", retorno dele de 30/11) ──
// Oito tons sem par vermelho × verde (Dr. Henrique é daltônico) e sempre o
// mesmo tom para o mesmo motivo. Dez motivos para oito tons: quando dois
// motivos de tom igual aparecem juntos, o segundo pega o próximo tom livre.
export const CORES_MOTIVOS = [
  '#2563eb', // azul
  '#7c3aed', // roxo
  '#0891b2', // ciano
  '#d97706', // âmbar
  '#ea580c', // laranja
  '#db2777', // rosa
  '#64748b', // cinza-azulado
  '#4338ca', // índigo
];
const COR_DO_MOTIVO = {
  a_um_passo: 0,
  reservou_sem_gravar: 1,
  horario_recusado: 2,
  sem_resposta: 3,
  agendar_agora: 7,
  retomar: 5,
  negado: 4,
  nao_atende: 6,
  pediu_humano: 1,
  equipe: 2,
};
// os dois que pegam emprestado o tom de outro motivo
const DIVIDEM_COR = ['pediu_humano', 'equipe'];
const COR_OUTROS = '#94a3b8';

// o rótulo curto volta para o código do motivo (as linhas chegam agrupadas
// pelo rótulo); rótulo novo do servidor ganha um tom pelas letras
const MOTIVO_DO_ROTULO = Object.fromEntries(
  Object.entries(MOTIVOS_P3).map(([codigo, rotulo]) => [rotulo, codigo])
);
const indiceDaCor = rotulo => {
  const codigo = MOTIVO_DO_ROTULO[rotulo];
  if (codigo) return COR_DO_MOTIVO[codigo];
  const soma = [...String(rotulo || '')].reduce(
    (s, letra) => s + letra.charCodeAt(0),
    0
  );
  return soma % CORES_MOTIVOS.length;
};

// [{ label, values: [n] }] → fatias do DonutChart. O DonutChart junta tudo
// depois da 6ª fatia; aqui já vêm 5 motivos + "Outros" para a cor de cada
// motivo não mudar lá dentro.
export const fatiasDosMotivos = (motivos, maxFatias = 6) => {
  const lista = (motivos || [])
    .map(m => ({ label: m.label, value: Number(m.values?.[0]) || 0 }))
    .filter(m => m.value > 0)
    .sort((a, b) => b.value - a.value);
  const cabe =
    lista.length <= maxFatias ? lista : lista.slice(0, maxFatias - 1);
  const resto = lista.slice(cabe.length);
  // os donos de cada tom escolhem primeiro; quem divide o tom (e rótulo
  // novo do servidor) fica com o próximo livre se o dono estiver no gráfico
  const usadas = new Set();
  const corDe = {};
  const dono = m => !DIVIDEM_COR.includes(MOTIVO_DO_ROTULO[m.label]);
  [...cabe.filter(dono), ...cabe.filter(m => !dono(m))].forEach(m => {
    let i = indiceDaCor(m.label);
    for (let n = 0; n < CORES_MOTIVOS.length && usadas.has(i); n += 1) {
      i = (i + 1) % CORES_MOTIVOS.length;
    }
    usadas.add(i);
    corDe[m.label] = CORES_MOTIVOS[i];
  });
  const fatias = cabe.map(m => ({ key: m.label, ...m, color: corDe[m.label] }));
  if (resto.length) {
    fatias.push({
      key: 'outros',
      label: 'Outros',
      value: resto.reduce((s, m) => s + m.value, 0),
      color: COR_OUTROS,
    });
  }
  return fatias;
};

// ── ELOGIO DO DIA (no lugar do "Boa tarde") ──────────────────────────────
// Adjetivos que servem para qualquer pessoa (sem -o/-a). `{nome}` sempre
// no começo ("{nome}, …") ou no fim (", {nome}.") para dar para tirar quando
// não há nome.
export const ELOGIOS = [
  ['{nome}, você é incrível.', 'Repita comigo: eu sou incrível.'],
  ['{nome}, você é brilhante.', 'Repita comigo: eu sou brilhante.'],
  ['{nome}, você é capaz de tudo.', 'Repita comigo: eu sou capaz.'],
  ['{nome}, você é imparável.', 'Repita comigo: ninguém me para.'],
  ['{nome}, você é especial.', 'Repita comigo: eu faço a diferença.'],
  ['{nome}, você é excelente.', 'Repita comigo: eu sou excelente.'],
  [
    '{nome}, você é uma máquina de vencer.',
    'Repita comigo: eu nasci para vencer.',
  ],
  ['{nome}, você é nota mil.', 'Repita comigo: hoje eu sou nota mil.'],
  [
    '{nome}, você é gente que faz acontecer.',
    'Repita comigo: eu faço acontecer.',
  ],
  ['Hoje é dia de vencer, {nome}.', 'Repita comigo: hoje eu venço.'],
  ['{nome}, você é forte e gentil.', 'Repita comigo: eu sou forte.'],
  ['{nome}, você é luz nesta equipe.', 'Repita comigo: eu levo luz.'],
  [
    '{nome}, cada resposta sua muda uma vida.',
    'Repita comigo: eu cuido de pessoas.',
  ],
  ['{nome}, você é inteligente demais.', 'Repita comigo: eu sou inteligente.'],
  ['Hoje vai dar certo, {nome}.', 'Repita comigo: hoje vai dar certo.'],
  ['{nome}, você é admirável.', 'Repita comigo: eu me orgulho de mim.'],
].map(([linha1, linha2]) => ({ linha1, linha2 }));

// dia do ano (1 a 366), no fuso do navegador: a mesma escolha o dia inteiro
export const diaDoAno = (date = new Date()) => {
  const d = new Date(date);
  const inicio = new Date(d.getFullYear(), 0, 0);
  return Math.floor((d - inicio) / 86400000);
};

const colocarNome = (texto, nome) => {
  if (nome) return texto.replace('{nome}', nome);
  const semNome = texto.replace('{nome}, ', '').replace(', {nome}', '');
  return semNome.charAt(0).toUpperCase() + semNome.slice(1);
};

export const elogioDoDia = (nome, date = new Date()) => {
  const { linha1, linha2 } = ELOGIOS[diaDoAno(date) % ELOGIOS.length];
  return { linha1: colocarNome(linha1, primeiroNome(nome)), linha2 };
};

// ── JOGO DO DIA ──────────────────────────────────────────────────────────
// Anel = resolvidos hoje ÷ (resolvidos hoje + quentes ainda em aberto).
// "Resolvido hoje" usa só o que a linha do vigia GRAVA, sem inventar pontos:
//   • `visto_at` de hoje: alguém da equipe marcou "Visto" hoje (a linha
//     continua com o carimbo mesmo depois que o caso vira "agendou" ou
//     "resolvido");
//   • `fechado_at` de hoje com status agendou/resolvido: o caso fechou hoje
//     (consulta gravada ou a equipe assumiu). Hoje o servidor grava
//     `fechado_at` no carimbo mas ainda não manda na linha; quando mandar,
//     passa a contar sozinho.
// `acao_at` NÃO conta: é o que a IA/vigia fez (retomou, abriu tarefa), não
// o que a equipe resolveu. Casos descartados nem chegam à tela.
const FECHADOS = ['agendou', 'resolvido'];

const mesmoDia = (iso, now) => {
  if (!iso) return false;
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return false;
  return d.toDateString() === new Date(now).toDateString();
};

export const resolvidoHoje = (row, now = new Date()) => {
  if (row?.status === 'descartado' || row?.status === 'expirado') return false;
  if (mesmoDia(row?.visto_at, now)) return true;
  return FECHADOS.includes(row?.status) && mesmoDia(row?.fechado_at, now);
};

//
// Retorno dele de 30/11: "esse jogo do dia… de TODOS os leads". O anel
// grande passa a ser `total` (feitos ÷ feitos + todos em aberto) e cada
// temperatura tem o seu (`porTemp`), com a MESMA regra do "feito". Um caso
// feito conta na temperatura que ele tem agora. `feitos`, `faltam` e `pct`
// soltos continuam com o sentido antigo (todos os feitos × quentes em aberto).
const pctDe = (feitos, faltam) =>
  feitos + faltam ? Math.round((feitos / (feitos + faltam)) * 100) : 0;

export const progressoDoDia = (rows, now = new Date()) => {
  const lista = rows || [];
  const porTemp = TEMPERATURAS.reduce((acc, t) => {
    acc[t] = { feitos: 0, faltam: 0, pct: 0 };
    return acc;
  }, {});
  lista.forEach(row => {
    const feito = resolvidoHoje(row, now);
    if (!feito && row?.status !== 'aberto') return;
    porTemp[temperaturaDe(row, now)][feito ? 'feitos' : 'faltam'] += 1;
  });
  TEMPERATURAS.forEach(t => {
    porTemp[t].pct = pctDe(porTemp[t].feitos, porTemp[t].faltam);
  });
  const feitos = TEMPERATURAS.reduce((s, t) => s + porTemp[t].feitos, 0);
  const todosFaltam = TEMPERATURAS.reduce((s, t) => s + porTemp[t].faltam, 0);
  const faltam = porTemp.quente.faltam;
  return {
    feitos,
    faltam,
    pct: pctDe(feitos, faltam),
    total: { feitos, faltam: todosFaltam, pct: pctDe(feitos, todosFaltam) },
    porTemp,
  };
};
