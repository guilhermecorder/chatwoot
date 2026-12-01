// ✨ CONVERSAS 2.0 (item 439, 30/11/2026) — a lógica pura do segundo ambiente
// de conversas: a IA atende todo mundo e organiza do mais quente para o mais
// frio; a atendente só entra no que precisa de gente. Aqui ficam o período,
// o mapa (Novo contato → Orçamento → Agendou), as filas, os filtros, a barra
// "Como foi atendido", a próxima conversa da fila e os textos curtos.
// Nada aqui fala com o servidor: a tela (Conversas2Page) passa o que veio de
// CrmAPI.getTriage / getTriageRows e recebe o pronto.
import {
  periodParams,
  periodPresetsWith,
  periodRangeFor,
} from 'dashboard/helper/cevicoPeriod';

// ── PERÍODO (ajuste 442, retorno dele de 30/11 noite) ────────────────────
// "As conversas são as conversas": a LISTA não tem período (o que está em
// cada fila agora). Os NÚMEROS (resumo, mapa e a IA no atendimento) seguem
// UMA régua, a de sempre (PeriodRuler, com "Hoje + ontem"), lembrada neste
// navegador como no Meu Painel 3.
export const PERIODO_CHAVE = 'cevico_c2_numeros_periodo';
export const PERIODO_EXTRAS = ['last2'];
export const PERIODO_PADRAO = 'last7';

// o que estava guardado (texto JSON) → { preset, from, to }; estragado ou
// vazio: 7 dias. Personalizado só com De e Até.
export const lerPeriodoNumeros = (texto, now = new Date()) => {
  const padrao = { preset: PERIODO_PADRAO, ...periodRangeFor('last7', now) };
  let salvo = null;
  try {
    salvo = JSON.parse(texto || 'null');
  } catch {
    return padrao;
  }
  if (salvo?.preset === 'custom' && salvo.from && salvo.to) {
    return { preset: 'custom', from: salvo.from, to: salvo.to };
  }
  if (periodPresetsWith(PERIODO_EXTRAS).some(p => p.key === salvo?.preset)) {
    return { preset: salvo.preset, ...periodRangeFor(salvo.preset, now) };
  }
  return padrao;
};

// os parâmetros dos números (GET crm/triage?parte=numeros e crm/triage/ia)
export const paramsDosNumeros = periodo => ({
  parte: 'numeros',
  ...periodParams(periodo || { preset: PERIODO_PADRAO }),
});
export const paramsDaIa = periodo =>
  periodParams(periodo || { preset: PERIODO_PADRAO });
export const chaveDoPeriodo = periodo =>
  periodo?.preset === 'custom'
    ? `custom:${periodo.from}:${periodo.to}`
    : periodo?.preset || PERIODO_PADRAO;

// ── FILAS (para onde a IA mandou cada conversa) ─────────────────────────
// cor nunca sozinha: toda fila tem ícone e palavra
export const FILAS = {
  sem_atendimento: {
    rotulo: 'Sem atendimento',
    icone: 'i-lucide-triangle-alert',
  },
  para_voce: { rotulo: 'Para você', icone: 'i-lucide-hand' },
  ia_cuidando: { rotulo: 'IA cuidando', icone: 'i-lucide-bot' },
  follow_up: { rotulo: 'Em follow-up', icone: 'i-lucide-alarm-clock' },
  encerrada: { rotulo: 'Encerradas', icone: 'i-lucide-circle-check' },
  agendou: { rotulo: 'Agendaram', icone: 'i-lucide-calendar-check' },
};

// as duas filas em que a atendente trabalha (aberto | visto)
export const FILAS_DE_TRABALHO = ['sem_atendimento', 'para_voce'];
export const ehDeTrabalho = fila => FILAS_DE_TRABALHO.includes(fila);

// a chavinha da lista: "Para você" junta as duas filas de trabalho
export const ABAS = [
  { key: 'para_voce', ...FILAS.para_voce },
  { key: 'ia_cuidando', ...FILAS.ia_cuidando },
  { key: 'follow_up', ...FILAS.follow_up },
  { key: 'encerrada', ...FILAS.encerrada },
  { key: 'agendou', ...FILAS.agendou },
];
export const abaDaFila = fila => (ehDeTrabalho(fila) ? 'para_voce' : fila);

