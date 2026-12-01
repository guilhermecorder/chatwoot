// 🧊 item 438 (30/11) — MEU PAINEL 3: as contas dos três blocos da jornada e
// dos macroindicadores. Tudo puro (sem Vue, sem API): a tela só desenha.
// 📊 retorno dele de 30/11 ("o mínimo do mínimo de texto… gráficos"): as
// peças dos gráficos (anéis, barras agora × antes, fatias do gasto, linhas
// por etapa) também saem daqui, prontas para os componentes do kit.
//
// Os números vêm de Crm::JourneyService (GET crm/home/journey): cada etapa e
// cada desvio traz o total do período (`valor`), o da base de comparação
// (`anterior`), as duas séries e a fórmula. As taxas aqui dividem os TOTAIS
// DO PERÍODO (não seguem as mesmas pessoas): quem agendou hoje pode ter
// chegado semana passada, por isso uma taxa pode passar de 100%.
// Os custos vêm de Crm::AcquisitionCostService (GET crm/acquisition_cost).

const NOTA_TAXA =
  'Conta do período: divide os totais do período, não segue as mesmas pessoas. Por isso pode passar de 100%.';

// ── os três blocos (pedido dele: "três grandes telas para cobrir a jornada")
// etapas: 4 quadrinhos numerados; `partes` = soma de desvios num quadrinho só
// conversoes: os dois passos; principal: a taxa grande do cartão
export const BLOCOS_P3 = [
  {
    key: 'aquisicao',
    de: 'Aquisição',
    para: 'Agendamento',
    etapas: [
      { chave: 'chegaram', rotulo: 'Chegaram' },
      { chave: 'orcamento', rotulo: 'Orçamentos enviados' },
      { chave: 'conversaram', rotulo: 'Conversaram' },
      { chave: 'agendaram', rotulo: 'Agendaram' },
    ],
    principal: {
      de: 'chegaram',
      para: 'agendaram',
      frase: 'de quem chegou, agendou',
    },
    conversoes: [
      { de: 'chegaram', para: 'orcamento', rotulo: 'Chegaram → orçamento' },
      { de: 'orcamento', para: 'agendaram', rotulo: 'Orçamento → agendaram' },
    ],
  },
  {
    key: 'agendamento',
    de: 'Agendamento',
    para: 'Consulta realizada',
    etapas: [
      { chave: 'agendaram', rotulo: 'Agendaram' },
      { chave: 'confirmaram', rotulo: 'Confirmaram' },
      {
        chave: 'desvios_consulta',
        rotulo: 'Faltas e remarcações',
        medida: 'consultas',
        partes: ['faltas', 'reagendamentos', 'cancelamentos'],
        formula:
          'Faltas + remarcações + cancelamentos de consultas no período. Cada parte, com a sua regra, abre no detalhe.',
      },
      { chave: 'compareceram', rotulo: 'Compareceram' },
    ],
    principal: {
      de: 'agendaram',
      para: 'compareceram',
      frase: 'de quem agendou, veio',
    },
    conversoes: [
      {
        de: 'agendaram',
        para: 'confirmaram',
        rotulo: 'Agendaram → confirmaram',
      },
      {
        de: 'confirmaram',
        para: 'compareceram',
        rotulo: 'Confirmaram → vieram',
      },
    ],
  },
  {
    key: 'cirurgia',
    de: 'Consulta',
    para: 'Cirurgia realizada',
    etapas: [
      { chave: 'compareceram', rotulo: 'Consultas realizadas' },
      { chave: 'indicacoes', rotulo: 'Indicação de cirurgia' },
      { chave: 'fecharam', rotulo: 'Fecharam a cirurgia' },
      { chave: 'operaram', rotulo: 'Cirurgias realizadas' },
    ],
    principal: {
      de: 'compareceram',
      para: 'operaram',
      frase: 'de quem consultou, operou',
    },
    conversoes: [
      {
        de: 'compareceram',
        para: 'indicacoes',
        rotulo: 'Consulta → indicação',
      },
      { de: 'indicacoes', para: 'fecharam', rotulo: 'Indicação → fecharam' },
    ],
  },
].map(b => ({ ...b, nota: NOTA_TAXA }));

