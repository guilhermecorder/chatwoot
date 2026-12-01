// ☀️🚦 CONVERSAS 2.0 da LIFE (01/12/2026) — a lógica pura da tela. Pedido do
// Guilherme, com o Fernando afastado: "um ótimo filtro para que a pessoa
// consiga atender apenas o que está mais quente… traz aquela tecnologia da
// CEVICO para o sistema da LIFE". É o item 439 da CEVICO (cevicoConversas2)
// com as filas, as etapas e as palavras da venda de energia solar.
// Nada aqui fala com o servidor: a tela (LifeConversas2Page) passa o que veio
// de CrmAPI.getLifeTriage / getLifeTriageRows e recebe o pronto.
import {
  PERIOD_PRESETS,
  periodParams,
  periodRangeFor,
} from 'dashboard/helper/cevicoPeriod';
import { primeiroNome } from 'dashboard/helper/cevicoPainel3';
import { DICAS_LIFE, tempoEsperando } from 'dashboard/helper/lifePainel3';

// ── PERÍODO: só os NÚMEROS têm período; a lista é o que está na fila agora ──
export const PERIODO_CHAVE = 'life_c2_numeros_periodo';
export const PERIODO_PADRAO = 'last7';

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
  if (PERIOD_PRESETS.some(p => p.key === salvo?.preset)) {
    return { preset: salvo.preset, ...periodRangeFor(salvo.preset, now) };
  }
  return padrao;
};

export const paramsDosNumeros = periodo => ({
  parte: 'numeros',
  ...periodParams(periodo || { preset: PERIODO_PADRAO }),
});
export const chaveDoPeriodo = periodo =>
  periodo?.preset === 'custom'
    ? `custom:${periodo.from}:${periodo.to}`
    : periodo?.preset || PERIODO_PADRAO;

// ── FILAS (cor nunca sozinha: toda fila tem ícone e palavra) ─────────────
export const FILAS = {
  sem_atendimento: {
    rotulo: 'Sem atendimento',
    icone: 'i-lucide-triangle-alert',
  },
  para_voce: { rotulo: 'Para você', icone: 'i-lucide-hand' },
  ia_cuidando: { rotulo: 'IA cuidando', icone: 'i-lucide-bot' },
  follow_up: { rotulo: 'Em follow-up', icone: 'i-lucide-alarm-clock' },
  encerrada: { rotulo: 'Encerradas', icone: 'i-lucide-circle-check' },
  fechou: { rotulo: 'Fecharam', icone: 'i-lucide-handshake' },
};

// as duas filas em que a pessoa trabalha (aberto | visto)
export const FILAS_DE_TRABALHO = ['sem_atendimento', 'para_voce'];
export const ehDeTrabalho = fila => FILAS_DE_TRABALHO.includes(fila);

// a chavinha da lista: "Para você" junta as duas filas de trabalho
export const ABAS = [
  { key: 'para_voce', ...FILAS.para_voce },
  { key: 'ia_cuidando', ...FILAS.ia_cuidando },
  { key: 'follow_up', ...FILAS.follow_up },
  { key: 'encerrada', ...FILAS.encerrada },
  { key: 'fechou', ...FILAS.fechou },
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

// ── O MAPA: as etapas da venda, e o que houve com cada pessoa ────────────
// Cada grupo leva um TOM que diz onde tocar primeiro, no mesmo padrão da
// temperatura da LIFE (01/12: vermelho = quente = primeiro; cinza = por último):
//   primeiro = precisa de gente (vermelho, toque primeiro)
//   ia       = a IA está cuidando (não precisa tocar)
//   ultimo   = já resolvido (cinza, por último)
//   marca    = cliente da casa (só leitura)
const GRUPO_GENTE = {
  key: 'gente',
  titulo: 'Precisa de gente',
  tom: 'primeiro',
  linhas: [
    {
      fila: 'sem_atendimento',
      rotulo: 'Sem atendimento',
      icone: FILAS.sem_atendimento.icone,
    },
    { fila: 'para_voce', rotulo: 'Para você', icone: FILAS.para_voce.icone },
  ],
};
const GRUPO_IA = {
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
    // 🙏 01/12: a última fala do cliente foi só "obrigado", "ok", 👍 ou votos
    {
      fila: 'follow_up',
      sub: 'cortesia',
      rotulo: 'Só agradeceu',
      icone: 'i-lucide-heart-handshake',
    },
  ],
};
const GRUPO_RESOLVEU = {
  key: 'resolveu',
  titulo: 'Já resolvido',
  tom: 'ultimo',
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
};
const GRUPO_FECHOU = {
  key: 'fechou',
  titulo: 'Cliente da casa',
  tom: 'marca',
  linhas: [
    {
      fila: 'fechou',
      sub: 'so_ia',
      rotulo: 'Só com a IA',
      icone: 'i-lucide-bot',
    },
    {
      fila: 'fechou',
      sub: 'com_pessoa',
      rotulo: 'Com uma pessoa',
      icone: 'i-lucide-user-round',
    },
  ],
};

