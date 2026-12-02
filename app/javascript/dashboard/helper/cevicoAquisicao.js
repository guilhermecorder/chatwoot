// 🧭 item 446 (01/12/2026) — MEU PAINEL · AQUISIÇÃO, a lógica pura.
// Pedido dele: uma tela do administrador, no visual do Meu Painel 3, que
// mostra de ONDE vem cada pessoa da jornada, quanto custou e quanto voltou;
// e "ambientes completos de análise" por campanha e por anúncio.
// 🧭 item 448 (01/12): cartões por fonte (zero some), sanfonas, o que a
// pessoa liga/desliga/abre/fecha fica guardado neste navegador (GUARDA).
// 🧭 item 451 (02/12), retorno dele: barra horizontal "eu odeio… só ocupa
// espaço"; "subiu X%/caiu X%… não me interessa", quer a CONVERSÃO entre as
// etapas; mais respiro; o gráfico Investido × agendamentos "sem margem, sem
// escala… inútil"; anúncios em QUADRADINHOS com campeões. Então aqui:
//   • etapas em três GRUPOS (Contato · Agenda · Cirurgia) com a taxa de
//     conversão que o servidor manda (`colunas[x].taxas`), atividade do
//     período à parte, como a fonte foi reconhecida (`evidencias`) e, na
//     "Sem origem", o porquê (`motivos`);
//   • o funil comparado (um indicador escolhido, todas as fontes);
//   • a série do período com eixos (marcasEixo) e curva monotone que não
//     inventa pico (caminhoSuave);
//   • campeões dos anúncios com base mínima e a microanálise das quedas da
//     curva de retenção (quedasDaCurva).
// Resposta no formato antigo (cache de 10 min logo após a troca) não quebra:
// campo ausente cai no cálculo local ou some.
// Dados: GET crm/acquisition/board e crm/acquisition/detail (contrato em
// tmp/item451_contrato.md). Campo sem dado = null → "—".
import {
  periodPresetsWith,
  periodRangeFor,
} from 'dashboard/helper/cevicoPeriod';
import {
  formatarDinheiro,
  formatarTaxa,
  formatarVezes,
} from 'dashboard/helper/cevicoPainel3Funil';

export { formatarDinheiro, formatarTaxa, formatarVezes };

const num = v => {
  if (v === null || v === undefined || v === '') return null;
  const x = Number(v);
  return Number.isFinite(x) ? x : null;
};
const positivo = v => (num(v) || 0) > 0;
const somar = lista => (lista || []).reduce((a, b) => a + (num(b) || 0), 0);
const r1 = n => Math.round(n * 10) / 10;

export const formatarNumero = v => {
  const x = num(v);
  return x === null ? '—' : x.toLocaleString('pt-BR');
};

// R$ curto para o eixo do gráfico ("R$ 1,5 mil")
export const dinheiroCurto = v => {
  const x = num(v);
  if (x === null) return '—';
  if (Math.abs(x) >= 1000)
    return `R$ ${(x / 1000).toLocaleString('pt-BR', {
      maximumFractionDigits: 1,
    })} mil`;
  return `R$ ${Math.round(x).toLocaleString('pt-BR')}`;
};

// um valor pelo tipo
export const formatar = (v, tipo = 'numero') => {
  if (tipo === 'texto')
    return v === null || v === undefined || v === '' ? '—' : String(v);
  if (tipo === 'dinheiro') return formatarDinheiro(v);
  if (tipo === 'pct') return formatarTaxa(v);
  if (tipo === 'vezes') return formatarVezes(v);
  return formatarNumero(v);
};

// ── o período (lembrado neste navegador) ────────────────────────────────
export const PERIODO_CHAVE = 'cevico_aq_periodo';
// "Este mês"; na primeira semana do mês o mês ainda é pequeno: mês passado
export const periodoPadrao = (now = new Date()) => {
  const preset = now.getDate() <= 7 ? 'last_month' : 'month';
  return { preset, ...periodRangeFor(preset, now) };
};
export const lerPeriodo = (texto, now = new Date()) => {
  let salvo = null;
  try {
    salvo = JSON.parse(texto || 'null');
  } catch {
    return periodoPadrao(now);
  }
  if (salvo?.preset === 'custom' && salvo.from && salvo.to)
    return { preset: 'custom', from: salvo.from, to: salvo.to };
  if (periodPresetsWith([]).some(p => p.key === salvo?.preset))
    return { preset: salvo.preset, ...periodRangeFor(salvo.preset, now) };
  return periodoPadrao(now);
};
export const chaveDoPeriodo = p =>
  p?.preset === 'custom' ? `custom:${p.from}:${p.to}` : p?.preset || '';

// ── as FONTES (cor sempre com ícone e palavra; nunca vermelho × verde) ──
export const FONTES_PADRAO = [
  { key: 'google_ads', label: 'Google anúncio' },
  { key: 'meta_ads', label: 'Meta anúncio' },
  { key: 'instagram_organico', label: 'Instagram orgânico' },
  { key: 'google_organico', label: 'Google orgânico' },
  { key: 'parceiros', label: 'Parceiros e indicação' },
  { key: 'outros', label: 'Sem origem' },
];
export const FONTE_INFO = {
  google_ads: { cor: '#2563eb', icone: 'i-lucide-search', paga: true },
  meta_ads: { cor: '#7c3aed', icone: 'i-lucide-megaphone', paga: true },
  instagram_organico: { cor: '#db2777', icone: 'i-lucide-instagram' },
  google_organico: { cor: '#0891b2', icone: 'i-lucide-globe' },
  parceiros: { cor: '#0d9488', icone: 'i-lucide-handshake' },
  outros: { cor: '#64748b', icone: 'i-lucide-circle-help', semOrigem: true },
};
// a coluna da soma (âmbar: não se confunde com nenhuma fonte)
export const TOTAL_INFO = {
  key: 'total',
  label: 'Resultados',
  cor: '#ca8a04',
  icone: 'i-lucide-sigma',
  total: true,
};
// as duas linhas que se repetem nos gráficos: agendamento (âmbar) e verba
export const COR_AGENDAMENTO = '#d97706';
export const COR_VERBA = '#64748b';
// fonte nova que o servidor mandar (ex.: TikTok) entra cinza-azulado
export const infoFonte = f => ({
  cor: '#475569',
  icone: 'i-lucide-circle-dot',
  paga: false,
  ...(FONTE_INFO[f?.key] || {}),
  key: f?.key,
  label: f?.label || f?.key || '',
});

export const fontesDoBoard = board =>
  (board?.fontes?.length ? board.fontes : FONTES_PADRAO).map(infoFonte);

// ── as ETAPAS (9, em três grupos) e a ATIVIDADE do período ──────────────
export const GRUPOS = [
  { key: 'contato', label: 'Contato', icone: 'i-lucide-message-circle' },
  { key: 'agenda', label: 'Agenda', icone: 'i-lucide-calendar-days' },
  { key: 'cirurgia', label: 'Cirurgia', icone: 'i-lucide-eye' },
];
export const ETAPAS_PADRAO = [
  { key: 'chegaram', label: 'Novos contatos', grupo: 'contato' },
  { key: 'orcamento', label: 'Orçamento enviado', grupo: 'contato' },
  { key: 'agendaram', label: 'Agendamento', grupo: 'contato' },
  { key: 'avaliacoes_av', label: 'Avaliações na agenda', grupo: 'agenda' },
  { key: 'confirmaram_av', label: 'Confirmaram', grupo: 'agenda' },
  { key: 'compareceram_av', label: 'Consultas realizadas', grupo: 'agenda' },
  { key: 'indicacao_tm', label: 'Indicação de cirurgia', grupo: 'cirurgia' },
  { key: 'fecharam_tm', label: 'Fechamento', grupo: 'cirurgia' },
  { key: 'operaram_tm', label: 'Cirurgia da turma', grupo: 'cirurgia' },
];
// o grupo de cada etapa (inclui as chaves do formato antigo, item 446)
const GRUPO_DA_ETAPA = {
  chegaram: 'contato',
  orcamento: 'contato',
  agendaram: 'contato',
  avaliacoes_av: 'agenda',
  confirmaram_av: 'agenda',
  compareceram_av: 'agenda',
  confirmaram: 'agenda',
  compareceram: 'agenda',
  indicacao_tm: 'cirurgia',
  fecharam_tm: 'cirurgia',
  operaram_tm: 'cirurgia',
  indicacoes: 'cirurgia',
  fecharam: 'cirurgia',
  operaram: 'cirurgia',
};
export const ETAPA_ICONE = {
  chegaram: 'i-lucide-user-plus',
  orcamento: 'i-lucide-file-text',
  agendaram: 'i-lucide-calendar-check',
  avaliacoes_av: 'i-lucide-calendar-days',
  confirmaram_av: 'i-lucide-badge-check',
  compareceram_av: 'i-lucide-door-open',
  confirmaram: 'i-lucide-badge-check',
  compareceram: 'i-lucide-door-open',
  indicacao_tm: 'i-lucide-stethoscope',
  indicacoes: 'i-lucide-stethoscope',
  fecharam_tm: 'i-lucide-handshake',
  fecharam: 'i-lucide-handshake',
  operaram_tm: 'i-lucide-eye',
  operaram: 'i-lucide-eye',
  cirurgias_marcadas: 'i-lucide-calendar-plus',
};
// a conversão que mais importa (custa ~R$ 150 e é o maior compromisso)
export const ETAPA_CHAVE = 'agendaram';