// o número pode vir puro (12) ou como fila ({ total: 12 })
export const numero = valor => {
  if (typeof valor === 'number' && Number.isFinite(valor)) return valor;
  const total = Number(valor?.total);
  return Number.isFinite(total) ? total : 0;
};

export const filaPorChave = (filas, key) =>
  (filas || []).find(f => f?.key === key) || null;

// ── O MAPA (o desenho dele: três etapas, e o que houve com cada um) ──────
// Em cada linha: de qual fila e sub-fila sai o número. Os títulos dos grupos
// dizem QUEM cuida (gente, IA, já resolvido).
// Retorno de 30/11 ("as cores são uma ferramenta de orientação"): cada grupo
// leva um TOM que diz onde ela toca primeiro:
//   verde    = precisa de gente (toque primeiro)
//   ia       = a IA está cuidando (outra cor, apagado: não precisa tocar)
//   vermelho = a IA resolveu (por último)
//   marca    = quem agendou (azul da marca, só leitura)
// `depois: true` = linha de follow-up que talvez peça um olhar depois (fio
// amarelo à esquerda).
const LINHAS_CONVERSA = [
  {
    key: 'gente',
    titulo: 'Precisa de gente',
    tom: 'verde',
    linhas: [
      {
        fila: 'sem_atendimento',
        rotulo: 'Sem atendimento',
        icone: FILAS.sem_atendimento.icone,
      },
      { fila: 'para_voce', rotulo: 'Para você', icone: FILAS.para_voce.icone },
    ],
  },
  {
    key: 'ia',
    titulo: 'A IA está cuidando',
    tom: 'ia',
    linhas: [
      {
        fila: 'ia_cuidando',
        sub: 'ia_conversando',
        rotulo: 'IA conversando',
        icone: 'i-lucide-bot',
      },
      {
        fila: 'ia_cuidando',
        sub: 'equipe_conversando',
        rotulo: 'Equipe conversando',
        icone: 'i-lucide-users-round',
      },
      {
        fila: 'follow_up',
        sub: 'sem_resposta',
        rotulo: 'Sem resposta',
        icone: 'i-lucide-message-circle-off',
      },
      {
        fila: 'follow_up',
        sub: 'adiou',
        rotulo: 'Pediu um tempo',
        icone: 'i-lucide-hourglass',
        depois: true,
      },
      {
        fila: 'follow_up',
        sub: 'salvou_contato',
        rotulo: 'Salvou o contato',
        icone: 'i-lucide-bookmark',
        depois: true,
      },
    ],
  },
  {
    key: 'resolveu',
    titulo: 'A IA resolveu',
    tom: 'vermelho',
    linhas: [
      {
        fila: 'encerrada',
        sub: 'recusou',
        rotulo: 'Não quis',
        icone: 'i-lucide-thumbs-down',
      },
      {
        fila: 'encerrada',
        sub: 'encerrada',
        rotulo: 'Conversa encerrada',
        icone: 'i-lucide-circle-check',
      },
    ],
  },
];
const LINHAS_AGENDOU = [
  {
    key: 'agendou',
    titulo: 'Quem agendou',
    tom: 'marca',
    linhas: [
      {
        fila: 'agendou',
        sub: 'so_ia',
        rotulo: 'Só com a IA',
        icone: 'i-lucide-bot',
      },
      {
        fila: 'agendou',
        sub: 'com_pessoa',
        rotulo: 'Com uma pessoa',
        icone: 'i-lucide-user-round',
      },
    ],
  },
];

// grupos de linhas de uma etapa, cada linha com o seu total (zero fica,
// apagadinho: o mapa não muda de forma)
export const gruposDaEtapa = etapa => {
  const modelo = etapa?.key === 'agendou' ? LINHAS_AGENDOU : LINHAS_CONVERSA;
  return modelo.map(grupo => ({
    ...grupo,
    linhas: grupo.linhas.map(linha => ({
      ...linha,
      etapa: etapa?.key || '',
      total: numero(
        linha.sub ? etapa?.sub?.[linha.sub] : etapa?.filas?.[linha.fila]
      ),
    })),
  }));
};

