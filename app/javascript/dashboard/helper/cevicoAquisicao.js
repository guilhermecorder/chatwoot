// 🧭 item 446 (01/12/2026) — MEU PAINEL · AQUISIÇÃO, a lógica pura.
// Pedido dele: uma tela do administrador, no visual do Meu Painel 3, que
// mostra de ONDE vem cada pessoa da jornada (Google anúncio, Meta anúncio,
// Instagram orgânico, Google orgânico, Outros), quanto custou e quanto
// voltou; e "ambientes completos de análise" por campanha e por anúncio.
// Aqui: cores/ícones das fontes, o "O que importa observar" (gargalos e
// oportunidades tirados dos números) e a matemática das linhas.
// 🧭 item 448 (01/12/2026), retorno dele: "muito poluído… o que for zero a
// gente pode tirar… adicionar e tirar… sanfona… a visão de planilha eu não
// tenho interesse, me interessa a visão de dashboard, os indicadores". A
// grade virou CARTÕES por fonte (zero some), as tabelas viraram cartões de
// campanha/anúncio em ranking, e o que a pessoa liga/desliga/abre/fecha
// fica guardado neste navegador (GUARDA).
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
  textoVariacao,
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

// ── o que fica GUARDADO neste navegador (item 448) ──────────────────────
// fontes: { tirar: [...], por: [...] } — tirar = fonte com dados que a
//   pessoa escondeu; por = fonte SEM dados que a pessoa quis ver mesmo assim
// indicadores: [keys] — os números que aparecem nos cartões
// abertas: { secao: true|false } — cada sanfona aberta ou fechada
// fonte: a aba escolhida no Detalhe por fonte
export const GUARDA = {
  fontes: 'cevico.aquisicao.fontes',
  indicadores: 'cevico.aquisicao.indicadores',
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
const positivo = v => (num(v) || 0) > 0;

// a fonte tem alguma coisa no período (gente em alguma etapa ou verba)?
export const fonteTemDados = (board, key) => {
  const d = board?.colunas?.[key];
  if (!d) return false;
  if (positivo(d.investimento)) return true;
  return Object.values(d.etapas || {}).some(e => positivo(e?.valor));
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

// ── os INDICADORES dos cartões (a pessoa liga e desliga) ────────────────
// agendamento é fixo: é a conversão principal (~R$ 150 cada, o maior
// compromisso)
export const INDICADORES = [
  {
    key: 'chegaram',
    label: 'Novos contatos',
    icone: 'i-lucide-user-plus',
    tipo: 'etapa',
    padrao: true,
  },
  {
    key: 'orcamento',
    label: 'Orçamentos',
    icone: 'i-lucide-file-text',
    tipo: 'etapa',
  },
  {
    key: 'agendaram',
    label: 'Agendamentos',
    icone: 'i-lucide-calendar-check',
    tipo: 'etapa',
    fixo: true,
  },
  {
    key: 'confirmaram',
    label: 'Confirmações',
    icone: 'i-lucide-badge-check',
    tipo: 'etapa',
  },
  {
    key: 'compareceram',
    label: 'Compareceram',
    icone: 'i-lucide-door-open',
    tipo: 'etapa',
    padrao: true,
  },
  {
    key: 'indicacoes',
    label: 'Indicações',
    icone: 'i-lucide-stethoscope',
    tipo: 'etapa',
  },
  {
    key: 'fecharam',
    label: 'Fecharam',
    icone: 'i-lucide-handshake',
    tipo: 'etapa',
    padrao: true,
  },
  {
    key: 'operaram',
    label: 'Cirurgias',
    icone: 'i-lucide-eye',
    tipo: 'etapa',
    padrao: true,
  },
  {
    key: 'investimento',
    label: 'Investido',
    icone: 'i-lucide-wallet',
    tipo: 'dinheiro',
    padrao: true,
  },
  {
    key: 'custo_agendamento',
    label: 'Custo por agend.',
    icone: 'i-lucide-target',
    tipo: 'dinheiro',
    padrao: true,
  },
  {
    key: 'roas',
    label: 'Retorno',
    icone: 'i-lucide-trending-up',
    tipo: 'dinheiro',
    padrao: true,
  },
];
export const indicadoresPadrao = () =>
  INDICADORES.filter(i => i.padrao || i.fixo).map(i => i.key);
export const normalizarIndicadores = v => {
  const validos = soTextos(v).filter(k => INDICADORES.some(i => i.key === k));
  const lista = validos.length ? [...new Set(validos)] : indicadoresPadrao();
  return lista.includes('agendaram') ? lista : [...lista, 'agendaram'];
};
export const alternarIndicador = (lista, key) => {
  const atual = normalizarIndicadores(lista);
  if (INDICADORES.find(i => i.key === key)?.fixo) return atual;
  return atual.includes(key) ? atual.filter(k => k !== key) : [...atual, key];
};

// a variação em palavras (subiu 12% / caiu 8%); neutra = gastar mais não é
// bom nem ruim (a seta fica cinza, a palavra continua)
const varDe = (valor, anterior, neutra = false) => {
  const v = variacao(valor, anterior);
  if (v.sentido === 'sem_base') return null;
  const t = textoVariacao(v);
  return neutra ? { ...t, classe: 'p3-var-igual' } : t;
};

// ── o CARTÃO de uma fonte (ou do total) na Visão geral ──────────────────
// principal = agendamentos (sempre, mesmo 0: é o que importa); os outros
// números só entram se ligados e maiores que zero; o dinheiro só na fonte
// com verba.
export const cartaoFonte = (board, fonte, indicadores) => {
  const d = board?.colunas?.[fonte?.key] || {};
  const on = new Set(normalizarIndicadores(indicadores));
  const etapa = k => d.etapas?.[k] || {};
  const ag = etapa('agendaram');
  const agendaram = num(ag.valor) ?? 0;

  const metricas = INDICADORES.filter(
    i => i.tipo === 'etapa' && !i.fixo && on.has(i.key)
  )
    .map(i => {
      const e = etapa(i.key);
      const v = num(e.valor);
      if (!v) return null;
      return {
        key: i.key,
        label: i.label,
        icone: i.icone,
        texto: formatarNumero(v),
        variacao: varDe(v, e.anterior),
      };
    })
    .filter(Boolean);

  const dinheiro = [];
  const inv = num(d.investimento);
  if (inv > 0) {
    if (on.has('investimento'))
      dinheiro.push({
        key: 'investimento',
        label: 'Investido',
        icone: 'i-lucide-wallet',
        texto: formatarDinheiro(inv),
        variacao: varDe(inv, d.investimento_anterior, true),
      });
    const custo =
      num(d.custo_por?.agendaram) ?? (agendaram ? inv / agendaram : null);
    const invAntes = num(d.investimento_anterior);
    const agAntes = num(ag.anterior);
    const custoAntes = invAntes > 0 && agAntes > 0 ? invAntes / agAntes : null;
    if (on.has('custo_agendamento') && custo > 0)
      dinheiro.push({
        key: 'custo_agendamento',
        label: 'Custo por agend.',
        icone: 'i-lucide-target',
        texto: formatarDinheiro(custo),
        variacao: varDe(custo, custoAntes, true),
        chave: true,
      });
    const roas = num(d.roas);
    if (on.has('roas') && roas > 0)
      dinheiro.push({
        key: 'roas',
        label: 'Retorno',
        icone: 'i-lucide-trending-up',
        texto: formatarVezes(roas),
        sub: positivo(d.receita) ? formatarDinheiro(d.receita) : '',
        variacao: null,
      });
  }

  return {
    key: fonte?.key,
    label: fonte?.label,
    cor: fonte?.cor,
    icone: fonte?.icone,
    total: !!fonte?.total,
    temDados: fonteTemDados(board, fonte?.key),
    principal: {
      valor: agendaram,
      texto: formatarNumero(agendaram),
      variacao: varDe(agendaram, ag.anterior),
    },
    metricas,
    dinheiro,
  };
};

// ── o FUNIL de uma fonte: etapas com gente, barras arredondadas ─────────
// largura = contra a maior etapa; pct = quanto da entrada chegou até ali
// (só quando a entrada, "Novos contatos", tem gente). Menos de 2 etapas
// com gente = nada para desenhar.
export const funilDaFonte = (board, key) => {
  const d = board?.colunas?.[key] || {};
  const passos = etapasDoBoard(board)
    .map(e => ({ ...e, valor: num(d.etapas?.[e.key]?.valor) }))
    .filter(p => p.valor > 0);
  if (passos.length < 2) return [];
  const topo = Math.max(...passos.map(p => p.valor));
  const entrada = num(d.etapas?.chegaram?.valor);
  return passos.map(p => ({
    key: p.key,
    label: p.label,
    icone: p.icone,
    chave: p.chave,
    valor: p.valor,
    texto: formatarNumero(p.valor),
    largura: Math.max(8, Math.round((p.valor / topo) * 100)),
    pct:
      entrada > 0 && p.key !== 'chegaram'
        ? formatarTaxa((p.valor / entrada) * 100)
        : null,
  }));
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

// ── DIVISÃO POR FONTE: só os gráficos que têm o que mostrar ─────────────
// donut com 1 fatia só não compara nada (some); a linha precisa de 2 dias
// ou mais com algo acima de zero
export const graficosVisaoGeral = (board, chavesVisiveis) => {
  const so = new Set(chavesVisiveis || []);
  const filtra = lista =>
    chavesVisiveis ? lista.filter(s => so.has(s.key)) : lista;
  const agend = filtra(fatiasPorFonte(board, 'agendaram'));
  const verba = filtra(fatiasPorFonte(board, 'investimento'));
  const s = board?.colunas?.total?.serie || [];
  const inv = s.map(p => num(p.investimento) ?? 0);
  const ag = s.map(p => num(p.agendaram) ?? 0);
  const series = [
    {
      key: 'investimento',
      label: 'Investido',
      values: inv,
      cor: COR_VERBA,
      format: formatarDinheiro,
      total: formatarDinheiro(inv.reduce((a, b) => a + b, 0)),
    },
    {
      key: 'agendaram',
      label: 'Agendamentos',
      values: ag,
      cor: COR_AGENDAMENTO,
      format: formatarNumero,
      total: formatarNumero(ag.reduce((a, b) => a + b, 0)),
    },
  ].filter(x => serieDesenhavel(x.values));
  return {
    agendamentos: agend.length >= 2 ? agend : null,
    verba: verba.length >= 2 ? verba : null,
    linha: series.length
      ? { labels: s.map(p => rotuloDia(p.dia)), series }
      : null,
  };
};

// ── DETALHE POR FONTE: campanhas e anúncios em CARTÕES (nada de planilha) ─
// os números de cada cartão (agendamento vai grande, fora desta lista)
// chave = o custo por agendamento (o que mais importa depois do agendamento)
export const CAMPOS_CAMPANHA = [
  { key: 'investimento', label: 'Investido', tipo: 'dinheiro' },
  {
    key: 'custo_agendamento',
    label: 'Custo/agend.',
    tipo: 'dinheiro',
    chave: true,
  },
  { key: 'leads', label: 'Leads' },
  { key: 'conversas', label: 'Conversas' },
  { key: 'cpl', label: 'CPL', tipo: 'dinheiro' },
  { key: 'ctr', label: 'CTR', tipo: 'pct' },
  { key: 'compareceram', label: 'Compareceram' },
  { key: 'fecharam', label: 'Fecharam' },
  { key: 'operaram', label: 'Cirurgias' },
  { key: 'roas', label: 'Retorno', tipo: 'vezes' },
];
export const CAMPOS_ANUNCIO = [
  { key: 'investimento', label: 'Investido', tipo: 'dinheiro' },
  {
    key: 'custo_agendamento',
    label: 'Custo/agend.',
    tipo: 'dinheiro',
    chave: true,
  },
  { key: 'ctr_link', label: 'CTR', tipo: 'pct' },
  { key: 'gancho', label: 'Gancho', tipo: 'pct' },
  { key: 'retencao_media', label: 'Retenção', tipo: 'pct' },
  { key: 'leads', label: 'Leads' },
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

// a ordem dos cartões (a pílula escolhe)
export const CRITERIOS_CAMPANHA = [
  { key: 'agendaram', label: 'Agendamentos', dir: 'desc' },
  {
    key: 'custo_agendamento',
    label: 'Custo por agend.',
    dir: 'asc',
    dinheiro: true,
  },
  { key: 'ctr', label: 'CTR', dir: 'desc' },
];
export const RANKINGS = [
  { key: 'agendaram', label: 'Agendamentos', dir: 'desc' },
  {
    key: 'custo_agendamento',
    label: 'Custo por agend.',
    dir: 'asc',
    dinheiro: true,
  },
  { key: 'ctr_link', label: 'CTR', dir: 'desc' },
  { key: 'gancho', label: 'Gancho', dir: 'desc' },
];
// os critérios que fazem sentido para esta lista (sem R$ = sem custo; sem
// CTR em nenhum item = sem CTR)
export const criteriosUteis = (criterios, itens) =>
  criterios.filter(
    (c, i) => i === 0 || (itens || []).some(it => positivo(it?.[c.key]))
  );

// os cartões: o que não teve verba nem resultado fica escondido (a menos que
// a pessoa peça), em ordem pelo critério (empate: quem gastou mais primeiro);
// a barra de cada um = agendamentos contra o que mais agendou
export const cartoesDaLista = (
  itens,
  {
    criterio,
    criterios = CRITERIOS_CAMPANHA,
    campos = CAMPOS_CAMPANHA,
    mostrarTudo = false,
  } = {}
) => {
  const todos = itens || [];
  const c = criterios.find(x => x.key === criterio) || criterios[0];
  const comAlgo = todos.filter(itemTemAlgo);
  const base = mostrarTudo ? todos : comAlgo;
  const porVerba = ordenar(base, 'investimento', 'desc');
  const ordenados = ordenar(porVerba, c.key, c.dir);
  const maior = Math.max(0, ...ordenados.map(i => num(i.agendaram) || 0));
  return {
    escondidos: todos.length - comAlgo.length,
    cartoes: ordenados.map((it, i) => {
      const agendaram = num(it.agendaram) ?? 0;
      return {
        key: it.id ?? it.nome ?? i,
        item: it,
        nome: it.nome || '—',
        posicao: i + 1,
        agendaram,
        barra:
          maior && agendaram > 0
            ? Math.max(4, Math.round((agendaram / maior) * 100))
            : 0,
        metricas: metricasDoItem(it, campos, c.key),
      };
    }),
  };
};

// as palavras do Google: leads quando houver; senão cliques
export const barrasPalavras = (palavras, cor) => {
  const lista = palavras || [];
  const campo = lista.some(p => positivo(p.leads)) ? 'leads' : 'cliques';
  return {
    campo,
    rotulo: campo === 'leads' ? 'Leads por palavra' : 'Cliques por palavra',
    linhas: ordenar(
      lista.filter(p => positivo(p[campo])),
      campo,
      'desc'
    )
      .slice(0, 10)
      .map((p, i) => ({
        key: p.termo ?? i,
        label: p.termo || '—',
        valor: num(p[campo]),
        texto: formatarNumero(p[campo]),
        sub: positivo(p.custo) ? formatarDinheiro(p.custo) : '',
        cor,
        melhor: i === 0,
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