export const etapasDoBoard = board =>
  (board?.etapas?.length ? board.etapas : ETAPAS_PADRAO).map(e => ({
    ...e,
    grupo: e.grupo || GRUPO_DA_ETAPA[e.key] || 'contato',
    icone: ETAPA_ICONE[e.key] || 'i-lucide-circle',
    chave: e.key === ETAPA_CHAVE,
  }));

export const atividadesDoBoard = board =>
  (Array.isArray(board?.atividade) ? board.atividade : []).map(a => ({
    ...a,
    icone: ETAPA_ICONE[a.key] || 'i-lucide-activity',
  }));

// ── a CONVERSÃO de cada etapa (no lugar do "subiu/caiu") ────────────────
// taxa = a chave em `colunas[x].taxas`; de = a etapa de onde ela parte
// (cálculo local quando o servidor ainda não mandou as taxas)
export const TAXA_DA_ETAPA = {
  orcamento: {
    taxa: 'orcamento_por_contato',
    de: 'chegaram',
    frase: 'dos contatos',
  },
  agendaram: {
    taxa: 'agendamento_por_orcamento',
    de: 'orcamento',
    frase: 'dos orçamentos',
  },
  confirmaram_av: {
    taxa: 'confirmacao',
    de: 'avaliacoes_av',
    frase: 'das avaliações',
  },
  compareceram_av: {
    taxa: 'comparecimento_agendados',
    de: 'avaliacoes_av',
    frase: 'das avaliações',
  },
  indicacao_tm: {
    taxa: 'indicacao_por_consulta',
    de: 'compareceram_av',
    frase: 'das consultas',
  },
  fecharam_tm: {
    taxa: 'fechamento_por_indicacao',
    de: 'indicacao_tm',
    frase: 'das indicações',
  },
  operaram_tm: {
    taxa: 'cirurgia_por_fechamento',
    de: 'fecharam_tm',
    frase: 'dos que fecharam',
  },
  // formato antigo (item 446): só o cálculo local
  confirmaram: { de: 'agendaram', frase: 'dos agendamentos' },
  compareceram: { de: 'agendaram', frase: 'dos agendamentos' },
  indicacoes: { de: 'compareceram', frase: 'de quem veio' },
  fecharam: { de: 'indicacoes', frase: 'das indicações' },
  operaram: { de: 'fecharam', frase: 'dos que fecharam' },
};

// a taxa da coluna: a do servidor quando veio (mesmo null = sem base);
// senão para ÷ de (nunca acima de 100%: turmas diferentes não se dividem)
const taxaDaColuna = (d, chaveTaxa, para, de) => {
  const taxas = d?.taxas;
  if (
    chaveTaxa &&
    taxas &&
    Object.prototype.hasOwnProperty.call(taxas, chaveTaxa)
  ) {
    // acima de 100% não é conversão (quem agendou hoje recebeu o orçamento
    // antes do período): some, em vez de mostrar "200%"
    const v = num(taxas[chaveTaxa]);
    return v !== null && v > 100 ? null : v;
  }
  const a = num(d?.etapas?.[para]?.valor);
  const b = num(d?.etapas?.[de]?.valor);
  if (a === null || !(b > 0)) return null;
  const t = (a / b) * 100;
  return t > 100 ? null : r1(t);
};

export const taxaDaEtapa = (d, key) => {
  const regra = TAXA_DA_ETAPA[key];
  if (!regra) return null;
  const pct = taxaDaColuna(d, regra.taxa, key, regra.de);
  if (pct === null) return null;
  return { pct, texto: formatarTaxa(pct), frase: regra.frase };
};

// a conversão-chave de cada cartão: de cada 100 contatos, quantos agendam
export const taxaAgendamentoPorContato = d =>
  taxaDaColuna(d, 'agendamento_por_contato', 'agendaram', 'chegaram');

// ── como a fonte foi RECONHECIDA e por que ficou SEM ORIGEM ─────────────
export const EVIDENCIA_INFO = [
  { key: 'clique', label: 'clique' },
  { key: 'mensagem', label: 'mensagem do anúncio' },
  { key: 'caixa', label: 'pelo número' },
  { key: 'equipe', label: 'equipe' },
];
export const evidenciasDe = (d, etapa = ETAPA_CHAVE) => {
  const e = d?.evidencias?.[etapa];
  if (!e || typeof e !== 'object') return [];
  return EVIDENCIA_INFO.map(i => ({ ...i, valor: num(e[i.key]) || 0 })).filter(
    i => i.valor > 0
  );
};
// cores dos motivos (tons calmos; a palavra vai sempre na legenda)
export const CORES_MOTIVO = [
  '#64748b',
  '#0ea5e9',
  '#a855f7',
  '#f59e0b',
  '#14b8a6',
  '#ec4899',
  '#94a3b8',
];
export const motivosDe = (d, etapa = ETAPA_CHAVE) =>
  (Array.isArray(d?.motivos?.[etapa]) ? d.motivos[etapa] : [])
    .map(m => ({
      key: m?.key,
      label: m?.label || m?.key,
      value: num(m?.valor),
    }))
    .filter(m => m.value > 0)
    .sort((a, b) => b.value - a.value)
    .map((m, i) => ({ ...m, color: CORES_MOTIVO[i % CORES_MOTIVO.length] }));

// ── o que fica GUARDADO neste navegador (item 448) ──────────────────────
// fontes: { tirar: [...], por: [...] } — tirar = fonte com dados que a
//   pessoa escondeu; por = fonte SEM dados que a pessoa quis ver mesmo assim
// partes: [keys] — os blocos que aparecem nos cartões (item 451)
// abertas: { secao: true|false } — cada sanfona aberta ou fechada
// fonte: a aba escolhida no Detalhe por fonte
export const GUARDA = {
  fontes: 'cevico.aquisicao.fontes',
  partes: 'cevico.aquisicao.partes',
  abertas: 'cevico.aquisicao.abertas',
  fonte: 'cevico.aquisicao.fonte',
};
export const lerGuardado = (chave, padrao) => {
  try {
    const texto = window.localStorage.getItem(chave);
    if (texto === null || texto === undefined) return padrao;
    const v = JSON.parse(texto);
    return v === null || v === undefined ? padrao : v;
  } catch {
    return padrao;
  }
};
export const guardar = (chave, valor) => {
  try {
    window.localStorage.setItem(chave, JSON.stringify(valor));
  } catch {
    // sem armazenamento (janela anônima): vale só nesta visita
  }
};

// ── SANFONA: aberta ou fechada (padrão = aberta) ────────────────────────
const ehMapa = v => !!v && typeof v === 'object' && !Array.isArray(v);
export const estaAberta = (mapa, id, padrao = true) =>
  ehMapa(mapa) && typeof mapa[id] === 'boolean' ? mapa[id] : padrao;
export const comSecao = (mapa, id, aberta) => ({
  ...(ehMapa(mapa) ? mapa : {}),
  [id]: !!aberta,
});

// ── o que é ZERO some ───────────────────────────────────────────────────
// a fonte tem alguma coisa no período (gente, atividade ou verba)?
export const fonteTemDados = (board, key) => {
  const d = board?.colunas?.[key];
  if (!d) return false;
  if (positivo(d.investimento)) return true;
  return [
    ...Object.values(d.etapas || {}),
    ...Object.values(d.atividade || {}),
  ].some(e => positivo(e?.valor));
};