// ── FILTRO (o que a lista mostra) ────────────────────────────────────────
// { aba, etapa, fila, sub }: o mapa preenche os quatro; a chavinha só a aba
export const filtroInicial = () => ({
  aba: 'para_voce',
  etapa: '',
  fila: '',
  sub: '',
});

export const filtroDaLinha = linha => ({
  aba: abaDaFila(linha.fila),
  etapa: linha.etapa || '',
  fila: linha.fila || '',
  sub: linha.sub || '',
});

export const mesmaLinha = (filtro, linha) =>
  !!filtro &&
  filtro.etapa === (linha.etapa || '') &&
  filtro.fila === (linha.fila || '') &&
  filtro.sub === (linha.sub || '');

// a chavinha limpa etapa, fila e sub; qualquer um deles = recorte do mapa
// (ou da legenda "Esperando você" / "Sem atendimento" do cabeçalho)
export const temRecorte = filtro =>
  !!(filtro?.etapa || filtro?.fila || filtro?.sub);

export const filtroDaAba = aba => ({ ...filtroInicial(), aba });
export const filtroDaFila = fila => ({
  ...filtroInicial(),
  aba: abaDaFila(fila),
  fila,
});

// a linha passa no recorte do mapa? (as filas de trabalho filtram aqui)
export const combina = (row, filtro) => {
  if (!filtro) return true;
  if (filtro.etapa && row?.etapa !== filtro.etapa) return false;
  if (filtro.fila && row?.fila !== filtro.fila) return false;
  if (filtro.sub && row?.sub !== filtro.sub) return false;
  return true;
};

// parâmetros de getTriageRows (só para as filas que não são de trabalho);
// sem período (ajuste 442): a lista é o que está em cada fila agora
export const paramsDaFila = (filtro, limit = 60) => {
  const params = { fila: filtro.fila || filtro.aba, limit };
  if (filtro.etapa) params.etapa = filtro.etapa;
  if (filtro.sub) params.sub = filtro.sub;
  return params;
};
export const chaveDoFiltro = filtro =>
  [filtro.fila || filtro.aba, filtro.etapa, filtro.sub].join('|');

// "Orçamento enviado · Sem resposta" (a pílula removível acima da lista)
export const rotuloDoRecorte = (filtro, etapas) => {
  if (!temRecorte(filtro)) return '';
  const etapa = (etapas || []).find(e => e?.key === filtro.etapa);
  const linha = gruposDaEtapa(etapa || { key: filtro.etapa })
    .flatMap(g => g.linhas)
    .find(l => l.fila === filtro.fila && (l.sub || '') === filtro.sub);
  return [etapa?.label, linha?.rotulo].filter(Boolean).join(' · ');
};

// ── AS FILAS DE TRABALHO ─────────────────────────────────────────────────
export const estaAberta = row => row?.status !== 'visto';

// a lista "Para você": na ordem do servidor, abertos ou vistos
export const listaDeTrabalho = (rows, { vistos = false, filtro } = {}) =>
  (rows || []).filter(
    row =>
      ehDeTrabalho(row?.fila) &&
      estaAberta(row) === !vistos &&
      combina(row, filtro)
  );

// depois de responder: a PRÓXIMA aberta abaixo da atual (ou a primeira)
export const proximaAberta = (lista, atualId) => {
  const abertas = (lista || []).filter(estaAberta);
  const indice = (lista || []).findIndex(r => r.conversation_id === atualId);
  const depois = (lista || [])
    .slice(indice + 1)
    .find(r => estaAberta(r) && r.conversation_id !== atualId);
  return depois || abertas.find(r => r.conversation_id !== atualId) || null;
};