// grupos de linhas de uma etapa, cada linha com o seu total (zero fica,
// apagado: o mapa não muda de forma)
export const gruposDaEtapa = etapa => {
  const modelo =
    etapa?.key === 'fechou'
      ? [GRUPO_GENTE, GRUPO_FECHOU]
      : [GRUPO_GENTE, GRUPO_IA, GRUPO_RESOLVEU];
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

// parâmetros de getLifeTriageRows (só para as filas que não são de trabalho)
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
  return [etapa?.label, linha?.rotulo || FILAS[filtro.fila]?.rotulo]
    .filter(Boolean)
    .join(' · ');
};

// ── OS FILTROS DO CABEÇALHO (01/12, Guilherme: "que outros filtros valem a
// pena… para que a pessoa tenha a garantia de que vai atender realmente as
// pessoas mais importantes") ─────────────────────────────────────────────
// Valem só nas filas de trabalho ("Para você"). A etapa da venda usa o
// mesmo recorte do mapa; os outros são chaves de ligar e desligar e somam
// (ligar dois = a pessoa passa nos dois).
export const ETAPAS_FILTRO = [
  { key: '', rotulo: 'Todas' },
  { key: 'novo_contato', rotulo: 'Novo contato' },
  { key: 'orcamento', rotulo: 'Orçamento enviado' },
  { key: 'negociacao', rotulo: 'Vistoria e proposta' },
  { key: 'fechou', rotulo: 'Cliente da casa' },
];
export const FILTROS_EXTRAS = [
  {
    key: 'fundo',
    rotulo: 'Perto de fechar',
    icone: 'i-lucide-target',
    dica: 'Já passou do orçamento: vistoria, pagamento ou proposta',
    teste: row => row?.fundo === true,
  },
  {
    key: 'cliente',
    rotulo: 'Cliente escreveu por último',
    icone: 'i-lucide-message-circle-warning',
    dica: 'A última mensagem da conversa é do cliente',
    teste: row => row?.cliente_esperando === true,
  },
  {
    key: 'ia_chamou',
    rotulo: 'A IA chamou',
    icone: 'i-lucide-bot',
    dica: 'A IA pediu uma pessoa e ninguém respondeu ainda',
    teste: row => row?.motivo === 'ia_chamou',
  },
  {
    key: 'sem_dono',
    rotulo: 'Ninguém respondeu',
    icone: 'i-lucide-triangle-alert',
    dica: 'O cliente falou e ninguém cuidou, nem a IA',
    teste: row => row?.fila === 'sem_atendimento',
  },
];
export const passaNosExtras = (row, ativos) =>
  (ativos || []).every(key => {
    const filtro = FILTROS_EXTRAS.find(f => f.key === key);
    return !filtro || filtro.teste(row);
  });
// liga ou desliga uma chave, sem repetir
export const alternarExtra = (ativos, key) =>
  (ativos || []).includes(key)
    ? ativos.filter(k => k !== key)
    : [...(ativos || []), key];

// os números do cabeçalho, sempre das ABERTAS de trabalho (quem espera agora)
export const contarAbertas = rows => {
  const abertas = (rows || []).filter(
    r => FILAS_DE_TRABALHO.includes(r?.fila) && r?.status !== 'visto'
  );
  const temperatura = { quente: 0, morno: 0, frio: 0 };
  const etapa = { '': abertas.length };
  const extras = {};
  FILTROS_EXTRAS.forEach(f => {
    extras[f.key] = 0;
  });
  abertas.forEach(r => {
    if (r.temperatura in temperatura) temperatura[r.temperatura] += 1;
    etapa[r.etapa] = (etapa[r.etapa] || 0) + 1;
    FILTROS_EXTRAS.forEach(f => {
      if (f.teste(r)) extras[f.key] += 1;
    });
  });
  return { total: abertas.length, temperatura, etapa, extras };
};