// ── macroindicadores: o resumo para bater o olho ──
export const MACRO_P3 = [
  {
    key: 'contato',
    titulo: 'Do contato à consulta marcada',
    principal: {
      de: 'chegaram',
      para: 'agendaram',
      frase: 'de quem chegou, agendou',
    },
    // rótulos curtos (até 4 palavras): viram legenda das barras agora × antes
    linhas: [
      { chave: 'chegaram', rotulo: 'Leads' },
      { chave: 'orcamento', rotulo: 'Orçamentos' },
      { chave: 'agendaram', rotulo: 'Agendaram' },
    ],
    custos: 'gasto',
  },
  {
    key: 'cirurgia',
    titulo: 'Da consulta à cirurgia',
    principal: {
      de: 'compareceram',
      para: 'operaram',
      frase: 'de quem consultou, operou',
    },
    linhas: [
      { chave: 'compareceram', rotulo: 'Compareceram' },
      { chave: 'indicacoes', rotulo: 'Indicação' },
      { chave: 'fecharam', rotulo: 'Fecharam' },
      { chave: 'operaram', rotulo: 'Cirurgias' },
    ],
    custos: 'porEtapa',
  },
].map(m => ({ ...m, nota: NOTA_TAXA }));

// número de verdade ou null (null, undefined, texto e NaN viram null)
const num = v => {
  if (v === null || v === undefined || v === '') return null;
  const x = Number(v);
  return Number.isFinite(x) ? x : null;
};

export const etapaPorChave = (journey, key) =>
  (journey?.etapas || []).find(e => e?.key === key) || null;

export const desvio = (journey, key) =>
  (journey?.desvios || []).find(e => e?.key === key) || null;

// para ÷ de, em %; null quando a base é zero ou falta um dos dois
export const taxa = (de, para) => {
  const a = num(de);
  const b = num(para);
  if (a === null || b === null || a <= 0) return null;
  return (b / a) * 100;
};

// "34%" acima de 10%, "4,5%" abaixo, "—" sem base
export const formatarTaxa = v => {
  const x = num(v);
  if (x === null) return '—';
  if (x === 0) return '0%';
  if (Math.abs(x) >= 10) return `${Math.round(x).toLocaleString('pt-BR')}%`;
  return `${x.toLocaleString('pt-BR', {
    minimumFractionDigits: 1,
    maximumFractionDigits: 1,
  })}%`;
};

// R$ sem centavos a partir de R$ 100; com centavos abaixo (custo por lead)
export const formatarDinheiro = v => {
  const x = num(v);
  if (x === null) return '—';
  const casas = Math.abs(x) >= 100 ? 0 : 2;
  return x.toLocaleString('pt-BR', {
    style: 'currency',
    currency: 'BRL',
    minimumFractionDigits: casas,
    maximumFractionDigits: casas,
  });
};

// variação de um total contra a base: { sentido, pct }
//   sentido: 'sobe' | 'desce' | 'igual' | 'sem_base' (base zero ou ausente)
export const variacao = (atual, anterior) => {
  const a = num(atual);
  const b = num(anterior);
  if (a === null || b === null || b === 0)
    return { sentido: 'sem_base', pct: null };
  const pct = Math.round((Math.abs(a - b) / b) * 100);
  if (!pct) return { sentido: 'igual', pct: 0 };
  return { sentido: a > b ? 'sobe' : 'desce', pct };
};

// variação de uma TAXA: a diferença sai em pontos percentuais
export const variacaoPontos = (atual, anterior) => {
  const a = num(atual);
  const b = num(anterior);
  if (a === null || b === null) return { sentido: 'sem_base', pontos: null };
  const pontos = Math.round(Math.abs(a - b) * 10) / 10;
  if (!pontos) return { sentido: 'igual', pontos: 0 };
  return { sentido: a > b ? 'sobe' : 'desce', pontos };
};

// a variação em palavras + ícone (nunca só a cor: o Dr. Henrique é daltônico)
// classe = a do kit (.p3-var-sobe azul, .p3-var-desce laranja)
export const textoVariacao = v => {
  const quanto =
    v?.pontos !== undefined && v?.pontos !== null
      ? `${v.pontos.toLocaleString('pt-BR')} pts`
      : `${v?.pct}%`;
  if (v?.sentido === 'sobe')
    return {
      icone: 'i-lucide-arrow-up',
      texto: `subiu ${quanto}`,
      classe: 'p3-var-sobe',
    };
  if (v?.sentido === 'desce')
    return {
      icone: 'i-lucide-arrow-down',
      texto: `caiu ${quanto}`,
      classe: 'p3-var-desce',
    };
  if (v?.sentido === 'igual')
    return {
      icone: 'i-lucide-equal',
      texto: 'igual a antes',
      classe: 'p3-var-igual',
    };
  return { icone: 'i-lucide-minus', texto: 'sem base', classe: 'p3-var-igual' };
};