// ── NÚMEROS DO CABEÇALHO ─────────────────────────────────────────────────
// Cores da barra: azul, roxo, amarelo, laranja (nada de vermelho × verde,
// Dr. Henrique é daltônico) e cada parte com o SEU ícone.
export const PARTES_ATENDIMENTO = [
  {
    key: 'so_ia',
    rotulo: 'Só a IA',
    icone: 'i-lucide-bot',
    classe: 'c2-parte-ia',
  },
  {
    key: 'com_pessoa',
    rotulo: 'Com uma pessoa',
    icone: 'i-lucide-user-round',
    classe: 'c2-parte-gente',
  },
  {
    key: 'esperando',
    rotulo: 'Esperando você',
    icone: 'i-lucide-hourglass',
    classe: 'c2-parte-espera',
    fila: 'para_voce',
  },
  {
    key: 'sem_atendimento',
    rotulo: 'Sem atendimento',
    icone: 'i-lucide-triangle-alert',
    classe: 'c2-parte-sem',
    fila: 'sem_atendimento',
  },
];

export const partesAtendimento = resumo => {
  const partes = PARTES_ATENDIMENTO.map(p => ({
    ...p,
    valor: numero(resumo?.[p.key]),
  }));
  const soma = partes.reduce((s, p) => s + p.valor, 0);
  return partes.map(p => ({
    ...p,
    pct: soma ? (p.valor * 100) / soma : 0,
  }));
};

export const pctInteiro = valor => {
  const n = Number(valor);
  if (!Number.isFinite(n)) return 0;
  return Math.max(0, Math.min(100, Math.round(n)));
};

// ── TEXTOS CURTOS ────────────────────────────────────────────────────────
export const formatar = n => Number(n || 0).toLocaleString('pt-BR');

// ── INSIGHT DO DIA (o bloco da direita do resumo, ajuste 442) ────────────
// UMA frase curta, tirada dos dados, sem IA. A ordem diz o que importa mais:
//   1. tem gente SEM atendimento agora (a lista, sem período) → comece por elas;
//   2. tem gente esperando você agora → quantas;
//   3. ninguém esperando: quanto a IA resolveu sozinha no período;
//   4. tudo atendido.
// `filas` = as filas da LISTA (agora); `resumo` = os números do período.
// Devolve { icone, texto } ou null (sem dados ainda).
const plural = (n, um, varios) => (n === 1 ? um : varios);
export const insightDoDia = ({ filas, resumo, esperando } = {}) => {
  const sem = numero(filaPorChave(filas, 'sem_atendimento'));
  if (sem > 0) {
    const quem = plural(sem, 'conversa', 'conversas');
    return {
      icone: 'i-lucide-triangle-alert',
      texto: `${formatar(sem)} ${quem} sem atendimento agora.`,
    };
  }
  const espera = numero(esperando);
  if (espera > 0) {
    const quem = plural(espera, 'pessoa esperando', 'pessoas esperando');
    return {
      icone: 'i-lucide-hand',
      texto: `${formatar(espera)} ${quem} você agora.`,
    };
  }
  const pct = resumo?.pct_so_ia;
  if (pct !== null && pct !== undefined && Number.isFinite(Number(pct))) {
    return {
      icone: 'i-lucide-bot',
      texto: `A IA resolveu ${pctInteiro(pct)}% sozinha.`,
    };
  }
  if (filas || resumo) {
    return { icone: 'i-lucide-badge-check', texto: 'Ninguém esperando agora.' };
  }
  return null;
};

// "há 5 min", "há 2 h", "há 3 dias"
export const haQuanto = (iso, now = new Date()) => {
  const t = Date.parse(iso || '');
  if (Number.isNaN(t)) return '';
  const minutos = Math.max(0, Math.round((new Date(now) - t) / 60000));
  if (minutos < 60) return `há ${minutos} min`;
  const horas = Math.round(minutos / 60);
  if (horas < 48) return `há ${horas} h`;
  return `há ${Math.round(horas / 24)} dias`;
};

const pad = n => String(n).padStart(2, '0');
export const diaMes = iso => {
  const d = new Date(iso || '');
  if (Number.isNaN(d.getTime())) return '';
  return `${pad(d.getDate())}/${pad(d.getMonth() + 1)}`;
};