const soTextos = v =>
  Array.isArray(v) ? v.filter(k => typeof k === 'string') : [];
export const normalizarEscolha = v => ({
  tirar: soTextos(v?.tirar),
  por: soTextos(v?.por),
});
const visivelNa = (e, key, temDados) =>
  e.por.includes(key) || (temDados && !e.tirar.includes(key));

// as fontes com a marca de "tem dados" e "aparece" (padrão = as com dados)
export const fontesVisiveis = (board, escolha) => {
  const e = normalizarEscolha(escolha);
  return fontesDoBoard(board).map(f => {
    const temDados = fonteTemDados(board, f.key);
    return { ...f, temDados, visivel: visivelNa(e, f.key, temDados) };
  });
};

// "adicionar e tirar": tocar no chip da fonte
export const alternarFonte = (escolha, key, temDados) => {
  const e = normalizarEscolha(escolha);
  const tirar = e.tirar.filter(k => k !== key);
  const por = e.por.filter(k => k !== key);
  if (visivelNa(e, key, temDados))
    return { tirar: temDados ? [...tirar, key] : tirar, por };
  return { tirar, por: temDados ? por : [...por, key] };
};

// ── as PARTES dos cartões (a pessoa liga e desliga; item 451) ───────────
export const PARTES = [
  ...GRUPOS,
  { key: 'atividade', label: 'No período', icone: 'i-lucide-activity' },
  { key: 'dinheiro', label: 'Dinheiro', icone: 'i-lucide-wallet' },
];
export const partesPadrao = () => PARTES.map(p => p.key);
export const normalizarPartes = v => {
  const validas = soTextos(v).filter(k => PARTES.some(p => p.key === k));
  return validas.length ? [...new Set(validas)] : partesPadrao();
};
// a última parte ligada não desliga (o cartão nunca fica só no número)
export const alternarParte = (lista, key) => {
  const atual = normalizarPartes(lista);
  if (!atual.includes(key)) return [...atual, key];
  return atual.length > 1 ? atual.filter(k => k !== key) : atual;
};

// ── o CARTÃO de uma fonte (ou do total) na Visão geral ──────────────────
// principal = agendamentos (sempre, mesmo 0); anel = de cada 100 contatos,
// quantos agendam; três grupos de quadradinhos com a conversão; o que
// aconteceu no período à parte; dinheiro só na fonte com verba; como a fonte
// foi reconhecida (evidências) e, na "Sem origem", os motivos.
export const cartaoFonte = (board, fonte, partes) => {
  const d = board?.colunas?.[fonte?.key] || {};
  const on = new Set(normalizarPartes(partes));
  const agendaram = num(d.etapas?.[ETAPA_CHAVE]?.valor) ?? 0;

  const etapas = etapasDoBoard(board);
  const grupos = GRUPOS.filter(g => on.has(g.key))
    .map(g => {
      const lista = etapas
        .filter(e => e.grupo === g.key)
        .map(e => {
          const v = num(d.etapas?.[e.key]?.valor);
          return {
            key: e.key,
            label: e.label,
            icone: e.icone,
            valor: v ?? 0,
            texto: formatarNumero(v ?? 0),
            taxa: taxaDaEtapa(d, e.key),
          };
        });
      return { ...g, etapas: lista };
    })
    .filter(g => g.etapas.some(e => e.valor > 0));

  const atividade = on.has('atividade')
    ? atividadesDoBoard(board)
        .map(a => {
          const v = num(d.atividade?.[a.key]?.valor);
          return { key: a.key, label: a.label, icone: a.icone, valor: v };
        })
        .filter(a => a.valor > 0)
        .map(a => ({ ...a, texto: formatarNumero(a.valor) }))
    : [];

  const dinheiro = [];
  const inv = num(d.investimento);
  if (on.has('dinheiro') && inv > 0) {
    dinheiro.push({
      key: 'investimento',
      label: 'Investido',
      icone: 'i-lucide-wallet',
      texto: formatarDinheiro(inv),
    });
    const custo =
      num(d.custo_por?.agendaram) ?? (agendaram ? inv / agendaram : null);
    if (custo > 0)
      dinheiro.push({
        key: 'custo_agendamento',
        label: 'Custo por agendamento',
        icone: 'i-lucide-target',
        texto: formatarDinheiro(custo),
        chave: true,
      });
    const roas = num(d.roas);
    if (roas > 0)
      dinheiro.push({
        key: 'roas',
        label: 'Retorno',
        icone: 'i-lucide-trending-up',
        texto: formatarVezes(roas),
        sub: positivo(d.receita) ? formatarDinheiro(d.receita) : '',
      });
  }

  const semOrigem = !!FONTE_INFO[fonte?.key]?.semOrigem;
  return {
    key: fonte?.key,
    label: fonte?.label,
    cor: fonte?.cor,
    icone: fonte?.icone,
    total: !!fonte?.total,
    semOrigem,
    temDados: fonteTemDados(board, fonte?.key),
    principal: { valor: agendaram, texto: formatarNumero(agendaram) },
    anel: { pct: taxaAgendamentoPorContato(d), rotulo: 'dos contatos agendam' },
    grupos,
    atividade,
    dinheiro,
    evidencias: fonte?.total || semOrigem ? [] : evidenciasDe(d),
    motivos: semOrigem ? motivosDe(d) : [],
  };
};

// ── FUNIL COMPARADO: um indicador escolhido, todas as fontes ────────────
// a parte de uma fonte no total (%, 1 casa; null sem total)
const parteDoTotal = (valor, total) =>
  total > 0 ? r1((valor / total) * 100) : null;
// colunas VERTICAIS (altura contra a maior fonte) + anel por fonte: a
// conversão daquela etapa (quando existe) ou a parte da fonte no total.
export const indicadoresFunil = board => [
  ...etapasDoBoard(board).map(e => ({
    key: e.key,
    label: e.label,
    icone: e.icone,
    grupo: e.grupo,
    tipo: 'etapa',
  })),
  ...atividadesDoBoard(board).map(a => ({
    key: a.key,
    label: a.label,
    icone: a.icone,
    grupo: 'atividade',
    tipo: 'atividade',
  })),
];

export const funilComparado = (board, fontes, key) => {
  const lista = indicadoresFunil(board);
  const ind =
    lista.find(i => i.key === key) ||
    lista.find(i => i.key === ETAPA_CHAVE) ||
    lista[0];
  if (!ind) return null;
  const col = k => board?.colunas?.[k] || {};
  const valorDe = k => {
    const bloco = ind.tipo === 'atividade' ? col(k).atividade : col(k).etapas;
    return num(bloco?.[ind.key]?.valor) ?? 0;
  };
  const total = valorDe('total');
  const colunas = (fontes || []).map(f => ({
    key: f.key,
    label: f.label,
    cor: f.cor,
    icone: f.icone,
    valor: valorDe(f.key),
    texto: formatarNumero(valorDe(f.key)),
  }));
  const maior = Math.max(0, ...colunas.map(c => c.valor));
  const conversao = ind.tipo === 'etapa' && !!TAXA_DA_ETAPA[ind.key];
  return {
    indicador: ind,
    total,
    totalTexto: formatarNumero(total),
    taxaTotal: conversao ? taxaDaEtapa(col('total'), ind.key) : null,
    conversao,
    legenda: conversao ? TAXA_DA_ETAPA[ind.key].frase : 'do total',
    colunas: colunas.map(c => ({
      ...c,
      altura:
        maior > 0
          ? Math.max(c.valor > 0 ? 4 : 0, Math.round((c.valor / maior) * 100))
          : 0,
      pct: conversao
        ? (taxaDaEtapa(col(c.key), ind.key)?.pct ?? null)
        : parteDoTotal(c.valor, total),
    })),
  };
};

// um gráfico de linha só vale com 2 pontos ou mais e algo acima de zero
export const serieDesenhavel = values => {
  const v = (values || []).map(num).filter(x => x !== null);
  return v.length >= 2 && v.some(x => x > 0);
};

// fatias do donut por fonte ('agendaram' | 'chegaram' | 'investimento')
export const fatiasPorFonte = (board, campo) =>
  fontesDoBoard(board)
    .map(f => {
      const d = board?.colunas?.[f.key] || {};
      const valor =
        campo === 'investimento'
          ? num(d.investimento)
          : num(d.etapas?.[campo]?.valor);
      return { key: f.key, label: f.label, value: valor || 0, color: f.cor };
    })
    .filter(s => s.value > 0);