// soma balde a balde; um balde vazio (null) em TODAS as listas continua null
export const somarSeries = listas => {
  const validas = (listas || []).filter(Array.isArray);
  if (!validas.length) return [];
  const tamanho = Math.max(...validas.map(l => l.length));
  return Array.from({ length: tamanho }, (_, i) => {
    const vals = validas.map(l => num(l[i])).filter(v => v !== null);
    return vals.length ? vals.reduce((s, v) => s + v, 0) : null;
  });
};

const somar = vals => {
  const ok = vals.map(num).filter(v => v !== null);
  return ok.length ? ok.reduce((s, v) => s + v, 0) : null;
};

const tileAusente = (cfg, n) => ({
  n,
  chave: cfg.chave,
  rotulo: cfg.rotulo,
  medida: cfg.medida || '',
  formula: cfg.formula || '',
  valor: null,
  anterior: null,
  variacao: { sentido: 'sem_base', pct: null },
  serie: [],
  serieAnterior: null,
  contexto: [],
  partes: null,
  ausente: true,
});

const montarTile = (journey, cfg, n) => {
  if (cfg.partes) {
    const partes = cfg.partes.map(k => desvio(journey, k)).filter(Boolean);
    if (!partes.length) return tileAusente(cfg, n);
    const valor = somar(partes.map(p => p.valor));
    const anterior = somar(partes.map(p => p.anterior));
    return {
      n,
      chave: cfg.chave,
      rotulo: cfg.rotulo,
      medida: cfg.medida || '',
      formula: cfg.formula || '',
      valor,
      anterior,
      variacao: variacao(valor, anterior),
      serie: somarSeries(partes.map(p => p.serie)),
      serieAnterior: partes.some(p => Array.isArray(p.serie_anterior))
        ? somarSeries(partes.map(p => p.serie_anterior))
        : null,
      contexto: partes.some(p => p.contexto?.length)
        ? somarSeries(partes.map(p => p.contexto))
        : [],
      partes: partes.map(p => ({
        chave: p.key,
        rotulo: p.label,
        valor: num(p.valor),
        anterior: num(p.anterior),
        variacao: variacao(p.valor, p.anterior),
        formula: p.formula || '',
      })),
      ausente: false,
    };
  }
  const e = etapaPorChave(journey, cfg.chave);
  if (!e) return tileAusente(cfg, n);
  return {
    n,
    chave: cfg.chave,
    rotulo: cfg.rotulo,
    medida: e.medida || '',
    formula: e.formula || '',
    valor: num(e.valor),
    anterior: num(e.anterior),
    variacao: variacao(e.valor, e.anterior),
    serie: Array.isArray(e.serie) ? e.serie : [],
    serieAnterior: Array.isArray(e.serie_anterior) ? e.serie_anterior : null,
    contexto: Array.isArray(e.contexto) ? e.contexto : [],
    partes: null,
    ausente: false,
  };
};

// uma taxa entre duas etapas (lidas da jornada), agora e antes
const conversao = (journey, cfg) => {
  const de = etapaPorChave(journey, cfg.de);
  const para = etapaPorChave(journey, cfg.para);
  const atual = taxa(de?.valor, para?.valor);
  const anterior = taxa(de?.anterior, para?.anterior);
  return {
    de: cfg.de,
    para: cfg.para,
    rotulo: cfg.rotulo || '',
    frase: cfg.frase || '',
    atual,
    anterior,
    variacao: variacaoPontos(atual, anterior),
  };
};