// linha de baixo do card nas filas só de leitura
export const metaDaLinha = (row, now = new Date()) =>
  [
    row?.inbox,
    haQuanto(row?.ultima_at, now),
    row?.fila === 'follow_up' && row?.proximo_toque
      ? `volta em ${diaMes(row.proximo_toque)}`
      : '',
  ]
    .filter(Boolean)
    .join(' · ');

// ── O BALÃO / A CONVERSA ─────────────────────────────────────────────────
// o "contato" que o ConversationChatModal espera (o mesmo do Meu Painel 3)
export const contatoDaLinha = (row, inboxes = []) => {
  const caixa = (inboxes || []).find(i => i.name === row?.inbox);
  return {
    contact_id: row?.contact_id,
    name: row?.name,
    labels: [],
    last_conversation_id: row?.conversation_id,
    last_conversation: {
      inbox_id: row?.inbox_id ?? caixa?.id,
      inbox_name: row?.inbox,
      channel_type: row?.channel_type ?? caixa?.channel_type,
      status: 'open',
    },
  };
};

// Ela respondeu na conversa aberta? Conta só mensagem de SAÍDA, pública,
// gravada (id de número), escrita por ESTA pessoa depois de abrir a
// conversa. Mensagem da IA ou de robô (sem remetente, ou marcada como
// automática) não conta.
const SAIDA = 1;
// as marcas que o servidor põe em toda mensagem automática (item 212)
const MARCAS_AUTOMATICAS = [
  'cevico_auto',
  'cevico_ia_agent',
  'cevico_followup_bot_id',
  'cevico_journey',
];
const automatica = m =>
  MARCAS_AUTOMATICAS.some(marca => !!m.additional_attributes?.[marca]);
export const respostaDela = (mensagens, { eu, desde, conhecidas }) =>
  (mensagens || []).find(m => {
    if (!m || typeof m.id !== 'number') return false;
    if (conhecidas?.has(m.id)) return false;
    if (m.message_type !== SAIDA || m.private) return false;
    if (automatica(m)) return false;
    const remetente = m.sender_id ?? m.sender?.id;
    const tipo = String(m.sender_type || m.sender?.type || '').toLowerCase();
    if (tipo !== 'user' || remetente !== eu) return false;
    return Number(m.created_at || 0) >= desde;
  }) || null;

// ── A IA NO ATENDIMENTO (retorno dele de 30/11) ─────────────────────────
// "algum indicador que aponte o quanto que a IA realmente está conseguindo
// cuidar, o quanto a IA está sendo assertiva, o quanto de agendamento está
// sendo feito por IA, o quanto está sendo feito por pessoa, quantas mensagens
// reais a pessoa está mandando". Quatro mini dashboards (C2IA) sobre
// CrmAPI.getTriageIa; aqui só a conta pura.
// O período é o da régua única dos números (paramsDaIa); a faixa não tem mais
// chavinha própria (ajuste 442). Só a escolha de abrir/fechar fica guardada.
export const IA_ABERTO_CHAVE = 'cevico_c2_ia_aberto';

// as mesmas cores do "quem resolve" do Painel 3 (sem verde × vermelho)
export const COR_IA = '#2563eb';
export const COR_EQUIPE = '#7e22ce';
export const COR_OUTRO = '#c4b5fd';

const valorOuNulo = v =>
  v === null || v === undefined || !Number.isFinite(Number(v))
    ? null
    : Number(v);

// a seta contra o período anterior, SEMPRE com palavra (nunca só cor).
// pontos: true = a diferença de uma taxa (em pontos); senão, em %.
export const variacaoIa = (atual, anterior, { pontos = false } = {}) => {
  const a = valorOuNulo(atual);
  const b = valorOuNulo(anterior);
  if (a === null || b === null || (!pontos && b === 0)) {
    return {
      sentido: 'sem_base',
      icone: 'i-lucide-minus',
      texto: 'sem comparação',
      classe: 'p3-var-igual',
    };
  }
  const quanto = pontos
    ? Math.round(Math.abs(a - b))
    : Math.round((Math.abs(a - b) / b) * 100);
  if (!quanto) {
    return {
      sentido: 'igual',
      icone: 'i-lucide-equal',
      texto: 'igual',
      classe: 'p3-var-igual',
    };
  }
  const unidade = pontos ? ' pts' : '%';
  return a > b
    ? {
        sentido: 'sobe',
        icone: 'i-lucide-arrow-up',
        texto: `subiu ${quanto}${unidade}`,
        classe: 'p3-var-sobe',
      }
    : {
        sentido: 'desce',
        icone: 'i-lucide-arrow-down',
        texto: `caiu ${quanto}${unidade}`,
        classe: 'p3-var-desce',
      };
};

