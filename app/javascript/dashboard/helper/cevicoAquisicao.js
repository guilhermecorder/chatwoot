// 🧭 item 446 (01/12/2026) — MEU PAINEL · AQUISIÇÃO, a lógica pura.
// Pedido dele: uma tela do administrador, no visual do Meu Painel 3, que
// mostra de ONDE vem cada pessoa da jornada (Google anúncio, Meta anúncio,
// Instagram orgânico, Google orgânico, Outros), quanto custou e quanto
// voltou; e "ambientes completos de análise" por campanha e por anúncio.
// Aqui: cores/ícones das fontes, as células da Visão geral, o "O que
// importa observar" (gargalos e oportunidades tirados dos números), as
// colunas das tabelas da Visão detalhada e a matemática das linhas.
// Dados: GET crm/acquisition/board e crm/acquisition/detail (contrato em
// tmp/item446_contrato.md). Campo sem dado = null → "—".
import {
  periodPresetsWith,
  periodRangeFor,
} from 'dashboard/helper/cevicoPeriod';
import {
  formatarDinheiro,
  formatarTaxa,
  formatarVezes,
  variacao,
} from 'dashboard/helper/cevicoPainel3Funil';

export { formatarDinheiro, formatarTaxa, formatarVezes };

const num = v => {
  if (v === null || v === undefined || v === '') return null;
  const x = Number(v);
  return Number.isFinite(x) ? x : null;
};

export const formatarNumero = v => {
  const x = num(v);
  return x === null ? '—' : x.toLocaleString('pt-BR');
};