// 📈 retorno dele de 30/11 ("gráfico de linha, entender melhor ali as
// nuances"): as linhas que a gaveta do bloco pode desenhar, agora × antes,
// uma por etapa com série (os desvios entram: cair é bom neles)
const linhasDoBloco = tiles =>
  tiles
    .filter(t => !t.ausente && t.serie.length)
    .map(t => ({
      chave: t.chave,
      rotulo: t.rotulo,
      medida: t.medida,
      serie: t.serie,
      serieAnterior: t.serieAnterior,
      bomQuandoSobe: !t.partes,
    }));

// tudo o que um bloco desenha
export const montarBloco = (journey, bloco) => {
  const tiles = bloco.etapas.map((cfg, i) => montarTile(journey, cfg, i + 1));
  const linhas = linhasDoBloco(tiles);
  // a linha que abre: a etapa final da taxa grande (ex.: Agendaram)
  const final = linhas.find(l => l.chave === bloco.principal.para);
  return {
    key: bloco.key,
    de: bloco.de,
    para: bloco.para,
    nota: bloco.nota,
    tiles,
    principal: conversao(journey, bloco.principal),
    passos: bloco.conversoes.map(c => conversao(journey, c)),
    // o funil do detalhe: só as etapas do caminho (os desvios não são degrau)
    funil: tiles
      .filter(t => !t.partes && !t.ausente)
      .map(t => ({ key: t.chave, label: t.rotulo, value: t.valor || 0 })),
    vazio: tiles.every(t => t.ausente),
    linhas,
    linhaPadrao: (final || linhas[linhas.length - 1])?.chave || null,
  };
};

// a linha não tem o que mostrar: sem baldes, ou zero agora E zero antes
export const semNumeros = (serie, serieAnterior) => {
  const soma = l =>
    (Array.isArray(l) ? l : []).reduce((s, v) => s + (num(v) || 0), 0);
  if (!Array.isArray(serie) || !serie.length) return true;
  return soma(serie) === 0 && soma(serieAnterior) === 0;
};

// as linhas dos macroindicadores
export const montarMacro = journey =>
  MACRO_P3.map(m => {
    const linhas = m.linhas.map(l => {
      const e = etapaPorChave(journey, l.chave);
      return {
        chave: l.chave,
        rotulo: l.rotulo,
        valor: e ? num(e.valor) : null,
        anterior: e ? num(e.anterior) : null,
        formula: e?.formula || '',
        ausente: !e,
        // retorno dele de 30/11: a linha da etapa no período, agora × antes
        serie: Array.isArray(e?.serie) ? e.serie : [],
        serieAnterior: Array.isArray(e?.serie_anterior)
          ? e.serie_anterior
          : null,
      };
    });
    // a linha do cartão: a etapa final (a de baixo da lista)
    const ultima = linhas[linhas.length - 1];
    return {
      key: m.key,
      titulo: m.titulo,
      nota: m.nota,
      custos: m.custos,
      principal: conversao(journey, m.principal),
      linhas,
      final:
        ultima && !ultima.ausente && ultima.serie.length
          ? {
              chave: ultima.chave,
              rotulo: ultima.rotulo,
              serie: ultima.serie,
              serieAnterior: ultima.serieAnterior,
            }
          : null,
    };
  });

// ── peças dos gráficos (retorno dele de 30/11: "pequenos gráficos,
// dashboards, gráfico de linha, coisa para ter noção mesmo") ──

// o anel de uma taxa: quanto do círculo pinta (0 a 100%; acima de 100%
// fecha o anel). null = sem base: só o trilho
export const arcoAnel = (pct, raio) => {
  const x = num(pct);
  const r = num(raio);
  if (x === null || r === null || r <= 0) return null;
  const total = Math.round(2 * Math.PI * r * 100) / 100;
  const parte = Math.min(100, Math.max(0, x)) / 100;
  return { total, cheio: Math.round(total * parte * 100) / 100 };
};

// ── gráficos com GRADIENTE e VIDRO (item 442, ele: "a mesma intenção de
// gradiente, de glass, desses gráficos que a gente está usando no resto") ──

// clareia um #rrggbb em direção ao branco (0 = igual, 1 = branco): o tom
// claro do começo do gradiente de cada fatia
export const clarear = (hex, quanto = 0.45) => {
  const m = /^#?([0-9a-f]{6})$/i.exec(String(hex || '').trim());
  if (!m) return hex;
  const t = Math.min(1, Math.max(0, num(quanto) ?? 0));
  const canal = i => {
    const c = parseInt(m[1].slice(i, i + 2), 16);
    return Math.round(c + (255 - c) * t)
      .toString(16)
      .padStart(2, '0');
  };
  return `#${canal(0)}${canal(2)}${canal(4)}`;
};