// "2026-11-30" → "30/11" (sem fuso: o dia já vem de São Paulo)
export const diaCurto = dia => {
  const [, m, d] = String(dia || '').split('-');
  return m && d ? `${d}/${m}` : '';
};

// até 5 atendentes pelo total; o resto somado em "Outros"
export const atendentesTop = (lista, max = 5) => {
  const todos = [...(lista || [])].sort(
    (a, b) => numero(b?.total) - numero(a?.total)
  );
  const topo = todos.slice(0, max).map(p => ({
    nome: p?.nome || 'Sem nome',
    total: numero(p?.total),
    agendamento: numero(p?.agendamento),
    outro: numero(p?.outro),
  }));
  const resto = todos.slice(max);
  if (!resto.length) return topo;
  return [
    ...topo,
    resto.reduce(
      (acc, p) => ({
        ...acc,
        total: acc.total + numero(p?.total),
        agendamento: acc.agendamento + numero(p?.agendamento),
        outro: acc.outro + numero(p?.outro),
      }),
      { nome: 'Outros', total: 0, agendamento: 0, outro: 0 }
    ),
  ];
};

// os quatro mini dashboards prontos para desenhar
export const blocosIa = dados => {
  const c = dados?.cuidou || {};
  const a = dados?.acertou || {};
  const g = dados?.agendamentos || {};
  const m = dados?.mensagens || {};
  const serie = dados?.serie || [];
  const cuidou = {
    pct: valorOuNulo(c.atual?.pct_so_ia),
    soIa: numero(c.atual?.so_ia),
    base: numero(c.atual?.respondidas),
    variacao: variacaoIa(c.atual?.pct_so_ia, c.anterior?.pct_so_ia, {
      pontos: true,
    }),
    linha: serie.map(d => valorOuNulo(d?.pct_so_ia)),
    dias: serie.map(d => diaCurto(d?.dia)),
  };
  const acertou = {
    pct: valorOuNulo(a.atual?.pct),
    resolveu: numero(a.atual?.resolveu),
    base: numero(a.atual?.ia_atuou),
    variacao: variacaoIa(a.atual?.pct, a.anterior?.pct, { pontos: true }),
    definicao: a.definicao || '',
  };
  const agendou = {
    total: numero(g.atual?.total),
    ia: numero(g.atual?.ia),
    equipe: numero(g.atual?.equipe),
    soIa: numero(g.atual?.so_ia_sem_pessoa),
    variacao: variacaoIa(g.atual?.total, g.anterior?.total),
    fatias: [
      { key: 'ia', label: 'IA', value: numero(g.atual?.ia), color: COR_IA },
      {
        key: 'equipe',
        label: 'Equipe',
        value: numero(g.atual?.equipe),
        color: COR_EQUIPE,
      },
    ],
  };
  const mensagens = {
    total: numero(m.atual?.total),
    agendamento: numero(m.atual?.agendamento),
    outro: numero(m.atual?.outro),
    variacao: variacaoIa(m.atual?.total, m.anterior?.total),
    atendentes: atendentesTop(m.atual?.atendentes),
  };
  return { cuidou, acertou, agendou, mensagens };
};

// nada para mostrar ainda (nenhuma conversa respondida, consulta ou mensagem)
export const semDadosIa = dados =>
  !numero(dados?.cuidou?.atual?.respondidas) &&
  !numero(dados?.acertou?.atual?.ia_atuou) &&
  !numero(dados?.agendamentos?.atual?.total) &&
  !numero(dados?.mensagens?.atual?.total);