// de onde vêm agendamentos e verba (donut com 1 fatia só não compara nada)
export const donutsPorFonte = (board, chavesVisiveis) => {
  const so = new Set(chavesVisiveis || []);
  const filtra = lista =>
    chavesVisiveis ? lista.filter(s => so.has(s.key)) : lista;
  const agend = filtra(fatiasPorFonte(board, 'agendaram'));
  const verba = filtra(fatiasPorFonte(board, 'investimento'));
  return {
    agendamentos: agend.length >= 2 ? agend : null,
    verba: verba.length >= 2 ? verba : null,
  };
};

// ── séries por dia ──────────────────────────────────────────────────────
const MESES = [
  'jan',
  'fev',
  'mar',
  'abr',
  'mai',
  'jun',
  'jul',
  'ago',
  'set',
  'out',
  'nov',
  'dez',
];
// "2026-11-05" → "05/11"; "2026-11" (série mensal) → "nov"
export const rotuloDia = dia => {
  const s = String(dia || '');
  const m = /^(\d{4})-(\d{2})(?:-(\d{2}))?/.exec(s);
  if (!m) return s;
  if (!m[3]) return MESES[Number(m[2]) - 1] || s;
  return `${m[3]}/${m[2]}`;
};

// soma as séries (de várias campanhas) por dia, na ordem dos dias
export const serieSomada = (listas, campos) => {
  const porDia = new Map();
  (listas || []).forEach(serie =>
    (serie || []).forEach(p => {
      if (!p?.dia) return;
      const atual = porDia.get(p.dia) || {};
      campos.forEach(c => {
        atual[c] = (atual[c] || 0) + (num(p[c]) || 0);
      });
      porDia.set(p.dia, atual);
    })
  );
  const dias = [...porDia.keys()].sort();
  const out = { dias, labels: dias.map(rotuloDia) };
  campos.forEach(c => {
    out[c] = dias.map(d => porDia.get(d)[c] || 0);
  });
  return out;
};

// ── o GRÁFICO GRANDE do período: investido × o indicador escolhido ──────
// (aqui a variação faz sentido: ele pediu "a porcentagem de crescimento")
export const CAMPOS_SERIE = [
  { key: 'agendaram', label: 'Agendamentos' },
  { key: 'chegaram', label: 'Novos contatos' },
  { key: 'orcamento', label: 'Orçamentos' },
  { key: 'avaliacoes_av', label: 'Avaliações' },
  { key: 'compareceram_av', label: 'Consultas realizadas' },
  { key: 'operaram', label: 'Cirurgias', atividade: true },
];
// os campos que a série tem (formato antigo: só os que vieram)
export const camposDaSerie = serie =>
  CAMPOS_SERIE.filter(c =>
    (serie || []).some(p => p && Object.hasOwn(p, c.key))
  );

// "+17% contra antes" (discreto; sem base = null)
export const variacaoTexto = (atual, anterior) => {
  const a = num(atual);
  const b = num(anterior);
  if (a === null || !(b > 0)) return null;
  const pct = Math.round(((a - b) / b) * 100);
  if (!pct) return 'igual ao período anterior';
  return `${pct > 0 ? '+' : '−'}${Math.abs(pct)}% contra o período anterior`;
};

export const graficoPeriodo = (board, { fonte = 'total', campo } = {}) => {
  const d = board?.colunas?.[fonte] || {};
  const s = Array.isArray(d.serie) ? d.serie : [];
  if (s.length < 2) return null;
  const campos = camposDaSerie(s);
  const c = campos.find(x => x.key === campo) || campos[0];
  const inv = s.map(p => num(p?.investimento) ?? 0);
  const temVerba = inv.some(v => v > 0);
  const series = [];
  if (temVerba)
    series.push({
      key: 'investimento',
      label: 'Investido',
      values: inv,
      cor: COR_VERBA,
      format: formatarDinheiro,
      formatEixo: dinheiroCurto,
      eixo: 'esq',
    });
  if (c)
    series.push({
      key: c.key,
      label: c.label,
      values: s.map(p => num(p?.[c.key]) ?? 0),
      cor: COR_AGENDAMENTO,
      format: formatarNumero,
      eixo: temVerba ? 'dir' : 'esq',
      inteiro: true,
    });
  const desenhaveis = series.filter(x => serieDesenhavel(x.values));
  if (!desenhaveis.length) return null;

  const totais = [];
  if (temVerba) {
    const v = num(d.investimento) ?? somar(inv);
    totais.push({
      key: 'investimento',
      label: 'Investido',
      cor: COR_VERBA,
      texto: formatarDinheiro(v),
      variacao: variacaoTexto(v, d.investimento_anterior),
    });
  }
  if (c) {
    const origem = c.atividade
      ? d.atividade?.[c.key] || d.etapas?.[c.key]
      : d.etapas?.[c.key];
    const v = num(origem?.valor) ?? somar(series[series.length - 1].values);
    totais.push({
      key: c.key,
      label: c.label,
      cor: COR_AGENDAMENTO,
      texto: formatarNumero(v),
      variacao: variacaoTexto(v, origem?.anterior),
    });
  }
  return {
    labels: s.map(p => rotuloDia(p?.dia)),
    series: desenhaveis,
    campos,
    campo: c?.key || null,
    totais,
  };
};

// ── O QUE IMPORTA OBSERVAR: gargalos e oportunidades ───────────────────
export const TIPO_INFO = {
  gargalo: {
    palavra: 'Gargalo',
    icone: 'i-lucide-octagon-alert',
    classe: 'aq-gargalo',
  },
  oportunidade: {
    palavra: 'Oportunidade',
    icone: 'i-lucide-lightbulb',
    classe: 'aq-oportunidade',
  },
};
// as passagens da jornada que a gente compara (de → para); cada lado aceita
// a chave nova (item 451) e a antiga (item 446)
export const PASSOS = [
  { de: ['chegaram'], para: ['agendaram'], rotulo: 'contato → agendamento' },
  {
    de: ['avaliacoes_av', 'agendaram'],
    para: ['compareceram_av', 'compareceram'],
    rotulo: 'agendamento → consulta',
  },
  {
    de: ['compareceram_av', 'compareceram'],
    para: ['fecharam_tm', 'fecharam'],
    rotulo: 'consulta → fechamento',
  },
];
// abaixo disso a taxa é barulho (custo e % de anúncio: leads mínimos)
export const BASE_MINIMA = 5;

const valorDeChaves = (etapas, chaves) => {
  const k = chaves.find(x => etapas?.[x] && num(etapas[x].valor) !== null);
  return k ? num(etapas[k].valor) : null;
};
const taxaPasso = (etapas, passo) => {
  const de = valorDeChaves(etapas, passo.de);
  const para = valorDeChaves(etapas, passo.para);
  if (de === null || para === null || de < BASE_MINIMA) return null;
  const t = (para / de) * 100;
  return t > 100 ? null : t;
};