// as barras do kit (HBars) aceitam um gradiente CSS como cor da série
export const GRADIENTE_BARRA = {
  azul: 'linear-gradient(90deg, #93c5fd, #2563eb)',
  cinza: 'linear-gradient(90deg, #e2e8f0, #94a3b8)',
};

// as fatias do donut como ARCOS de ponta redonda, começando às 12 h e
// andando no sentido do relógio, com uma folga entre elas. Cada fatia
// devolve o caminho (d) e a direção do seu gradiente (x1,y1 → x2,y2: do tom
// claro no começo ao tom forte no fim). Fatia pequena demais para a ponta
// redonda vira um ponto. Uma fatia só = o círculo inteiro.
export const arcosDonut = (valores, { tamanho, espessura, folga = 3 }) => {
  const vals = (valores || []).map(v => Math.max(0, num(v) ?? 0));
  const total = vals.reduce((s, v) => s + v, 0);
  const t = num(tamanho);
  const e = num(espessura);
  if (!total || !t || !e || t <= e) return [];
  const c = t / 2;
  const r = (t - e) / 2;
  const r2 = v => Math.round(v * 100) / 100;
  const ponto = a => [r2(c + r * Math.cos(a)), r2(c + r * Math.sin(a))];
  const inicio = -Math.PI / 2;
  const positivos = vals.filter(v => v > 0).length;
  if (positivos === 1) {
    const topo = ponto(inicio);
    const base = ponto(inicio + Math.PI);
    return vals.map(v =>
      v > 0
        ? {
            d: `M ${topo[0]} ${topo[1]} A ${r2(r)} ${r2(r)} 0 1 1 ${base[0]} ${base[1]} A ${r2(r)} ${r2(r)} 0 1 1 ${topo[0]} ${topo[1]}`,
            x1: r2(c + r),
            y1: r2(c - r),
            x2: r2(c - r),
            y2: r2(c + r),
            ponto: false,
          }
        : null
    );
  }
  // a ponta redonda passa e/2 do fim do arco: corta isso + meia folga
  const corte = (e / 2 + num(folga) / 2) / r;
  let andado = 0;
  return vals.map(v => {
    if (v <= 0) return null;
    const a0 = inicio + (andado / total) * 2 * Math.PI;
    andado += v;
    const a1 = inicio + (andado / total) * 2 * Math.PI;
    let de = a0 + corte;
    let ate = a1 - corte;
    const ehPonto = ate - de <= 0.002;
    if (ehPonto) {
      const meio = (a0 + a1) / 2;
      de = meio - 0.001;
      ate = meio + 0.001;
    }
    const p0 = ponto(de);
    const p1 = ponto(ate);
    // arco longo: o gradiente vai até o lado oposto do começo
    const fimGrad = ate - de > Math.PI ? ponto(de + Math.PI) : p1;
    return {
      d: `M ${p0[0]} ${p0[1]} A ${r2(r)} ${r2(r)} 0 ${ate - de > Math.PI ? 1 : 0} 1 ${p1[0]} ${p1[1]}`,
      x1: p0[0],
      y1: p0[1],
      x2: fimGrad[0],
      y2: fimGrad[1],
      ponto: ehPonto,
    };
  });
};

// os anéis da gaveta do bloco: a taxa grande e os dois passos
export const aneisDoBloco = bloco =>
  bloco
    ? [bloco.principal, ...bloco.passos].map(c => ({
        chave: `${c.de}-${c.para}`,
        rotulo: c.frase || c.rotulo,
        atual: c.atual,
        anterior: c.anterior,
        variacao: c.variacao,
      }))
    : [];

// barras agora × antes (HBars com duas séries): uma linha por etapa
export const barrasAgoraAntes = linhas =>
  (linhas || []).map(l => ({
    key: l.chave,
    label: l.rotulo,
    values: [num(l.valor) ?? 0, num(l.anterior) ?? 0],
    hint: l.formula || '',
  }));

// cores das fontes de gasto: azul, roxo e laranja (seguras para daltônicos;
// a legenda escreve o nome, nunca só a cor)
const COR_GASTO = {
  google: '#2563eb',
  meta: '#7c3aed',
  whatsapp_ia: '#ea580c',
};

