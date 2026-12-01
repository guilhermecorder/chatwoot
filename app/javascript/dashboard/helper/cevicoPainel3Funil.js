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

export const NOTA_TAXA =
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
  // 🩺 item 442 (30/11 noite, ele: "consulta realizada é o que importa. Eu
  // quero saber a AVALIAÇÃO… quero que fique aqui tudo que é confirmação e
  // comparecimento"): os três números depois de Agendaram contam só a
  // AVALIAÇÃO (primeira consulta), pela DATA DA CONSULTA no período
  // (etapas_avaliacao). As taxas saem de `avaliacoes` e seguem as mesmas
  // consultas: nunca passam de 100% (adeus "Confirmaram → vieram 141%").
  {
    key: 'agendamento',
    de: 'Agendamento',
    para: 'Consulta realizada',
    etapas: [
      // 📅 item 449 (01/12): o volume de avaliações NA AGENDA no período (não
      // quem agendou no período — esse fica no bloco de cima)
      { chave: 'avaliacoes_av', rotulo: 'Avaliações' },
      { chave: 'confirmaram_av', rotulo: 'Confirmaram' },
      { chave: 'compareceram_av', rotulo: 'Compareceram' },
      // fora do caminho (não é degrau do funil) e cair é bom
      { chave: 'faltaram_av', rotulo: 'Faltaram', desvio: true },
    ],
    principal: {
      avaliacoes: true,
      de: ['compareceram', 'faltaram'],
      para: 'compareceram',
      frase: 'das avaliações, vieram',
      linha: 'compareceram_av',
    },
    conversoes: [
      {
        avaliacoes: true,
        de: 'total',
        para: 'confirmaram',
        rotulo: 'Confirmaram',
      },
      {
        avaliacoes: true,
        de: ['compareceram', 'faltaram'],
        para: 'faltaram',
        rotulo: 'Faltaram',
      },
    ],
    nota: 'As taxas seguem as avaliações com data no período: confirmação = confirmaram ÷ avaliações; comparecimento e falta = sobre quem veio + quem faltou. Nunca passam de 100%.',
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
].map(b => ({ nota: NOTA_TAXA, ...b }));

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

// item 442: as etapas só da avaliação vêm à parte (etapas_avaliacao), para
// a Jornada do painel clássico não desenhá-las
export const etapaPorChave = (journey, key) =>
  [...(journey?.etapas || []), ...(journey?.etapas_avaliacao || [])].find(
    e => e?.key === key
  ) || null;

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
  desvio: !!cfg.desvio,
  bomQuandoSobe: !cfg.partes && !cfg.desvio,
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
      desvio: !!cfg.desvio,
      bomQuandoSobe: false,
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
    // item 442: Faltaram fica fora do caminho e cair é bom nele
    desvio: !!cfg.desvio,
    bomQuandoSobe: !cfg.desvio,
    ausente: false,
  };
};

// uma taxa entre duas etapas (lidas da jornada), agora e antes. Com
// `avaliacoes: true` (item 442) os dois lados saem do resumo das avaliações
// (`de` pode ser uma lista: soma)
const conversao = (journey, cfg) => {
  const ler = cfg.avaliacoes
    ? // eslint-disable-next-line no-use-before-define
      c => valoresAvaliacao(journey, c)
    : // eslint-disable-next-line no-use-before-define
      c => valoresDe(journey, c);
  const de = ler(cfg.de);
  const para = ler(cfg.para);
  const atual = taxa(de.valor, para.valor);
  const anterior = taxa(de.anterior, para.anterior);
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
      bomQuandoSobe: t.bomQuandoSobe,
    }));