export const observacoes = board => {
  if (!board?.colunas) return [];
  const fontes = fontesDoBoard(board);
  const col = k => board.colunas[k] || {};
  const valor = (k, e) => num(col(k).etapas?.[e]?.valor);
  const anterior = (k, e) => num(col(k).etapas?.[e]?.anterior);
  const gargalos = [];
  const oportunidades = [];
  const item = (tipo, key, numero, texto, fonte = null) => ({
    key,
    tipo,
    ...TIPO_INFO[tipo],
    numero,
    texto,
    fonte: fonte
      ? {
          key: fonte.key,
          label: fonte.label,
          cor: fonte.cor,
          icone: fonte.icone,
        }
      : null,
  });

  // 1. fonte com verba maior e agendamentos menores
  fontes.forEach(f => {
    const inv = num(col(f.key).investimento);
    const invAntes = num(col(f.key).investimento_anterior);
    const ag = valor(f.key, 'agendaram');
    const agAntes = anterior(f.key, 'agendaram');
    if (!inv || !invAntes || ag === null || agAntes === null) return;
    if (inv > invAntes * 1.1 && ag < agAntes) {
      const pct = Math.round((inv / invAntes - 1) * 100);
      gargalos.push(
        item(
          'gargalo',
          `verba-${f.key}`,
          `+${pct}%`,
          `${f.label}: mais verba, menos agendamentos`,
          f
        )
      );
    }
  });

  // 2. a passagem em que uma fonte perde MAIS gente que a média
  const totalEtapas = col('total').etapas;
  let pior = null;
  fontes.forEach(f => {
    PASSOS.forEach(p => {
      const tf = taxaPasso(col(f.key).etapas, p);
      const tt = taxaPasso(totalEtapas, p);
      if (tf === null || tt === null) return;
      const gap = tt - tf;
      if (gap >= 5 && (!pior || gap > pior.gap))
        pior = { gap, taxa: tf, passo: p, fonte: f };
    });
  });
  if (pior) {
    gargalos.push(
      item(
        'gargalo',
        `passo-${pior.fonte.key}`,
        formatarTaxa(pior.taxa),
        `${pior.fonte.label}: ${pior.passo.rotulo}`,
        pior.fonte
      )
    );
  } else {
    // sem fonte fora da curva: a passagem mais fraca do total
    const taxas = PASSOS.map(p => ({ p, t: taxaPasso(totalEtapas, p) })).filter(
      x => x.t !== null
    );
    if (taxas.length) {
      const fraca = taxas.reduce((a, b) => (b.t < a.t ? b : a));
      gargalos.push(
        item(
          'gargalo',
          'passo-total',
          formatarTaxa(fraca.t),
          `maior perda: ${fraca.p.rotulo}`
        )
      );
    }
  }

  // 3. o agendamento mais barato (fonte paga)
  const comCusto = fontes
    .map(f => ({ f, custo: num(col(f.key).custo_por?.agendaram) }))
    .filter(x => x.custo > 0 && (valor(x.f.key, 'agendaram') || 0) > 0);
  if (comCusto.length) {
    const barato = comCusto.reduce((a, b) => (b.custo < a.custo ? b : a));
    oportunidades.push(
      item(
        'oportunidade',
        'custo',
        formatarDinheiro(barato.custo),
        `agendamento mais barato: ${barato.f.label}`,
        barato.f
      )
    );
  }

  // 4. o melhor retorno
  const comRoas = fontes
    .map(f => ({ f, roas: num(col(f.key).roas) }))
    .filter(x => x.roas > 0);
  if (comRoas.length) {
    const melhor = comRoas.reduce((a, b) => (b.roas > a.roas ? b : a));
    oportunidades.push(
      item(
        'oportunidade',
        'roas',
        formatarVezes(melhor.roas),
        `melhor retorno: ${melhor.f.label}`,
        melhor.f
      )
    );
  }

  // 5. quanto dos agendamentos veio do orgânico (sem verba)
  const totalAg = valor('total', 'agendaram');
  const organicas = fontes.filter(f => /organico/.test(f.key));
  if (totalAg && organicas.length) {
    const soma = organicas.reduce(
      (a, f) => a + (valor(f.key, 'agendaram') || 0),
      0
    );
    oportunidades.push(
      item(
        'oportunidade',
        'organico',
        formatarTaxa((soma / totalAg) * 100),
        'dos agendamentos vieram do orgânico'
      )
    );
  }

  // gargalos primeiro (até 3), no máximo 5 linhas
  return [...gargalos.slice(0, 3), ...oportunidades].slice(0, 5);
};

// ── DETALHE POR FONTE: campanhas e anúncios em CARTÕES ──────────────────
// % de agendamento a cada 100 leads (do servidor; cálculo local no formato
// antigo) e o CTR do link quando houver
export const taxaAgendamento = it => {
  const t = num(it?.taxa_agendamento);
  if (t !== null) return t;
  const leads = num(it?.leads);
  const ag = num(it?.agendaram);
  return leads > 0 && ag !== null ? r1((ag / leads) * 100) : null;
};
const comTaxas = it => ({
  ...it,
  taxa_agendamento: taxaAgendamento(it),
  ctr_link: num(it?.ctr_link) ?? num(it?.ctr),
});

// os números de cada cartão (agendamento vai grande, fora desta lista)
// chave = o custo por agendamento (o que mais importa depois do agendamento)
export const CAMPOS_CAMPANHA = [
  { key: 'investimento', label: 'Investido', tipo: 'dinheiro' },
  {
    key: 'custo_agendamento',
    label: 'Custo por agend.',
    tipo: 'dinheiro',
    chave: true,
  },
  { key: 'taxa_agendamento', label: '% de agendamento', tipo: 'pct' },
  { key: 'leads', label: 'Leads' },
  { key: 'cpl', label: 'Custo por lead', tipo: 'dinheiro' },
  { key: 'ctr', label: 'CTR', tipo: 'pct' },
  { key: 'compareceram', label: 'Consultas' },
  { key: 'fecharam', label: 'Fecharam' },
  { key: 'operaram', label: 'Cirurgias' },
  { key: 'roas', label: 'Retorno', tipo: 'vezes' },
];
// os seis números do quadradinho do anúncio (sempre os seis, "—" sem dado)
export const NUMEROS_ANUNCIO = [
  { key: 'cpl', label: 'Por lead', tipo: 'dinheiro' },
  {
    key: 'custo_agendamento',
    label: 'Por agend.',
    tipo: 'dinheiro',
    chave: true,
  },
  { key: 'taxa_agendamento', label: '% de agend.', tipo: 'pct' },
  { key: 'ctr_link', label: 'CTR', tipo: 'pct' },
  { key: 'gancho', label: 'Gancho 3 s', tipo: 'pct' },
  { key: 'retencao_media', label: 'Retenção', tipo: 'pct' },
];
// o detalhe do anúncio: o dinheiro e a jornada (só o que tem valor)
export const CAMPOS_ANUNCIO_DETALHE = [
  { key: 'investimento', label: 'Investido', tipo: 'dinheiro' },
  { key: 'leads', label: 'Leads' },
  ...NUMEROS_ANUNCIO.filter(c => !['gancho', 'retencao_media'].includes(c.key)),
  { key: 'compareceram', label: 'Consultas' },
  { key: 'operaram', label: 'Cirurgias' },
];

const vazio = v => v === null || v === undefined || v === '';
export const temDinheiro = linhas =>
  (linhas || []).some(l => positivo(l.investimento) || positivo(l.custo));

// ordena por um campo; vazio vai sempre para o fim
export const ordenar = (linhas, campo, dir = 'desc') =>
  [...(linhas || [])].sort((a, b) => {
    const x = a?.[campo];
    const y = b?.[campo];
    if (vazio(x) && vazio(y)) return 0;
    if (vazio(x)) return 1;
    if (vazio(y)) return -1;
    const nx = num(x);
    const ny = num(y);
    const r =
      nx !== null && ny !== null
        ? nx - ny
        : String(x).localeCompare(String(y), 'pt-BR');
    return dir === 'asc' ? r : -r;
  });

// os números de um cartão: só os que têm valor (zero e vazio somem)
export const metricasDoItem = (item, campos, foco = null) =>
  (campos || [])
    .map(c => ({ ...c, valor: num(item?.[c.key]) }))
    .filter(m => m.valor !== null && m.valor !== 0)
    .map(m => ({
      key: m.key,
      label: m.label,
      chave: !!m.chave,
      foco: m.key === foco,
      texto: formatar(m.valor, m.tipo),
    }));

// tem alguma coisa? (verba ou gente em alguma etapa)
const RESULTADOS = [
  'investimento',
  'impressoes',
  'cliques',
  'leads',
  'conversas',
  'agendaram',
  'compareceram',
  'fecharam',
  'operaram',
];
export const itemTemAlgo = item => RESULTADOS.some(k => positivo(item?.[k]));

// a ordem das campanhas (a pílula escolhe)
export const CRITERIOS_CAMPANHA = [
  { key: 'agendaram', label: 'Agendamentos', dir: 'desc' },
  {
    key: 'custo_agendamento',
    label: 'Custo por agend.',
    dir: 'asc',
    dinheiro: true,
  },
  { key: 'taxa_agendamento', label: '% de agendamento', dir: 'desc' },
  { key: 'ctr', label: 'CTR', dir: 'desc' },
];
// os critérios que fazem sentido para esta lista (sem R$ = sem custo; sem
// CTR em nenhum item = sem CTR)
export const criteriosUteis = (criterios, itens) =>
  criterios.filter(
    (c, i) =>
      i === 0 || (itens || []).some(it => positivo(comTaxas(it)?.[c.key]))
  );