// as fatias do "Quanto gastamos" (DonutChart): só fonte com valor
export const fatiasGasto = gasto =>
  (gasto?.itens || [])
    .filter(i => num(i.valor) !== null && num(i.valor) > 0)
    .map(i => ({
      key: i.chave,
      label: i.rotulo,
      value: num(i.valor),
      color: COR_GASTO[i.chave] || '#64748b',
    }));

// as barras do "Quanto custou cada" (HBars, uma série): null vira traço
export const barrasCusto = custos =>
  (custos?.itens || []).map(i => ({
    key: i.chave,
    label: i.rotulo,
    values: [num(i.valor) ?? 0],
    hint: i.titulo || '',
  }));

// as faixas de nota da satisfação como barras (HBars, uma série)
export const barrasFaixas = faixas =>
  (faixas || []).map(f => ({
    key: f.key,
    label: f.label || f.key,
    values: [num(f.total) ?? 0],
    hint: `nota ${f.key} · ${formatarTaxa(f.pct)}`,
  }));

// ── custos (Crm::AcquisitionCostService) ──
// spend.google = { configured, cost } · spend.meta = { configured, spend, source }
// spend.whatsapp = { brl } · spend.ai = { brl } · spend.tech = WhatsApp + IA
// spend.ads = Google + Meta · spend.total = ads + tech
export const custosGasto = cost => {
  const s = cost?.spend;
  if (!s) return null;
  const google = s.google?.configured === false ? null : num(s.google?.cost);
  const meta =
    s.meta?.configured === false && !s.meta?.source ? null : num(s.meta?.spend);
  const tech = num(s.tech) ?? somar([s.whatsapp?.brl, s.ai?.brl]);
  return {
    itens: [
      {
        chave: 'google',
        rotulo: 'Google',
        valor: google,
        titulo: 'Anúncios do Google no período (custo do GA4).',
      },
      {
        chave: 'meta',
        rotulo: 'Meta',
        valor: meta,
        titulo: 'Anúncios da Meta (Instagram e Facebook) no período.',
      },
      {
        chave: 'whatsapp_ia',
        rotulo: 'WhatsApp e IA',
        valor: tech,
        titulo:
          'Fatura do WhatsApp da Meta + uso da IA dos atendentes no período, em reais.',
      },
    ],
    soma: {
      rotulo: 'Soma',
      valor: num(s.total),
      titulo: 'Google + Meta + WhatsApp + IA no período.',
    },
  };
};

const dividir = (total, base) => {
  const t = num(total);
  const b = num(base);
  if (t === null || b === null || b <= 0) return null;
  return Math.round((t / b) * 100) / 100;
};

// quanto custou cada etapa. `fonteCevico: false` = a chavinha de fonte está
// em outra lente: o gasto é da CEVICO, então não divide por agendamentos de
// outra fonte
export const custosPorEtapa = (cost, journey, { fonteCevico = true } = {}) => {
  const s = cost?.spend;
  if (!s) return null;
  const agendaram = etapaPorChave(journey, 'agendaram');
  return {
    itens: [
      {
        chave: 'por_lead',
        rotulo: 'Por lead de anúncio',
        valor: num(cost.summary?.cpl_ads),
        titulo:
          'Google + Meta ÷ leads novos que vieram dos anúncios do Google e da Meta no período.',
      },
      {
        chave: 'por_agendamento',
        rotulo: 'Por agendamento',
        valor: fonteCevico ? dividir(s.total, agendaram?.valor) : null,
        titulo: fonteCevico
          ? 'Gasto total ÷ pessoas que agendaram consulta no período (leads novos e pacientes da base).'
          : 'Só na fonte CEVICO: o gasto é da CEVICO.',
      },
      {
        chave: 'por_cirurgia',
        rotulo: 'Por cirurgia realizada',
        valor: num(cost.summary?.cac_total),
        titulo:
          'Gasto total ÷ pacientes da CEVICO com a 1ª cirurgia realizada no período (o CAC total do Financeiro).',
      },
    ],
    soma: {
      rotulo: 'Soma investida',
      valor: num(s.total),
      titulo: 'Google + Meta + WhatsApp + IA no período.',
    },
  };
};