// um valor de tabela pelo tipo da coluna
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
  { key: 'outros', label: 'Outros' },
];
export const FONTE_INFO = {
  google_ads: { cor: '#2563eb', icone: 'i-lucide-search', paga: true },
  meta_ads: { cor: '#7c3aed', icone: 'i-lucide-megaphone', paga: true },
  instagram_organico: { cor: '#db2777', icone: 'i-lucide-instagram' },
  google_organico: { cor: '#0891b2', icone: 'i-lucide-globe' },
  outros: { cor: '#64748b', icone: 'i-lucide-shuffle' },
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

// ── as ETAPAS da jornada (as linhas da Visão geral) ─────────────────────
export const ETAPAS_PADRAO = [
  { key: 'chegaram', label: 'Novos contatos' },
  { key: 'orcamento', label: 'Orçamento enviado' },
  { key: 'agendaram', label: 'Agendamento' },
  { key: 'confirmaram', label: 'Confirmação' },
  { key: 'compareceram', label: 'Comparecimento' },
  { key: 'indicacoes', label: 'Indicação de cirurgia' },
  { key: 'fecharam', label: 'Fechamento' },
  { key: 'operaram', label: 'Cirurgia realizada' },
];
export const ETAPA_ICONE = {
  chegaram: 'i-lucide-user-plus',
  orcamento: 'i-lucide-file-text',
  agendaram: 'i-lucide-calendar-check',
  confirmaram: 'i-lucide-badge-check',
  compareceram: 'i-lucide-door-open',
  indicacoes: 'i-lucide-stethoscope',
  fecharam: 'i-lucide-handshake',
  operaram: 'i-lucide-eye',
};
// a conversão que mais importa (custa ~R$ 150 e é o maior compromisso)
export const ETAPA_CHAVE = 'agendaram';

export const etapasDoBoard = board =>
  (board?.etapas?.length ? board.etapas : ETAPAS_PADRAO).map(e => ({
    ...e,
    icone: ETAPA_ICONE[e.key] || 'i-lucide-circle',
    chave: e.key === ETAPA_CHAVE,
  }));

// [Resultados, ...fontes] com os dados de cada uma
export const colunasDoBoard = board => {
  const colunas = board?.colunas || {};
  return [TOTAL_INFO, ...fontesDoBoard(board)].map(f => ({
    ...f,
    dados: colunas[f.key] || {},
  }));
};

// uma célula de etapa: número, variação e a barrinha
//   total → quanto da entrada chegou até aqui (o funil afinando);
//   fonte → quanto do total daquela etapa veio dela
export const celulaEtapa = (board, colKey, etapaKey) => {
  const col = board?.colunas?.[colKey] || {};
  const e = col.etapas?.[etapaKey] || {};
  const valor = num(e.valor);
  const anterior = num(e.anterior);
  const total = board?.colunas?.total?.etapas || {};
  const base =
    colKey === 'total'
      ? num(total.chegaram?.valor)
      : num(total[etapaKey]?.valor);
  const barra =
    valor !== null && base
      ? Math.min(100, Math.round((valor / base) * 100))
      : 0;
  return { valor, anterior, variacao: variacao(valor, anterior), barra };
};

// variação curtinha para a célula: seta + % (a palavra vai no title/aria)
export const varCurta = v => {
  if (!v || v.sentido === 'sem_base') return null;
  if (v.sentido === 'igual')
    return {
      icone: 'i-lucide-equal',
      texto: '0%',
      palavra: 'igual',
      classe: 'p3-var-igual',
    };
  const sobe = v.sentido === 'sobe';
  return {
    icone: sobe ? 'i-lucide-arrow-up' : 'i-lucide-arrow-down',
    texto: `${v.pct}%`,
    palavra: `${sobe ? 'subiu' : 'caiu'} ${v.pct}% contra o período anterior`,
    classe: sobe ? 'p3-var-sobe' : 'p3-var-desce',
  };
};

export const CUSTOS = [
  { key: 'chegaram', label: 'Custo por contato' },
  { key: 'agendaram', label: 'Custo por agendamento', chave: true },
  { key: 'compareceram', label: 'Custo por comparecimento' },
  { key: 'fecharam', label: 'Custo por fechamento' },
];

// a faixa do retorno: ROAS de cada coluna e a barra contra o maior
export const faixaRoas = board => {
  const cols = colunasDoBoard(board);
  const maior = Math.max(
    0,
    ...cols.filter(c => !c.total).map(c => num(c.dados.roas) || 0)
  );
  return cols.map(c => {
    const roas = num(c.dados.roas);
    return {
      key: c.key,
      roas,
      receita: num(c.dados.receita),
      barra:
        roas && maior
          ? Math.max(6, Math.round((Math.min(roas, maior) / maior) * 100))
          : 0,
    };
  });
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
// as passagens da jornada que a gente compara (de → para)
export const PASSOS = [
  { de: 'chegaram', para: 'agendaram', rotulo: 'contato → agendamento' },
  {
    de: 'agendaram',
    para: 'compareceram',
    rotulo: 'agendamento → comparecimento',
  },
  { de: 'compareceram', para: 'fecharam', rotulo: 'avaliação → fechamento' },
];
// abaixo disso a taxa é barulho
export const BASE_MINIMA = 5;

const taxaPasso = (etapas, passo) => {
  const de = num(etapas?.[passo.de]?.valor);
  const para = num(etapas?.[passo.para]?.valor);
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

  // 3. agendamentos do total caíram 10% ou mais
  const v = variacao(
    valor('total', 'agendaram'),
    anterior('total', 'agendaram')
  );
  if (v.sentido === 'desce' && v.pct >= 10)
    gargalos.push(
      item(
        'gargalo',
        'queda-total',
        `−${v.pct}%`,
        'agendamentos no total, contra antes'
      )
    );

  // 4. o agendamento mais barato (fonte paga)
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

  // 5. o melhor retorno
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

  // 6. quanto dos agendamentos veio do orgânico (sem verba)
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

// ── VISÃO DETALHADA: as colunas das tabelas ─────────────────────────────
// dinheiro: some na fonte sem R$ · chave: a coluna que importa (agendamento)
export const CAMPOS_CAMPANHA = [
  { key: 'objetivo', label: 'Objetivo', tipo: 'texto' },
  { key: 'investimento', label: 'Investido', tipo: 'dinheiro', dinheiro: true },
  { key: 'leads', label: 'Leads' },
  {
    key: 'cpl',
    label: 'CPL',
    tipo: 'dinheiro',
    dinheiro: true,
    menorMelhor: true,
  },
  { key: 'ctr', label: 'CTR', tipo: 'pct' },
  { key: 'agendaram', label: 'Agendam.', chave: true },
  {
    key: 'custo_agendamento',
    label: 'Custo/agend.',
    tipo: 'dinheiro',
    dinheiro: true,
    chave: true,
    menorMelhor: true,
  },
  { key: 'compareceram', label: 'Compar.' },
  { key: 'operaram', label: 'Cirurgias' },
  { key: 'roas', label: 'ROAS', tipo: 'vezes', dinheiro: true },
];
export const CAMPOS_ANUNCIO = [
  { key: 'investimento', label: 'Investido', tipo: 'dinheiro', dinheiro: true },
  { key: 'ctr_link', label: 'CTR', tipo: 'pct' },
  { key: 'gancho', label: 'Gancho', tipo: 'pct' },
  { key: 'retencao_media', label: 'Retenção', tipo: 'pct' },
  { key: 'leads', label: 'Leads' },
  { key: 'agendaram', label: 'Agendam.', chave: true },
  {
    key: 'custo_agendamento',
    label: 'Custo/agend.',
    tipo: 'dinheiro',
    dinheiro: true,
    chave: true,
    menorMelhor: true,
  },
  { key: 'operaram', label: 'Cirurgias' },
];
export const CAMPOS_PALAVRA = [
  { key: 'cliques', label: 'Cliques' },
  { key: 'custo', label: 'Custo', tipo: 'dinheiro', dinheiro: true },
  { key: 'leads', label: 'Leads', chave: true },
];

const vazio = v => v === null || v === undefined || v === '';
export const temDinheiro = linhas =>
  (linhas || []).some(
    l => num(l.investimento) !== null || num(l.custo) !== null
  );

// tira as colunas de R$ quando a fonte não tem verba e as que vieram
// vazias em TODAS as linhas (a coluna-chave fica sempre)
export const camposVisiveis = (campos, linhas) => {
  const lista = linhas || [];
  const comDinheiro = temDinheiro(lista);
  return campos.filter(c => {
    if (c.dinheiro && !comDinheiro) return false;
    if (c.chave && !c.dinheiro) return true;
    return lista.some(l => !vazio(l[c.key]));
  });
};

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

// barras da direita das campanhas: com R$, o custo por agendamento (mais
// barato primeiro); sem R$, os agendamentos (mais primeiro)
export const barrasCampanhas = (campanhas, cor) => {
  const lista = campanhas || [];
  const porCusto = temDinheiro(lista);
  const campo = porCusto ? 'custo_agendamento' : 'agendaram';
  return ordenar(
    lista.filter(
      c => num(c[campo]) !== null && (porCusto || num(c[campo]) > 0)
    ),
    campo,
    porCusto ? 'asc' : 'desc'
  )
    .slice(0, 8)
    .map((c, i) => ({
      key: c.id ?? c.nome,
      label: c.nome || '—',
      valor: num(c[campo]),
      texto: porCusto ? formatarDinheiro(c[campo]) : formatarNumero(c[campo]),
      cor,
      melhor: i === 0,
    }));
};

// rankings dos anúncios (a pílula escolhe)
export const RANKINGS = [
  { key: 'agendaram', label: 'Agendamentos', dir: 'desc', tipo: 'numero' },
  {
    key: 'custo_agendamento',
    label: 'Custo/agend.',
    dir: 'asc',
    tipo: 'dinheiro',
  },
  { key: 'ctr_link', label: 'CTR', dir: 'desc', tipo: 'pct' },
  { key: 'gancho', label: 'Gancho', dir: 'desc', tipo: 'pct' },
];
export const ranking = (linhas, criterioKey, cor) => {
  const c = RANKINGS.find(r => r.key === criterioKey) || RANKINGS[0];
  return ordenar(
    (linhas || []).filter(
      l => num(l[c.key]) !== null && (c.dir === 'asc' || num(l[c.key]) > 0)
    ),
    c.key,
    c.dir
  )
    .slice(0, 8)
    .map((l, i) => ({
      key: l.id ?? l.nome,
      label: l.nome || '—',
      valor: num(l[c.key]),
      texto: formatar(l[c.key], c.tipo),
      cor,
      melhor: i === 0,
    }));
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

const r1 = n => Math.round(n * 10) / 10;
// curva suave (Catmull-Rom → Bézier) que NÃO passa do ponto mais alto/baixo
// de cada trecho (nada de linha furando o chão)
export const caminhoSuave = (pts, t = 0.2) => {
  if (!pts?.length) return '';
  let d = `M${r1(pts[0].x)},${r1(pts[0].y)}`;
  if (pts.length === 1) return d;
  for (let i = 0; i < pts.length - 1; i += 1) {
    const p0 = pts[i - 1] || pts[i];
    const p1 = pts[i];
    const p2 = pts[i + 1];
    const p3 = pts[i + 2] || p2;
    const lo = Math.min(p1.y, p2.y);
    const hi = Math.max(p1.y, p2.y);
    const c1x = p1.x + (p2.x - p0.x) * t;
    const c1y = Math.min(hi, Math.max(lo, p1.y + (p2.y - p0.y) * t));
    const c2x = p2.x - (p3.x - p1.x) * t;
    const c2y = Math.min(hi, Math.max(lo, p2.y - (p3.y - p1.y) * t));
    d += ` C${r1(c1x)},${r1(c1y)} ${r1(c2x)},${r1(c2y)} ${r1(p2.x)},${r1(p2.y)}`;
  }
  return d;
};