// os cartões de campanha: o que não teve verba nem resultado fica escondido
// (a menos que a pessoa peça), em ordem pelo critério (empate: quem gastou
// mais primeiro). Sem barra (item 451): a parte de cada uma nos
// agendamentos (anel) e a linha dela no período (mini-linha).
export const cartoesDaLista = (
  itens,
  {
    criterio,
    criterios = CRITERIOS_CAMPANHA,
    campos = CAMPOS_CAMPANHA,
    mostrarTudo = false,
  } = {}
) => {
  const todos = (itens || []).map(comTaxas);
  const c = criterios.find(x => x.key === criterio) || criterios[0];
  const comAlgo = todos.filter(itemTemAlgo);
  const base = mostrarTudo ? todos : comAlgo;
  const porVerba = ordenar(base, 'investimento', 'desc');
  const ordenados = ordenar(porVerba, c.key, c.dir);
  const soma = ordenados.reduce((a, i) => a + (num(i.agendaram) || 0), 0);
  return {
    escondidos: todos.length - comAlgo.length,
    cartoes: ordenados.map((it, i) => {
      const agendaram = num(it.agendaram) ?? 0;
      const linha = (it.serie || []).map(p => num(p?.agendaram) ?? 0);
      return {
        key: it.id ?? it.nome ?? i,
        item: it,
        nome: it.nome || '—',
        posicao: i + 1,
        agendaram,
        participacao:
          soma > 0 && agendaram > 0 ? (agendaram / soma) * 100 : null,
        linha: serieDesenhavel(linha) ? linha : null,
        metricas: metricasDoItem(it, campos, c.key),
      };
    }),
  };
};

// ── ANÚNCIOS: os CAMPEÕES de cada filtro (item 451) ─────────────────────
// base mínima para não premiar anúncio com 1 lead: custo e % só com
// BASE_MINIMA leads; CTR, gancho e retenção só com BASE_IMPRESSOES
// impressões (sem impressões no payload: basta ter verba)
export const BASE_IMPRESSOES = 1000;
const temLeads = it => (num(it?.leads) || 0) >= BASE_MINIMA;
const temAlcance = it => {
  const imp = num(it?.impressoes);
  return imp === null ? positivo(it?.investimento) : imp >= BASE_IMPRESSOES;
};
export const CAMPEOES = [
  {
    key: 'agendaram',
    label: 'Mais agendamentos',
    campo: 'agendaram',
    dir: 'desc',
    base: it => positivo(it?.agendaram),
  },
  {
    key: 'custo_agendamento',
    label: 'Melhor custo por agendamento',
    campo: 'custo_agendamento',
    dir: 'asc',
    base: it => temLeads(it) && positivo(it?.custo_agendamento),
  },
  {
    key: 'taxa_agendamento',
    label: 'Melhor % de agendamento',
    campo: 'taxa_agendamento',
    dir: 'desc',
    base: temLeads,
  },
  {
    key: 'ctr_link',
    label: 'Melhor CTR',
    campo: 'ctr_link',
    dir: 'desc',
    base: temAlcance,
  },
  {
    key: 'gancho',
    label: 'Melhor gancho',
    campo: 'gancho',
    dir: 'desc',
    base: temAlcance,
  },
  {
    key: 'retencao_media',
    label: 'Melhor retenção',
    campo: 'retencao_media',
    dir: 'desc',
    base: temAlcance,
  },
  {
    key: 'cpl',
    label: 'Melhor custo por lead',
    campo: 'cpl',
    dir: 'asc',
    base: it => temLeads(it) && positivo(it?.cpl),
  },
];
const elegivel = (c, it) => c.base(it) && num(it?.[c.campo]) !== null;

// os filtros que têm ao menos um anúncio na base (o 1º sempre aparece)
export const campeoesUteis = anuncios => {
  const lista = (anuncios || []).map(comTaxas);
  return CAMPEOES.filter((c, i) => i === 0 || lista.some(a => elegivel(c, a)));
};

// a grade de anúncios: os que passam na base, em ordem do filtro (1º, 2º e
// 3º ganham medalha); depois o resto por agendamentos e verba; sem verba e
// sem resultado, por último
export const anunciosCampeoes = (anuncios, filtro) => {
  const c = CAMPEOES.find(x => x.key === filtro) || CAMPEOES[0];
  const todos = (anuncios || []).map((it, i) => ({ it: comTaxas(it), i }));
  const desempate = (a, b) =>
    (num(b.it.agendaram) || 0) - (num(a.it.agendaram) || 0) ||
    (num(b.it.investimento) || 0) - (num(a.it.investimento) || 0) ||
    a.i - b.i;
  const ok = todos
    .filter(x => elegivel(c, x.it))
    .sort((a, b) => {
      const va = num(a.it[c.campo]);
      const vb = num(b.it[c.campo]);
      const r = c.dir === 'asc' ? va - vb : vb - va;
      return r || desempate(a, b);
    });
  const usados = new Set(ok.map(x => x.i));
  const resto = todos
    .filter(x => !usados.has(x.i))
    .sort(
      (a, b) =>
        Number(itemTemAlgo(b.it)) - Number(itemTemAlgo(a.it)) || desempate(a, b)
    );
  const cartao = (x, medalha) => ({
    key: x.it.id ?? x.it.nome ?? x.i,
    item: x.it,
    nome: x.it.nome || '—',
    agendaram: num(x.it.agendaram) ?? 0,
    medalha,
    semAlgo: !itemTemAlgo(x.it),
    numeros: NUMEROS_ANUNCIO.map(n => ({
      key: n.key,
      label: n.label,
      chave: !!n.chave,
      foco: n.key === c.campo,
      texto: formatar(num(x.it[n.key]), n.tipo),
    })),
  });
  return {
    filtro: c,
    naBase: ok.length,
    cartoes: [
      ...ok.map((x, k) => cartao(x, k < 3 ? k + 1 : null)),
      ...resto.map(x => cartao(x, null)),
    ],
  };
};

// as palavras do Google em quadradinhos: leads quando houver; senão cliques
export const cartoesPalavras = (palavras, limite = 12) => {
  const lista = palavras || [];
  const campo = lista.some(p => positivo(p.leads)) ? 'leads' : 'cliques';
  return {
    campo,
    rotulo: campo === 'leads' ? 'leads' : 'cliques',
    cartoes: ordenar(
      lista.filter(p => positivo(p[campo])),
      campo,
      'desc'
    )
      .slice(0, limite)
      .map((p, i) => ({
        key: p.termo ?? i,
        label: p.termo || '—',
        posicao: i + 1,
        texto: formatarNumero(p[campo]),
        sub: positivo(p.custo) ? formatarDinheiro(p.custo) : '',
      })),
  };
};

// o anúncio que abre escolhido: o que mais agendou; empate → o que mais gastou
export const anuncioInicial = anuncios => {
  const lista = anuncios || [];
  if (!lista.length) return null;
  return lista.reduce((a, b) => {
    const ga = num(a.agendaram) || 0;
    const gb = num(b.agendaram) || 0;
    if (gb !== ga) return gb > ga ? b : a;
    return (num(b.investimento) || 0) > (num(a.investimento) || 0) ? b : a;
  });
};

// a curva de retenção do anúncio: a curva por segundo (play_curve) quando
// houver; senão os pontos 3s · 25% · 50% · 75% · 100%
export const curvaDoAnuncio = anuncio => {
  const curva = (anuncio?.curva || []).map(num);
  if (curva.filter(v => v !== null).length >= 3)
    return { labels: curva.map((_, i) => `${i}s`), values: curva };
  const pontos = (anuncio?.retencao || []).filter(p => num(p?.pct) !== null);
  return {
    labels: pontos.map(p => String(p.ponto ?? '')),
    values: pontos.map(p => num(p.pct)),
  };
};