// ── AS FILAS DE TRABALHO ─────────────────────────────────────────────────
export const estaAberta = row => row?.status !== 'visto';

// a lista "Para você": na ordem do servidor (quente → morno → frio), abertos
// ou vistos
export const listaDeTrabalho = (
  rows,
  { vistos = false, filtro, extras = [] } = {}
) =>
  (rows || []).filter(
    row =>
      ehDeTrabalho(row?.fila) &&
      estaAberta(row) === !vistos &&
      combina(row, filtro) &&
      passaNosExtras(row, extras)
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

// ── NÚMEROS DO RESUMO ────────────────────────────────────────────────────
export const PARTES_ATENDIMENTO = [
  {
    key: 'so_ia',
    rotulo: 'Só a IA',
    icone: 'i-lucide-bot',
    classe: 'l2-parte-ia',
  },
  {
    key: 'com_pessoa',
    rotulo: 'Com uma pessoa',
    icone: 'i-lucide-user-round',
    classe: 'l2-parte-gente',
  },
  {
    key: 'esperando',
    rotulo: 'Esperando você',
    icone: 'i-lucide-hourglass',
    classe: 'l2-parte-espera',
    fila: 'para_voce',
  },
  {
    key: 'sem_atendimento',
    rotulo: 'Sem atendimento',
    icone: 'i-lucide-triangle-alert',
    classe: 'l2-parte-sem',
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

export const formatar = n => Number(n || 0).toLocaleString('pt-BR');

// ── A FRASE DO TOPO: o que fazer agora, tirado dos dados (sem IA) ────────
// `rows` = as linhas de trabalho abertas, na ordem do servidor.
const plural = (n, um, varios) => (n === 1 ? um : varios);
export const fraseDoAgora = rows => {
  const abertas = (rows || []).filter(
    r => ehDeTrabalho(r?.fila) && estaAberta(r)
  );
  if (!abertas.length) {
    return {
      icone: 'i-lucide-badge-check',
      texto: 'Ninguém esperando agora. A IA está cuidando do resto.',
    };
  }
  const quentes = abertas.filter(r => r.temperatura === 'quente').length;
  if (quentes) {
    return {
      icone: 'i-lucide-flame',
      texto: `${formatar(quentes)} ${plural(
        quentes,
        'pessoa quente esperando',
        'pessoas quentes esperando'
      )}. Comece por ${plural(quentes, 'ela', 'elas')}.`,
    };
  }
  return {
    icone: 'i-lucide-hand',
    texto: `${formatar(abertas.length)} ${plural(
      abertas.length,
      'pessoa esperando',
      'pessoas esperando'
    )} você. Nenhuma quente agora.`,
  };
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

// ── O CARD ───────────────────────────────────────────────────────────────
// a pílula: a etapa da venda (a coluna do cartão); sem cartão, "Novo contato"
export const etapaDaLinha = row => row?.etapa_nome || 'Novo contato';
// "Life · Orçamento Enviado": o ambiente do CRM (o funil) e a coluna
export const crmDaLinha = row =>
  [row?.funil, etapaDaLinha(row)].filter(Boolean).join(' · ');

// a linha de baixo do card
export const metaDaLinha = (row, now = new Date()) => {
  if (ehDeTrabalho(row?.fila)) {
    return [
      // "Sem atendimento" já leva o selo "Ninguém respondeu" no card
      row?.fila === 'sem_atendimento' ? '' : row?.rotulo,
      row?.assunto && row.assunto !== 'Outros' ? row.assunto : '',
      Number.isFinite(Number(row?.minutos)) && row?.minutos !== null
        ? `esperando ${tempoEsperando(row.minutos)}`
        : '',
      row?.pedidos > 1 ? `${row.pedidos} pedidos` : '',
      row?.visto_por ? `visto por ${row.visto_por}` : '',
    ]
      .filter(Boolean)
      .join(' · ');
  }
  return [
    row?.rotulo,
    haQuanto(row?.ultima_at, now),
    row?.fila === 'follow_up' && row?.proximo_toque
      ? `volta em ${diaMes(row.proximo_toque)}`
      : '',
  ]
    .filter(Boolean)
    .join(' · ');
};

// como responder: a dica da etapa da venda (a mesma do Meu Painel 3)
export const dicaDaLinha = row =>
  DICAS_LIFE[row?.etapa_key] ||
  (row?.etapa_key === 'sem' ? DICAS_LIFE.leads : DICAS_LIFE.padrao);

// ── A MENSAGEM QUE JÁ VAI ESCRITA ────────────────────────────────────────
// 🤝 01/12/2026 (Guilherme: "eu vou te ajudar com esse orçamento, vou te
// ajudar com a questão da energia solar… é como se nós estivéssemos ajudando
// ele"): toda mensagem sugerida abre com a intenção de AJUDAR. Quando a
// análise já deixou uma resposta na conversa, vale ela; sem ela, vale a
// mensagem da etapa da venda. Só preenche: quem envia é sempre a pessoa.
const SUGESTOES_LIFE = {
  leads:
    'Vou te ajudar com o seu orçamento de energia solar. Me manda uma foto da sua conta de luz?',
  sondagem:
    'Vou te ajudar com o seu orçamento de energia solar. Me manda uma foto da sua conta de luz?',
  conta:
    'Vou te ajudar com o seu orçamento de energia solar. Já estou com a sua conta de luz e te mando os valores em seguida.',
  enviado:
    'Vou te ajudar com o orçamento que você recebeu. Qual dúvida eu posso esclarecer para você?',
  investimento:
    'Vou te ajudar com a forma de pagamento da sua energia solar. Você prefere à vista, no cartão ou financiado?',
  pagamento:
    'Vou te ajudar com a forma de pagamento da sua energia solar. Você prefere à vista, no cartão ou financiado?',
  credito:
    'Vou te ajudar com o financiamento da sua energia solar. Me passa o seu CPF para eu fazer a simulação?',
  proposta:
    'Vou te ajudar a fechar a sua energia solar. Podemos marcar a vistoria técnica?',
  vistoria:
    'Vou te ajudar com a sua vistoria técnica. Qual o melhor dia e horário para você?',
  fechado: 'Vou te ajudar com o que você precisa. Me conta o que aconteceu?',
  instalado: 'Vou te ajudar com o que você precisa. Me conta o que aconteceu?',
  padrao: 'Vou te ajudar com a sua energia solar. Me conta o que você precisa?',
};

// "Oi, Ana! Aqui é o Rogério, da LIFE. Vou te ajudar com…"
export const sugestaoDaEtapa = (row, atendente = '') => {
  const nome = primeiroNome(row?.name);
  const eu = primeiroNome(atendente);
  const chave = row?.etapa_key === 'sem' ? 'leads' : row?.etapa_key;
  return [
    nome ? `Oi, ${nome}!` : 'Oi!',
    eu ? `Aqui é ${eu}, da LIFE.` : 'Aqui é da LIFE.',
    SUGESTOES_LIFE[chave] || SUGESTOES_LIFE.padrao,
  ].join(' ');
};

// As respostas que a análise deixou gravadas foram escritas em nome do
// Fernando. Quem atende agora é outra pessoa: o nome dela entra no lugar.
const APRESENTACAO_ANTIGA = /\b[Aa]qui é o Fernando\b/g;
export const comMeuNome = (texto, atendente = '') => {
  const eu = primeiroNome(atendente);
  if (!eu || eu === 'Fernando') return texto || '';
  return String(texto || '').replace(APRESENTACAO_ANTIGA, `Aqui é ${eu}`);
};

export const sugestaoDaLinha = (row, atendente = '') => {
  if (!ehDeTrabalho(row?.fila)) return '';
  return row?.sugestao
    ? comMeuNome(row.sugestao, atendente)
    : sugestaoDaEtapa(row, atendente);
};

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
// conversa. Mensagem da IA ou de robô não conta.
const SAIDA = 1;
const MARCAS_AUTOMATICAS = [
  'cevico_auto',
  'cevico_ia_agent',
  'cevico_followup_bot_id',
  'cevico_journey',
  'cevico_conteudo_guardado',
  'cevico_orcamento_enviado',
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