// tudo o que um bloco desenha
export const montarBloco = (journey, bloco) => {
  const tiles = bloco.etapas.map((cfg, i) => montarTile(journey, cfg, i + 1));
  const linhas = linhasDoBloco(tiles);
  // a linha que abre: a etapa final da taxa grande (ex.: Agendaram)
  const final = linhas.find(
    l => l.chave === (bloco.principal.linha || bloco.principal.para)
  );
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
      .filter(t => !t.partes && !t.desvio && !t.ausente)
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

// ── ESCALA DO EIXO das linhas (item 442, 30/11 noite, ele: "não precisa ter
// 2 degraus nesse gráfico. O topo dele é 20, mas você está mostrando até o
// 40. Poderia mostrar até o 30… 50% acima só do topo") ──
// teto = o maior número × folga (1,5 = 50% acima), arredondado PARA CIMA num
// número redondo: 20 → 30 · 26 → 40 · 16 → 25 · 3 → 5. Nunca abaixo do
// maior número. Abaixo de 10 só inteiros (contamos pessoas e consultas).
const TETOS_REDONDOS = [1, 1.5, 2, 2.5, 3, 4, 5, 6, 8, 10];
const TETOS_INTEIROS = [1, 2, 3, 4, 5, 6, 8, 10];
const arred = v => Math.round(v * 1e6) / 1e6;

export const tetoDoEixo = (maximo, folga = 1.5) => {
  const m = Math.max(0, num(maximo) ?? 0);
  const f = Math.max(1, num(folga) ?? 1.5);
  const alvo = m * f;
  if (alvo <= 0) return 1;
  const pot = 10 ** Math.floor(Math.log10(alvo));
  const lista = pot === 1 ? TETOS_INTEIROS : TETOS_REDONDOS;
  const teto = lista.map(x => arred(x * pot)).find(x => x >= arred(alvo));
  return Math.max(teto ?? arred(10 * pot), m);
};

// passo "redondo": 1, 2, 2,5 ou 5 vezes uma potência de 10
const passoRedondo = passo => {
  if (!(passo > 0)) return false;
  const pot = 10 ** Math.floor(Math.log10(passo));
  const mantissa = arred(passo / pot);
  return [1, 2, 2.5, 5].includes(mantissa);
};

// as marcas do eixo (de 0 ao teto): de 3 a 5 linhas, com passo redondo e
// inteiro quando o teto é inteiro (30 → 0 · 10 · 20 · 30)
export const marcasDoEixo = teto => {
  const t = num(teto);
  if (!t || t <= 0) return [0, 1];
  const inteiro = Number.isInteger(t) && t >= 2;
  const partes =
    [3, 4, 2, 5].find(d => {
      const passo = arred(t / d);
      return passoRedondo(passo) && (!inteiro || Number.isInteger(passo));
    }) || 4;
  return Array.from({ length: partes + 1 }, (_, i) => arred((t / partes) * i));
};

// ── A GAVETA DE CADA NÚMERO (item 442, ele: "o expandido sem os indicadores,
// sem os gráficos, eu não consigo ter comparativo… quero que o ambiente dos
// outros 4 indicadores sejam parecidos, equivalentes" à gaveta da taxa) ──
// Cada quadrinho abre no MESMO molde da gaveta do bloco: barras agora ×
// antes (ele e as etapas ligadas), anéis com as taxas ligadas a ele e a
// linha dia a dia com pílulas. Tudo com o que a jornada JÁ traz (etapas,
// desvios e a turma do orçamento), sem pedir nada novo ao servidor.

// rótulo curto de etapas e desvios que não estão no bloco aberto
const ROTULO_CURTO = {
  chegaram: 'Chegaram',
  conversaram: 'Conversaram',
  orcamento: 'Orçamentos',
  agendaram: 'Agendaram',
  confirmaram: 'Confirmaram',
  compareceram: 'Compareceram',
  indicacoes: 'Indicação',
  fecharam: 'Fecharam',
  operaram: 'Cirurgias',
  pos_op: 'Pós-operatório',
  marcadas: 'Consultas marcadas',
  faltas: 'Faltaram',
  reagendamentos: 'Remarcaram',
  cancelamentos: 'Cancelaram',
  avaliacoes_av: 'Avaliações',
  confirmaram_av: 'Confirmaram',
  compareceram_av: 'Compareceram',
  faltaram_av: 'Faltaram',
  avaliacoes: 'Avaliações',
  sem_registro: 'Sem registro',
};

// uma taxa da gaveta: para ÷ de (de pode ser uma lista: soma) ou a turma do
// orçamento (segue as mesmas pessoas). rótulo de até 4 palavras
const tx = (de, para, rotulo) => ({ de, para, rotulo });
const TURMA = { turma: 'orcamento_consulta', rotulo: 'Orçados que agendaram' };
// item 442: as taxas da AVALIAÇÃO (saem de `avaliacoes`, nunca passam de 100%)
const txAv = (de, para, rotulo, dica) => ({
  avaliacoes: true,
  de,
  para,
  rotulo,
  dica,
});
const CONFIRMACAO = txAv(
  'total',
  'confirmaram',
  'Confirmação',
  'Confirmaram ÷ avaliações com data no período.'
);
const VEIO_OU_FALTOU = ['compareceram', 'faltaram'];
const COMPARECIMENTO = txAv(
  VEIO_OU_FALTOU,
  'compareceram',
  'Comparecimento',
  'Vieram ÷ (vieram + faltaram) nas avaliações do período.'
);
const FALTA = txAv(
  VEIO_OU_FALTOU,
  'faltaram',
  'Falta',
  'Faltaram ÷ (vieram + faltaram) nas avaliações do período.'
);
// Agendaram também abre o "Tempo até agendar" (ele: "o tempo médio que leva
// para a pessoa agendar com a gente desde que ela chega a primeira vez")
const GAVETA_AGENDARAM = {
  ligadas: ['marcadas', 'confirmaram_av', 'compareceram_av'],
  taxas: [
    tx('chegaram', 'agendaram', 'Chegaram → agendaram'),
    CONFIRMACAO,
    COMPARECIMENTO,
  ],
  tempo: true,
};

// bloco → quadrinho → { ligadas: [chaves], taxas: [...] }
export const GAVETA_P3 = {
  aquisicao: {
    chegaram: {
      ligadas: ['orcamento', 'conversaram', 'agendaram'],
      taxas: [
        tx('chegaram', 'orcamento', 'Chegaram → orçamento'),
        tx('chegaram', 'conversaram', 'Chegaram → conversaram'),
        tx('chegaram', 'agendaram', 'Chegaram → agendaram'),
      ],
    },
    orcamento: {
      ligadas: ['chegaram', 'agendaram'],
      taxas: [
        tx('chegaram', 'orcamento', 'Chegaram → orçamento'),
        tx('orcamento', 'agendaram', 'Orçamento → agendaram'),
        TURMA,
      ],
    },
    conversaram: {
      ligadas: ['chegaram', 'orcamento', 'agendaram'],
      taxas: [
        tx('chegaram', 'conversaram', 'Chegaram → conversaram'),
        tx('conversaram', 'orcamento', 'Conversaram → orçamento'),
        tx('conversaram', 'agendaram', 'Conversaram → agendaram'),
      ],
    },
    agendaram: GAVETA_AGENDARAM,
  },
  agendamento: {
    agendaram: GAVETA_AGENDARAM,
    avaliacoes_av: {
      ligadas: ['agendaram', 'confirmaram_av', 'compareceram_av'],
      taxas: [CONFIRMACAO, COMPARECIMENTO, FALTA],
    },
    confirmaram_av: {
      ligadas: ['avaliacoes_av', 'agendaram', 'compareceram_av'],
      taxas: [CONFIRMACAO, COMPARECIMENTO, FALTA],
    },
    compareceram_av: {
      ligadas: [
        'avaliacoes_av',
        'confirmaram_av',
        'faltaram_av',
        'sem_registro',
      ],
      taxas: [COMPARECIMENTO, CONFIRMACAO, FALTA],
    },
    faltaram_av: {
      ligadas: ['avaliacoes_av', 'compareceram_av', 'sem_registro'],
      taxas: [FALTA, COMPARECIMENTO, CONFIRMACAO],
    },
  },
  cirurgia: {
    compareceram: {
      ligadas: ['indicacoes', 'operaram'],
      taxas: [
        tx('compareceram', 'indicacoes', 'Consulta → indicação'),
        tx('compareceram', 'operaram', 'Consulta → cirurgia'),
      ],
    },
    indicacoes: {
      ligadas: ['compareceram', 'fecharam'],
      taxas: [
        tx('compareceram', 'indicacoes', 'Consulta → indicação'),
        tx('indicacoes', 'fecharam', 'Indicação → fecharam'),
      ],
    },
    fecharam: {
      ligadas: ['indicacoes', 'operaram'],
      taxas: [
        tx('indicacoes', 'fecharam', 'Indicação → fecharam'),
        tx('fecharam', 'operaram', 'Fecharam → operaram'),
      ],
    },
    operaram: {
      ligadas: ['fecharam', 'compareceram', 'pos_op'],
      taxas: [
        tx('fecharam', 'operaram', 'Fecharam → operaram'),
        tx('compareceram', 'operaram', 'Consulta → cirurgia'),
      ],
    },
  },
};

// etapa ou desvio da jornada pela chave
function itemDaJornada(journey, chave) {
  return etapaPorChave(journey, chave) || desvio(journey, chave);
}

// valor e anterior de uma chave (ou da soma de uma lista de chaves)
function valoresDe(journey, chave) {
  const itens = [].concat(chave).map(k => itemDaJornada(journey, k));
  if (itens.some(i => !i)) return { valor: null, anterior: null };
  return {
    valor: somar(itens.map(i => i.valor)),
    anterior: somar(itens.map(i => i.anterior)),
  };
}

// os mesmos números do resumo das avaliações (`avaliacoes`: total,
// confirmaram, compareceram, faltaram, sem_registro, anterior). Sem o
// resumo, cai nas etapas da avaliação (o total, aí, fica sem base)
const AV_ETAPA = {
  confirmaram: 'confirmaram_av',
  compareceram: 'compareceram_av',
  faltaram: 'faltaram_av',
};
function valoresAvaliacao(journey, campos) {
  const lista = [].concat(campos);
  const av = journey?.avaliacoes;
  if (av && typeof av === 'object') {
    const ler = obj => somar(lista.map(c => obj?.[c]));
    return { valor: ler(av), anterior: av.anterior ? ler(av.anterior) : null };
  }
  if (lista.some(c => !AV_ETAPA[c])) return { valor: null, anterior: null };
  return valoresDe(
    journey,
    lista.map(c => AV_ETAPA[c])
  );
}

const anelDaGaveta = (journey, t) => {
  if (t.avaliacoes) {
    const de = valoresAvaliacao(journey, t.de);
    const para = valoresAvaliacao(journey, t.para);
    const atual = taxa(de.valor, para.valor);
    const anterior = taxa(de.anterior, para.anterior);
    return {
      chave: `av-${t.para}`,
      rotulo: t.rotulo,
      atual,
      anterior,
      variacao: variacaoPontos(atual, anterior),
      dica: t.dica,
    };
  }
  if (t.turma) {
    const turma = journey?.[t.turma] || {};
    const atual = num(turma.agora?.taxa);
    const anterior = num(turma.antes?.taxa);
    return {
      chave: 'turma-orcamento',
      rotulo: t.rotulo,
      atual,
      anterior,
      variacao: variacaoPontos(atual, anterior),
      dica: 'Das pessoas que receberam orçamento no período, quantas agendaram consulta depois. Segue as mesmas pessoas.',
    };
  }
  const de = valoresDe(journey, t.de);
  const para = valoresDe(journey, t.para);
  const atual = taxa(de.valor, para.valor);
  const anterior = taxa(de.anterior, para.anterior);
  return {
    chave: `${[].concat(t.de).join('+')}-${t.para}`,
    rotulo: t.rotulo,
    atual,
    anterior,
    variacao: variacaoPontos(atual, anterior),
    dica: NOTA_TAXA,
  };
};

// peças que saem do resumo das avaliações (barras; sem linha por dia)
const PECAS_AVALIACAO = {
  avaliacoes: {
    campo: 'total',
    formula:
      'Avaliações (primeiras consultas) com data no período. Canceladas ficam fora.',
    bom: true,
  },
  sem_registro: {
    campo: 'sem_registro',
    formula:
      'Avaliações do período sem presença nem falta marcada na conferência do dia.',
    bom: false,
  },
};
function pecaDaAvaliacao(journey, k) {
  const av = journey?.avaliacoes;
  const cfg = PECAS_AVALIACAO[k];
  if (!av || typeof av !== 'object' || !cfg) return null;
  return {
    chave: k,
    rotulo: ROTULO_CURTO[k],
    medida: 'consultas',
    formula: cfg.formula,
    valor: num(av[cfg.campo]),
    anterior: av.anterior ? num(av.anterior[cfg.campo]) : null,
    serie: [],
    serieAnterior: null,
    contexto: [],
    bomQuandoSobe: cfg.bom,
  };
}

// tudo o que a gaveta de UM quadrinho desenha. `bloco` = montarBloco();
// `chave` = a do quadrinho aberto
export const montarGaveta = (journey, bloco, chave) => {
  const tile = (bloco?.tiles || []).find(t => t.chave === chave);
  if (!tile) return null;
  const cfg = GAVETA_P3[bloco.key]?.[chave] || {
    ligadas: bloco.tiles
      .filter(t => t.chave !== chave && !t.partes)
      .map(t => t.chave),
    taxas: [],
  };
  const rotuloDe = k =>
    bloco.tiles.find(t => t.chave === k && !t.partes)?.rotulo ||
    ROTULO_CURTO[k] ||
    itemDaJornada(journey, k)?.label ||
    k;

  // as peças: o quadrinho (ou as suas partes) e as etapas ligadas
  const pecaDaJornada = k => {
    if (PECAS_AVALIACAO[k]) return pecaDaAvaliacao(journey, k);
    const e = itemDaJornada(journey, k);
    if (!e) return null;
    return {
      chave: k,
      rotulo: rotuloDe(k),
      medida: e.medida || '',
      formula: e.formula || '',
      valor: num(e.valor),
      anterior: num(e.anterior),
      serie: Array.isArray(e.serie) ? e.serie : [],
      serieAnterior: Array.isArray(e.serie_anterior) ? e.serie_anterior : null,
      contexto: Array.isArray(e.contexto) ? e.contexto : [],
      bomQuandoSobe: e.bom_quando_sobe !== false,
    };
  };
  const doTile = tile.ausente
    ? null
    : {
        chave: tile.chave,
        rotulo: tile.rotulo,
        medida: tile.medida,
        formula: tile.formula,
        valor: tile.valor,
        anterior: tile.anterior,
        serie: tile.serie,
        serieAnterior: tile.serieAnterior,
        contexto: tile.contexto,
        bomQuandoSobe: tile.bomQuandoSobe,
      };
  const partes = (tile.partes || []).map(p => pecaDaJornada(p.chave));
  const ligadas = cfg.ligadas.map(pecaDaJornada);

  // barras: as partes (quando o quadrinho é uma soma) ou ele mesmo, e as ligadas
  const nasBarras = [...(tile.partes ? partes : [doTile]), ...ligadas].filter(
    Boolean
  );
  // pílulas da linha: ele primeiro (a soma), depois partes e ligadas
  const nasLinhas = [doTile, ...partes, ...ligadas].filter(
    p => p && p.serie.length
  );

  return {
    barras: barrasAgoraAntes(nasBarras),
    variacoes: nasBarras.map(p => ({
      chave: p.chave,
      rotulo: p.rotulo,
      variacao: variacao(p.valor, p.anterior),
    })),
    aneis: cfg.taxas.map(t => anelDaGaveta(journey, t)),
    linhas: nasLinhas,
    linhaPadrao: nasLinhas[0]?.chave || null,
    // eslint-disable-next-line no-use-before-define
    tempo: cfg.tempo ? montarTempoAteAgendar(journey) : null,
  };
};

// ── TEMPO ATÉ AGENDAR (item 442, ele: "o período que a pessoa chegou, a
// curva média, o tempo médio que leva para a pessoa agendar com a gente
// desde que ela chega a primeira vez") ──
// journey.tempo_ate_agendar = { pessoas, media_dias, mediana_dias,
// anterior | null, faixas, chegada, serie_media }. Sem ele: null.
const COR_CHEGADA = {
  no_periodo: '#2563eb',
  periodo_anterior: '#7c3aed',
  antes: '#0891b2',
};

export const montarTempoAteAgendar = journey => {
  const t = journey?.tempo_ate_agendar;
  if (!t || typeof t !== 'object') return null;
  const mediana = num(t.mediana_dias);
  const medianaAntes = num(t.anterior?.mediana_dias);
  const rotulos = journey?.rotulos || [];
  // a linha da média só nos dias em que alguém agendou (null = ninguém:
  // não vira "0 dias")
  const pontos = (Array.isArray(t.serie_media) ? t.serie_media : [])
    .map((v, i) => ({ v: num(v), r: rotulos[i] || '' }))
    .filter(p => p.v !== null);
  return {
    pessoas: num(t.pessoas),
    mediana,
    media: num(t.media_dias),
    medianaAntes,
    mediaAntes: num(t.anterior?.media_dias),
    variacao: variacao(mediana, medianaAntes),
    faixas: (t.faixas || []).map(f => ({
      key: f.key,
      label: f.label || f.key,
      values: [num(f.valor) ?? 0],
    })),
    chegada: (t.chegada || [])
      .map(c => ({
        key: c.key,
        label: c.label || c.key,
        value: num(c.valor) ?? 0,
        color: COR_CHEGADA[c.key] || '#64748b',
      }))
      .filter(c => c.value > 0),
    serieMedia: pontos.map(p => p.v),
    rotulosMedia: pontos.map(p => p.r),
  };
};

// "4 dias", "1 dia", "2,5 dias", "no mesmo dia", "—"
export const formatarDias = v => {
  const x = num(v);
  if (x === null) return '—';
  if (x === 0) return 'no mesmo dia';
  const t = x.toLocaleString('pt-BR', { maximumFractionDigits: 1 });
  return `${t} ${x === 1 ? 'dia' : 'dias'}`;
};

// ── MACROINDICADORES: o segundo cartão da coluna do dinheiro (item 442,
// ele: "ou a gente enquadra melhor, ou adiciona um pouco mais de
// informação"). Só com o que o Financeiro já manda. Tudo em R$ (nó cifrao).

// custo por lead de cada anúncio (channels[].cpl), Google × Meta; a média
// (summary.cpl_ads) vira o traço de referência das barras
export const custoPorLeadCanal = cost => {
  const linhas = (cost?.channels || [])
    .filter(c => ['google', 'meta'].includes(c.key) && num(c.cpl) !== null)
    .map(c => ({
      key: c.key,
      label: c.key === 'google' ? 'Google' : 'Meta',
      values: [num(c.cpl)],
      hint: `${formatarDinheiro(c.spend)} ÷ ${num(c.leads) ?? 0} leads`,
    }));
  if (!linhas.length) return null;
  return { linhas, media: num(cost?.summary?.cpl_ads) };
};

// investido × faturado no período e o retorno (faturado ÷ investido)
export const retornoDoGasto = cost => {
  const investido = num(cost?.spend?.total);
  const faturado = num(cost?.summary?.revenue);
  if (investido === null || faturado === null) return null;
  if (!investido && !faturado) return null;
  return {
    investido,
    faturado,
    retorno: num(cost?.summary?.roas_total),
    barras: [
      {
        key: 'investido',
        label: 'Investido',
        values: [investido],
        hint: 'Google + Meta + WhatsApp + IA no período.',
      },
      {
        key: 'faturado',
        label: 'Faturado',
        values: [faturado],
        hint: 'Receita das cirurgias do período, sem parceiros (a mesma do Financeiro).',
      },
    ],
  };
};

// "3,2×"
export const formatarVezes = v => {
  const x = num(v);
  if (x === null) return '—';
  return `${x.toLocaleString('pt-BR', {
    minimumFractionDigits: 1,
    maximumFractionDigits: 1,
  })}×`;
};