// ── a MICROANÁLISE das quedas da curva de retenção (item 451) ───────────
// curva por segundo: trechos fixos 0–3 s (o gancho), 3–8, 8–15, 15–30,
// 30–60 e daí até o fim; curva por pontos: de um ponto ao seguinte. Os 2–3
// trechos que mais perdem (pelo menos 3 pontos) e uma frase curta.
const CORTES_SEGUNDOS = [0, 3, 8, 15, 30, 60];
const QUEDA_MINIMA = 3;
export const quedasDaCurva = curva => {
  const labels = curva?.labels || [];
  const values = (curva?.values || []).map(num);
  const validos = values.map((v, i) => ({ v, i })).filter(p => p.v !== null);
  if (validos.length < 2) return { trechos: [], frase: '' };
  const porSegundo =
    labels.length === values.length &&
    labels.length >= 3 &&
    labels.every(l => /^\d+s$/.test(String(l)));

  // o valor mais perto do índice (para trás; senão para frente)
  const valorEm = i => {
    for (let k = i; k >= 0; k -= 1) if (values[k] !== null) return values[k];
    return validos[0].v;
  };
  const ultimo = validos[validos.length - 1].i;
  let janelas = [];
  if (porSegundo) {
    const cortes = CORTES_SEGUNDOS.filter(s => s < ultimo);
    janelas = cortes.map((s, k) => [
      s,
      Math.min(cortes[k + 1] ?? ultimo, ultimo),
    ]);
  } else {
    janelas = validos.slice(1).map((p, k) => [validos[k].i, p.i]);
  }
  const rotulo = (de, ate) =>
    porSegundo ? `${de} a ${ate} s` : `${labels[de]} a ${labels[ate]}`;
  const trechos = janelas
    .filter(([de, ate]) => ate > de)
    .map(([de, ate]) => {
      const perda = r1(valorEm(de) - valorEm(ate));
      return {
        de,
        ate,
        rotulo: rotulo(de, ate),
        perda,
        texto: `perde ${perda.toLocaleString('pt-BR')} pontos`,
      };
    })
    .filter(t => t.perda >= QUEDA_MINIMA)
    .sort((a, b) => b.perda - a.perda)
    .slice(0, 3);
  if (!trechos.length)
    return { trechos: [], frase: 'A curva cai devagar: sem queda forte.' };
  const maior = trechos[0];
  const segura = Math.round(valorEm(maior.ate));
  const frase =
    porSegundo && maior.de === 0
      ? `A maior queda é nos ${maior.ate} primeiros segundos: o gancho segura ${segura}%.`
      : `A maior queda é de ${maior.rotulo}: ficam ${segura}% assistindo.`;
  return { trechos, frase };
};

// ── a matemática das linhas (AqLinhas) ──────────────────────────────────
// pontos {x, y, i} dos valores não vazios dentro da caixa
export const pontosDaSerie = (values, { largura, altura, teto, pad = {} }) => {
  const { cima = 0, baixo = 0, esq = 0, dir = 0 } = pad;
  const n = (values || []).length;
  const passo = n > 1 ? (largura - esq - dir) / (n - 1) : 0;
  const max = teto > 0 ? teto : 1;
  const h = altura - cima - baixo;
  return (values || [])
    .map((v, i) => ({ v: num(v), i }))
    .filter(p => p.v !== null)
    .map(p => ({
      i: p.i,
      x: n > 1 ? esq + p.i * passo : largura / 2,
      y: cima + (1 - Math.min(Math.max(p.v, 0), max) / max) * h,
    }));
};

// curva suave MONOTONE (Fritsch–Carlson): entre dois pontos a linha nunca
// passa do mais alto nem do mais baixo (não inventa pico nem fura o chão)
export const caminhoSuave = pts => {
  if (!pts?.length) return '';
  let d = `M${r1(pts[0].x)},${r1(pts[0].y)}`;
  const n = pts.length;
  if (n === 1) return d;
  const dx = [];
  const m = [];
  for (let i = 0; i < n - 1; i += 1) {
    dx[i] = pts[i + 1].x - pts[i].x;
    m[i] = dx[i] ? (pts[i + 1].y - pts[i].y) / dx[i] : 0;
  }
  const t = new Array(n).fill(0);
  t[0] = m[0];
  t[n - 1] = m[n - 2];
  for (let i = 1; i < n - 1; i += 1)
    t[i] = m[i - 1] * m[i] <= 0 ? 0 : (m[i - 1] + m[i]) / 2;
  for (let i = 0; i < n - 1; i += 1) {
    if (m[i] === 0) {
      t[i] = 0;
      t[i + 1] = 0;
    } else {
      const a = t[i] / m[i];
      const b = t[i + 1] / m[i];
      const s = a * a + b * b;
      if (s > 9) {
        const k = 3 / Math.sqrt(s);
        t[i] = k * a * m[i];
        t[i + 1] = k * b * m[i];
      }
    }
  }
  for (let i = 0; i < n - 1; i += 1) {
    const p1 = pts[i];
    const p2 = pts[i + 1];
    const h = dx[i] / 3;
    const c1x = p1.x + h;
    const c1y = p1.y + t[i] * h;
    const c2x = p2.x - h;
    const c2y = p2.y - t[i + 1] * h;
    d += ` C${r1(c1x)},${r1(c1y)} ${r1(c2x)},${r1(c2y)} ${r1(p2.x)},${r1(p2.y)}`;
  }
  return d;
};

// marcas "redondas" do eixo (3–4 valores de 0 ao teto); inteiro = contagem
// de pessoas (nada de 2,5 agendamentos)
export const marcasEixo = (maximo, { quantas = 4, inteiro = false } = {}) => {
  const max = num(maximo) > 0 ? num(maximo) : 1;
  const bruto = max / (quantas - 1);
  const pot = 10 ** Math.floor(Math.log10(bruto));
  const passo =
    [1, 2, 2.5, 3, 4, 5, 10]
      .map(k => k * pot)
      .filter(p => !inteiro || Number.isInteger(p))
      .find(p => p >= bruto) ?? Math.ceil(bruto);
  const marcas = Array.from(
    { length: quantas },
    (_, i) => Math.round(i * passo * 1e6) / 1e6
  );
  return { teto: marcas[marcas.length - 1], marcas };
};

// ── 🧭 item 457 (02/12) — a JORNADA de uma fonte no molde do Meu Painel 3 ─
// Ele: "4 indicadores maiores, principais, e um indicador de conversão em
// destaque… traz contraste, traz direção ao olho… mais divisória, agrupar
// os dados em outras caixas". Cada fonte (e o total) vira até 4 BLOCOS, cada
// um com quadros numerados (número + conversão em pílula + linha do período)
// e o cartão azul da conversão do bloco com os passos. Os mesmos números de
// antes (servidor igual): só a arrumação muda.
//   contato  Contato → Agendamento (3 quadros; o Agendamento ocupa a linha
//            toda, é a conversão que mais importa)
//   agenda   Agendamento → Consulta realizada (+ "Não vieram" = avaliações
//            − consultas, como o bloco do Painel 3)
//   cirurgia Consulta → Cirurgia (+ a faixa "Aconteceu no período")
//   dinheiro Investimento → Retorno (só fonte com verba e o total)
// Bloco sem nenhum número some (zero some); "Blocos" liga e desliga.
const pctDe = (parte, todo) => {
  const a = num(parte);
  const b = num(todo);
  if (a === null || !(b > 0)) return null;
  const t = (a / b) * 100;
  return t > 100 ? null : r1(t);
};
const pilula = (pct, frase) =>
  pct === null || pct === undefined
    ? null
    : { chave: frase, texto: `${formatarTaxa(pct)} ${frase}` };
const linhaDoPasso = (rotulo, texto) => (texto ? { rotulo, texto } : null);

export const jornadaFonte = (board, fonte, partes) => {
  const d = board?.colunas?.[fonte?.key] || {};
  const on = new Set(normalizarPartes(partes));
  const v = k => num(d.etapas?.[k]?.valor) ?? 0;
  const t = k => taxaDaEtapa(d, k)?.pct ?? null;
  const tx = k => {
    const taxas = d?.taxas;
    if (taxas && Object.prototype.hasOwnProperty.call(taxas, k)) {
      const x = num(taxas[k]);
      return x !== null && x > 100 ? null : x;
    }
    return null;
  };
  const serieBruta = Array.isArray(d.serie) ? d.serie : [];
  const rotulos = serieBruta.map(p => rotuloDia(p?.dia));
  const serie = campo => {
    const s = serieBruta.map(p => num(p?.[campo]) ?? 0);
    return serieDesenhavel(s) ? s : [];
  };
  const quadro = (n, chave, rotulo, valor, extra = {}) => ({
    n,
    chave,
    rotulo,
    valor,
    texto: extra.dinheiro ? formatarDinheiro(valor) : formatarNumero(valor),
    medida: extra.medida || '',
    pilulas: (extra.pilulas || []).filter(Boolean),
    serie: extra.serie ? serie(extra.serie) : [],
    largo: !!extra.largo,
    chaveDoBloco: !!extra.chaveDoBloco,
  });
  const algum = qs => qs.some(q => (num(q.valor) || 0) > 0);
  const blocos = [];

  // 1. Contato → Agendamento
  if (on.has('contato')) {
    const pctAg = taxaAgendamentoPorContato(d);
    const quadros = [
      quadro(1, 'chegaram', 'Novos contatos', v('chegaram'), {
        medida: 'chegaram no período',
        serie: 'chegaram',
      }),
      quadro(2, 'orcamento', 'Orçamento enviado', v('orcamento'), {
        medida: 'pessoas',
        pilulas: [pilula(t('orcamento'), 'dos contatos')],
        serie: 'orcamento',
      }),
      quadro(3, 'agendaram', 'Agendaram', v('agendaram'), {
        medida: 'pessoas',
        pilulas: [
          pilula(t('agendaram'), 'dos orçamentos'),
          pilula(pctAg, 'dos contatos'),
        ],
        serie: 'agendaram',
        largo: true,
      }),
    ];
    if (algum(quadros))
      blocos.push({
        key: 'contato',
        de: 'Contato',
        para: 'Agendamento',
        quadros,
        principal: { pct: pctAg, frase: 'de quem chegou, agendou' },
        passos: [
          linhaDoPasso('Contato → orçamento', formatarTaxa(t('orcamento'))),
          linhaDoPasso('Orçamento → agendou', formatarTaxa(t('agendaram'))),
        ].filter(p => p && p.texto !== '—'),
        atividade: [],
      });
  }

  // 2. Agendamento → Consulta realizada
  if (on.has('agenda')) {
    const av = v('avaliacoes_av');
    const vieram = v('compareceram_av');
    const naoVieram = Math.max(av - vieram, 0);
    const pctNao = pctDe(naoVieram, av);
    const quadros = [
      quadro(1, 'avaliacoes_av', 'Avaliações na agenda', av, {
        medida: 'primeiras consultas',
        serie: 'avaliacoes_av',
      }),
      quadro(2, 'confirmaram_av', 'Confirmaram', v('confirmaram_av'), {
        medida: 'disseram sim',
        pilulas: [pilula(t('confirmaram_av'), 'das avaliações')],
      }),
      quadro(3, 'compareceram_av', 'Consultas realizadas', vieram, {
        medida: 'vieram',
        pilulas: [pilula(t('compareceram_av'), 'das avaliações')],
        serie: 'compareceram_av',
      }),
      quadro(4, 'nao_vieram', 'Não vieram', naoVieram, {
        medida: 'faltaram ou sem registro',
        pilulas: [pilula(pctNao, 'das avaliações')],
      }),
    ];
    if (algum(quadros))
      blocos.push({
        key: 'agenda',
        de: 'Agendamento',
        para: 'Consulta realizada',
        quadros,
        principal: {
          pct: t('compareceram_av'),
          frase: 'das avaliações, vieram',
        },
        passos: [
          linhaDoPasso('Confirmaram', formatarTaxa(t('confirmaram_av'))),
          linhaDoPasso('Não vieram', formatarTaxa(pctNao)),
        ].filter(p => p && p.texto !== '—'),
        atividade: [],
      });
  }

  // 3. Consulta → Cirurgia (+ o que aconteceu no período, fora da conversão)
  if (on.has('cirurgia') || on.has('atividade')) {
    const quadros = on.has('cirurgia')
      ? [
          quadro(1, 'consultas', 'Consultas realizadas', v('compareceram_av'), {
            medida: 'a turma do período',
          }),
          quadro(
            2,
            'indicacao_tm',
            'Indicação de cirurgia',
            v('indicacao_tm'),
            {
              medida: 'com indicação',
              pilulas: [pilula(t('indicacao_tm'), 'das consultas')],
            }
          ),
          quadro(3, 'fecharam_tm', 'Fecharam', v('fecharam_tm'), {
            medida: 'cirurgia marcada',
            pilulas: [
              pilula(t('fecharam_tm'), 'das indicações'),
              pilula(tx('fechamento_por_consulta'), 'das consultas'),
            ],
          }),
          quadro(4, 'operaram_tm', 'Operaram', v('operaram_tm'), {
            medida: 'da turma, já operaram',
            pilulas: [pilula(t('operaram_tm'), 'dos que fecharam')],
          }),
        ]
      : [];
    const atividade = on.has('atividade')
      ? atividadesDoBoard(board)
          .map(a => ({
            chave: a.key,
            rotulo: a.label,
            valor: num(d.atividade?.[a.key]?.valor) ?? 0,
            serie: serie(a.key),
          }))
          .filter(a => a.valor > 0)
          .map(a => ({ ...a, texto: formatarNumero(a.valor) }))
      : [];
    if (algum(quadros) || atividade.length) {
      const pctFech =
        tx('fechamento_por_consulta') ??
        pctDe(v('fecharam_tm'), v('compareceram_av'));
      blocos.push({
        key: 'cirurgia',
        de: 'Consulta',
        para: 'Cirurgia',
        quadros: algum(quadros) ? quadros : [],
        principal: { pct: pctFech, frase: 'das consultas, fecharam' },
        passos: [
          linhaDoPasso('Consulta → indicação', formatarTaxa(t('indicacao_tm'))),
          linhaDoPasso('Indicação → fechou', formatarTaxa(t('fecharam_tm'))),
          linhaDoPasso('Fechou → operou', formatarTaxa(t('operaram_tm'))),
        ].filter(p => p && p.texto !== '—'),
        atividade,
      });
    }
  }

  // 4. Investimento → Retorno (só com verba)
  const inv = num(d.investimento);
  if (on.has('dinheiro') && inv > 0) {
    const custo = k => num(d.custo_por?.[k]);
    const custoAg =
      custo('agendaram') ?? (v('agendaram') ? inv / v('agendaram') : null);
    const quadros = [
      quadro(1, 'investimento', 'Investido', inv, {
        dinheiro: true,
        medida: 'no período',
        serie: 'investimento',
      }),
      quadro(2, 'custo_lead', 'Custo por contato', custo('chegaram'), {
        dinheiro: true,
        medida: 'cada contato novo',
      }),
      quadro(3, 'custo_agendamento', 'Custo por agendamento', custoAg, {
        dinheiro: true,
        medida: 'cada agendamento',
        chaveDoBloco: true,
      }),
      quadro(
        4,
        'custo_fechamento',
        'Custo por fechamento',
        custo('fecharam_tm'),
        {
          dinheiro: true,
          medida: 'cada cirurgia fechada',
        }
      ),
    ]
      .filter(q => q.valor !== null)
      .map((q, i) => ({ ...q, n: i + 1 }));
    const roas = num(d.roas);
    blocos.push({
      key: 'dinheiro',
      de: 'Investimento',
      para: 'Retorno',
      dinheiro: true,
      quadros,
      principal:
        roas > 0
          ? {
              texto: formatarVezes(roas),
              frase: 'voltou para cada R$ 1 investido',
            }
          : {
              texto: custoAg ? formatarDinheiro(custoAg) : null,
              frase: 'por agendamento',
            },
      passos: [
        linhaDoPasso(
          'Receita',
          positivo(d.receita) ? formatarDinheiro(d.receita) : ''
        ),
        linhaDoPasso(
          'Custo por consulta',
          custo('compareceram_av')
            ? formatarDinheiro(custo('compareceram_av'))
            : ''
        ),
        linhaDoPasso(
          'Custo por cirurgia',
          custo('operaram') ? formatarDinheiro(custo('operaram')) : ''
        ),
      ].filter(Boolean),
      atividade: [],
    });
  }

  const semOrigem = !!FONTE_INFO[fonte?.key]?.semOrigem;
  const custoResumo = num(d.custo_por?.agendaram);
  return {
    key: fonte?.key,
    label: fonte?.label,
    cor: fonte?.cor,
    icone: fonte?.icone,
    total: !!fonte?.total,
    semOrigem,
    temDados: fonteTemDados(board, fonte?.key),
    rotulos,
    blocos,
    resumo: {
      agendaram: formatarNumero(v('agendaram')),
      conversao: taxaAgendamentoPorContato(d),
      custo: custoResumo > 0 ? formatarDinheiro(custoResumo) : '',
    },
    evidencias: fonte?.total || semOrigem ? [] : evidenciasDe(d),
    motivos: semOrigem ? motivosDe(d) : [],
  };
};
