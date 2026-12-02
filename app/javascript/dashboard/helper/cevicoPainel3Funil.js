// 🧊 item 438 (30/11) — MEU PAINEL 3: as contas dos três blocos da jornada e
// dos macroindicadores. Tudo puro (sem Vue, sem API): a tela só desenha.
// 📊 retorno dele de 30/11 ("o mínimo do mínimo de texto… gráficos"): as
// peças dos gráficos (anéis, barras agora × antes, fatias do gasto, linhas
// por etapa) também saem daqui, prontas para os componentes do kit.
//
// Os números vêm de Crm::JourneyService (GET crm/home/journey): cada etapa e
// cada desvio traz o total do período (`valor`), o da base de comparação
// (`anterior`), as duas séries e a fórmula. As taxas aqui dividem os TOTAIS
// DO PERÍODO quando o servidor não manda o `funil` (item 451: com ele, as
// taxas vêm prontas e seguem as mesmas pessoas).
// Os custos vêm de Crm::AcquisitionCostService (GET crm/acquisition_cost).

// 🔗 item 451 (02/12, ele: "os números não fazem sentido… não fecham entre
// si"; "subiu X% / caiu X%… isso não me interessa", quer a CONVERSÃO de uma
// etapa para a outra): cada bloco passa a ler o `funil` que o servidor monta
// (crm/home/journey → funil.contato / agenda / cirurgia / atividade), com os
// números e as taxas que fecham entre si. O bloco da cirurgia segue a TURMA
// (as consultas realizadas do período e o que aconteceu com ELAS depois); a
// atividade do período fica numa faixa à parte, fora da conversão. Sem o
// `funil` (servidor antigo em cache) tudo cai nas etapas de sempre.

export const NOTA_TAXA =
  'Conta do período: divide os totais do período, não segue as mesmas pessoas. Por isso pode passar de 100%.';

// pílula de conversão de um quadrinho: `taxa` = chave em funil.<grupo>.taxas;
// `de` = o quadrinho que serve de base quando não há funil (soFunil: sem conta
// de reserva, a pílula some)
const pil = (taxaKey, texto, de, soFunil = false) => ({
  taxa: taxaKey,
  texto,
  de,
  soFunil,
});

// ── os três blocos (pedido dele: "três grandes telas para cobrir a jornada")
// etapas: 4 quadrinhos numerados (`campo` = o número em funil.<grupo>;
// `reserva` = etapas antigas quando a chave nova não vier); conversoes: as
// linhas do cartão azul; principal: a taxa grande do cartão; grupo: a parte
// do funil que o bloco lê
export const BLOCOS_P3 = [
  {
    key: 'aquisicao',
    de: 'Contato',
    para: 'Agendamento',
    grupo: 'contato',
    etapas: [
      {
        chave: 'chegaram',
        rotulo: 'Chegaram',
        campo: 'chegaram',
        medida: 'contatos novos',
      },
      {
        chave: 'orcamento',
        rotulo: 'Orçamentos',
        campo: 'orcamento',
        pilulas: [pil('orcamento_por_contato', 'dos contatos', 'chegaram')],
      },
      {
        chave: 'conversaram',
        rotulo: 'Conversas',
        campo: 'conversaram',
        medida: 'no período',
      },
      {
        chave: 'agendaram',
        rotulo: 'Agendaram',
        campo: 'agendaram',
        pilulas: [
          pil('agendamento_por_orcamento', 'dos orçamentos', 'orcamento'),
          pil('agendamento_por_contato', 'dos contatos', 'chegaram'),
        ],
      },
    ],
    principal: {
      taxa: 'agendamento_por_contato',
      de: 'chegaram',
      para: 'agendaram',
      frase: 'de quem chegou, agendou',
    },
    conversoes: [
      {
        taxa: 'orcamento_por_contato',
        de: 'chegaram',
        para: 'orcamento',
        rotulo: 'Contato → orçamento',
      },
      {
        taxa: 'agendamento_por_orcamento',
        de: 'orcamento',
        para: 'agendaram',
        rotulo: 'Orçamento → agendou',
      },
    ],
    // item 457 (02/12): "dos orçamentos" = agendaram ÷ orçamentos do período
    nota: 'Contatos, orçamentos e conversas são totais do período. "Dos orçamentos" = agendaram ÷ orçamentos enviados no período.',
  },
  // 🩺 item 442 / 449: só a AVALIAÇÃO (primeira consulta), pela DATA DA
  // CONSULTA no período. item 451: todas as taxas sobre as avaliações (ou
  // sobre quem confirmou): nunca passam de 100%
  {
    key: 'agendamento',
    de: 'Agendamento',
    para: 'Consulta realizada',
    grupo: 'agenda',
    etapas: [
      {
        chave: 'avaliacoes_av',
        rotulo: 'Avaliações',
        campo: 'avaliacoes',
        medida: 'na agenda',
      },
      {
        chave: 'confirmaram_av',
        rotulo: 'Confirmaram',
        campo: 'confirmaram',
        // não é degrau: nem todo mundo que veio confirmou
        lateral: true,
        pilulas: [pil('confirmacao', 'das avaliações', 'avaliacoes_av')],
      },
      {
        chave: 'compareceram_av',
        rotulo: 'Compareceram',
        campo: 'compareceram',
        pilulas: [
          pil('comparecimento_agendados', 'das avaliações', 'avaliacoes_av'),
          pil('comparecimento_confirmados', 'dos confirmados', null, true),
        ],
      },
      // fora do caminho (não é degrau do funil) e cair é bom
      {
        chave: 'faltaram_av',
        rotulo: 'Faltaram',
        campo: 'faltaram',
        desvio: true,
        pilulas: [
          pil('falta_agendados', 'das avaliações', 'avaliacoes_av'),
          pil('falta_confirmados', 'dos confirmados', null, true),
        ],
      },
    ],
    principal: {
      taxa: 'comparecimento_agendados',
      avaliacoes: true,
      de: 'total',
      para: 'compareceram',
      frase: 'das avaliações, vieram',
      linha: 'compareceram_av',
    },
    conversoes: [
      {
        taxa: 'confirmacao',
        avaliacoes: true,
        de: 'total',
        para: 'confirmaram',
        rotulo: 'Confirmaram',
      },
      {
        taxa: 'falta_agendados',
        avaliacoes: true,
        de: 'total',
        para: 'faltaram',
        rotulo: 'Faltaram',
      },
    ],
    nota: 'Seguem as avaliações com data no período: confirmação, comparecimento e falta sobre as avaliações; "dos confirmados" sobre quem confirmou. Nunca passam de 100%.',
  },
  // 🔗 item 451: a TURMA. 1 = as mesmas consultas do quadro 3 de cima; 2 a 4
  // = o que aconteceu com essas pessoas do dia da consulta em diante (pode
  // ser depois do fim do período). Sempre aninhado: operaram ⊂ fecharam ⊂
  // indicação ⊂ consultas
  {
    key: 'cirurgia',
    de: 'Consulta',
    para: 'Cirurgia realizada',
    grupo: 'cirurgia',
    etapas: [
      {
        chave: 'consultas_tm',
        rotulo: 'Consultas realizadas',
        campo: 'consultas',
        reserva: ['compareceram_av', 'compareceram'],
      },
      {
        chave: 'indicacao_tm',
        rotulo: 'Indicação',
        campo: 'indicacao',
        reserva: ['indicacoes'],
        pilulas: [
          pil('indicacao_por_consulta', 'das consultas', 'consultas_tm'),
        ],
      },
      {
        chave: 'fecharam_tm',
        rotulo: 'Fecharam',
        campo: 'fecharam',
        reserva: ['fecharam'],
        pilulas: [
          pil('fechamento_por_indicacao', 'das indicações', 'indicacao_tm'),
          pil('fechamento_por_consulta', 'das consultas', 'consultas_tm'),
        ],
      },
      {
        chave: 'operaram_tm',
        rotulo: 'Operaram',
        campo: 'operaram',
        reserva: ['operaram'],
        pilulas: [
          pil('cirurgia_por_fechamento', 'dos que fecharam', 'fecharam_tm'),
        ],
      },
    ],
    principal: {
      de: 'consultas_tm',
      para: 'operaram_tm',
      frase: 'das consultas, operaram',
    },
    conversoes: [
      {
        taxa: 'indicacao_por_consulta',
        de: 'consultas_tm',
        para: 'indicacao_tm',
        rotulo: 'Consulta → indicação',
      },
      {
        taxa: 'fechamento_por_indicacao',
        de: 'indicacao_tm',
        para: 'fecharam_tm',
        rotulo: 'Indicação → fechou',
      },
      {
        taxa: 'cirurgia_por_fechamento',
        de: 'fecharam_tm',
        para: 'operaram_tm',
        rotulo: 'Fechou → operou',
      },
    ],
    // ele: "quantas cirurgias aconteceram no dia/período, sem misturar com a
    // conversão": qualquer turma, fora da conta do cartão
    atividade: [
      {
        chave: 'cirurgias',
        rotulo: 'Cirurgias realizadas',
        reserva: 'operaram',
      },
      { chave: 'cirurgias_marcadas', rotulo: 'Cirurgias marcadas' },
      {
        chave: 'indicacoes',
        rotulo: 'Indicações dadas',
        reserva: 'indicacoes',
      },
    ],
    nota: 'Segue a turma: as consultas realizadas no período e o que aconteceu com essas mesmas pessoas depois (indicação, fechamento, cirurgia), mesmo depois do fim do período. "Aconteceu no período" conta a atividade de qualquer turma e fica fora da conversão.',
  },
];

// ── macroindicadores: o resumo para bater o olho. item 451: os mesmos
// números dos blocos (sem conta paralela); `linhas` = os chips do gráfico
export const MACRO_P3 = [
  {
    key: 'contato',
    titulo: 'Do contato à consulta marcada',
    bloco: 'aquisicao',
    linhas: [
      { chave: 'chegaram', rotulo: 'Leads' },
      { chave: 'orcamento', rotulo: 'Orçamentos' },
      { chave: 'agendaram', rotulo: 'Agendaram' },
    ],
    padrao: 'agendaram',
    custos: 'gasto',
  },
  {
    key: 'cirurgia',
    titulo: 'Da consulta à cirurgia',
    bloco: 'cirurgia',
    linhas: [
      { chave: 'consultas_tm', rotulo: 'Consultas' },
      { chave: 'indicacao_tm', rotulo: 'Indicação' },
      { chave: 'fecharam_tm', rotulo: 'Fecharam' },
      { chave: 'cirurgias', rotulo: 'Cirurgias no período' },
    ],
    padrao: 'cirurgias',
    custos: 'porEtapa',
  },
];

// número de verdade ou null (null, undefined, texto e NaN viram null)
const num = v => {
  if (v === null || v === undefined || v === '') return null;
  const x = Number(v);
  return Number.isFinite(x) ? x : null;
};

// item 442: as etapas só da avaliação vêm à parte (etapas_avaliacao), para
// a Jornada do painel clássico não desenhá-las; item 451: as da turma da
// cirurgia também (etapas_turma)
export const etapaPorChave = (journey, key) =>
  [
    ...(journey?.etapas || []),
    ...(journey?.etapas_avaliacao || []),
    ...(journey?.etapas_turma || []),
  ].find(e => e?.key === key) || null;

export const desvio = (journey, key) =>
  (journey?.desvios || []).find(e => e?.key === key) || null;

// para ÷ de, em %; null quando a base é zero ou falta um dos dois
export const taxa = (de, para) => {
  const a = num(de);
  const b = num(para);
  if (a === null || b === null || a <= 0) return null;
  return (b / a) * 100;
};

// 🔗 item 451: uma parte do funil que fecha, agora e antes
// ({ agora, antes | null }), ou null quando o servidor não mandou o `funil`
export const funilDo = (journey, grupo) => {
  const f = journey?.funil;
  const agora = f && typeof f === 'object' ? f[grupo] : null;
  if (!agora || typeof agora !== 'object') return null;
  const ant = f.anterior && typeof f.anterior === 'object' ? f.anterior : null;
  const antes =
    ant?.[grupo] && typeof ant[grupo] === 'object' ? ant[grupo] : null;
  return { agora, antes };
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
  pilulas: [],
  desvio: !!cfg.desvio,
  bomQuandoSobe: !cfg.partes && !cfg.desvio,
  ausente: true,
});

// a etapa da jornada de um quadrinho: a chave dele ou, sem ela, a primeira
// das reservas (etapas antigas) que vier
const etapaDoTile = (journey, cfg) =>
  etapaPorChave(journey, cfg.chave) ||
  (cfg.reserva || []).map(k => etapaPorChave(journey, k)).find(Boolean) ||
  null;

const montarTile = (journey, cfg, n, grupo) => {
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
      pilulas: [],
      desvio: !!cfg.desvio,
      bomQuandoSobe: false,
      ausente: false,
    };
  }
  const e = etapaDoTile(journey, cfg);
  // item 451: o número que fecha vem do funil; a linha por dia, da etapa
  const f = grupo && cfg.campo ? funilDo(journey, grupo) : null;
  const doFunil = !!f && num(f.agora[cfg.campo]) !== null;
  if (!e && !doFunil) return tileAusente(cfg, n);
  const valor = doFunil ? num(f.agora[cfg.campo]) : num(e.valor);
  const antesFunil = doFunil && f.antes ? num(f.antes[cfg.campo]) : null;
  const anterior = antesFunil ?? num(e?.anterior);
  return {
    n,
    chave: cfg.chave,
    rotulo: cfg.rotulo,
    medida: cfg.medida || e?.medida || '',
    formula: e?.formula || cfg.formula || '',
    valor,
    anterior,
    variacao: variacao(valor, anterior),
    serie: Array.isArray(e?.serie) ? e.serie : [],
    serieAnterior: Array.isArray(e?.serie_anterior) ? e.serie_anterior : null,
    contexto: Array.isArray(e?.contexto) ? e.contexto : [],
    partes: null,
    pilulas: [],
    // item 442: Faltaram fica fora do caminho e cair é bom nele
    desvio: !!cfg.desvio,
    lateral: !!cfg.lateral,
    bomQuandoSobe: !cfg.desvio,
    ausente: false,
  };
};

// uma taxa entre duas etapas (lidas da jornada), agora e antes. Com
// `avaliacoes: true` (item 442) os dois lados saem do resumo das avaliações
// (`de` pode ser uma lista: soma). É a conta de reserva (sem o funil)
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

// 🔗 item 451: a conversão de um bloco. Com o funil: a taxa pronta do
// servidor (`taxa`) ou a conta entre os dois números dele (`campo` dos
// quadrinhos). Sem o funil: o resumo das avaliações (bloco 2) ou os números
// dos próprios quadrinhos
const conversaoDoBloco = (journey, bloco, tiles, cfg) => {
  const f = funilDo(journey, bloco.grupo);
  const campo = k => bloco.etapas.find(e => e.chave === k)?.campo;
  const tileDe = k => tiles.find(t => t.chave === k && !t.ausente) || null;
  let atual = null;
  let anterior = null;
  if (f && cfg.taxa) {
    atual = num(f.agora.taxas?.[cfg.taxa]);
    anterior = f.antes ? num(f.antes.taxas?.[cfg.taxa]) : null;
  } else if (f && campo(cfg.de) && campo(cfg.para)) {
    atual = taxa(f.agora[campo(cfg.de)], f.agora[campo(cfg.para)]);
    anterior = f.antes
      ? taxa(f.antes[campo(cfg.de)], f.antes[campo(cfg.para)])
      : null;
  } else if (cfg.avaliacoes) {
    return conversao(journey, cfg);
  } else {
    const de = tileDe(cfg.de);
    const para = tileDe(cfg.para);
    atual = taxa(de?.valor, para?.valor);
    anterior = taxa(de?.anterior, para?.anterior);
  }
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

// 🔗 item 451: as pílulas de conversão de um quadrinho (no lugar do
// "subiu/caiu X%"), até duas: "61% dos contatos". Sem o funil, a conta sai
// dos quadrinhos do bloco (as `soFunil` somem, e também a conta que passa de
// 100%: totais do período de turmas diferentes não são conversão); sem base,
// a pílula some
export const pilulasDoTile = (journey, bloco, tiles, cfg) => {
  const f = funilDo(journey, bloco.grupo);
  const eu = tiles.find(t => t.chave === cfg.chave);
  return (cfg.pilulas || [])
    .map(p => {
      let v = null;
      if (f) v = num(f.agora.taxas?.[p.taxa]);
      else if (!p.soFunil) {
        const base = tiles.find(t => t.chave === p.de && !t.ausente);
        v = eu && !eu.ausente ? taxa(base?.valor, eu.valor) : null;
        if (v !== null && v > 100) v = null;
      }
      if (v === null) return null;
      return {
        chave: p.taxa,
        valor: v,
        texto: `${formatarTaxa(v)} ${p.texto}`,
      };
    })
    .filter(Boolean)
    .slice(0, 2);
};

// 🔗 item 451: "Aconteceu no período" (atividade de qualquer turma, fora da
// conversão): funil.atividade ou, sem ele, a etapa antiga de reserva
export const montarAtividade = (journey, lista) =>
  (lista || [])
    .map(cfg => {
      const a = journey?.funil?.atividade?.[cfg.chave];
      const e = !a && cfg.reserva ? etapaPorChave(journey, cfg.reserva) : null;
      const fonte = a && typeof a === 'object' ? a : e;
      if (!fonte || num(fonte.valor) === null) return null;
      return {
        chave: cfg.chave,
        rotulo: cfg.rotulo,
        medida: '',
        formula: fonte.formula || '',
        valor: num(fonte.valor),
        anterior: num(fonte.anterior),
        serie: Array.isArray(fonte.serie) ? fonte.serie : [],
        serieAnterior: Array.isArray(fonte.serie_anterior)
          ? fonte.serie_anterior
          : null,
        contexto: [],
        bomQuandoSobe: true,
      };
    })
    .filter(Boolean);

// 📈 retorno dele de 30/11 ("gráfico de linha, entender melhor ali as
// nuances"): as linhas que a gaveta do bloco pode desenhar, agora × antes,
// uma por etapa com série (os desvios entram: cair é bom neles)
const linhasDoBloco = itens =>
  itens
    .filter(t => !t.ausente && t.serie.length)
    .map(t => ({
      chave: t.chave,
      rotulo: t.rotulo,
      medida: t.medida,
      valor: t.valor,
      anterior: t.anterior,
      serie: t.serie,
      serieAnterior: t.serieAnterior,
      bomQuandoSobe: t.bomQuandoSobe,
    }));

// tudo o que um bloco desenha
export const montarBloco = (journey, bloco) => {
  const tiles = bloco.etapas.map((cfg, i) =>
    montarTile(journey, cfg, i + 1, bloco.grupo)
  );
  tiles.forEach((t, i) => {
    t.pilulas = t.ausente
      ? []
      : pilulasDoTile(journey, bloco, tiles, bloco.etapas[i]);
  });
  const atividade = montarAtividade(journey, bloco.atividade);
  const linhas = linhasDoBloco([...tiles, ...atividade]);
  // a linha que abre: a etapa final da taxa grande (ex.: Agendaram)
  const final = linhas.find(
    l => l.chave === (bloco.principal.linha || bloco.principal.para)
  );
  return {
    key: bloco.key,
    de: bloco.de,
    para: bloco.para,
    nota: bloco.nota || NOTA_TAXA,
    // o servidor mandou o funil que fecha (senão: contas de reserva)
    fecha: !!funilDo(journey, bloco.grupo),
    tiles,
    atividade,
    principal: conversaoDoBloco(journey, bloco, tiles, bloco.principal),
    passos: bloco.conversoes.map(c =>
      conversaoDoBloco(journey, bloco, tiles, c)
    ),
    // o funil do detalhe: só os degraus (desvios e laterais ficam fora)
    funil: tiles
      .filter(t => !t.partes && !t.desvio && !t.lateral && !t.ausente)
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

// as linhas dos macroindicadores. 🔗 item 451 (ele: barra horizontal "eu
// odeio… só ocupa espaço"): cada painel vira UM gráfico de linha com chips
// para ele escolher o indicador (`linhas`), o total do escolhido e os anéis
// de conversão entre as etapas (`aneis`). Tudo sai do bloco correspondente:
// os números são os mesmos dos blocos de cima
export const montarMacro = journey =>
  MACRO_P3.map(m => {
    const cfgBloco = BLOCOS_P3.find(b => b.key === m.bloco);
    const bloco = montarBloco(journey, cfgBloco);
    const itens = [...bloco.tiles, ...bloco.atividade];
    const linhas = m.linhas.map(l => {
      const t = itens.find(x => x.chave === l.chave && !x.ausente);
      return {
        chave: l.chave,
        rotulo: l.rotulo,
        medida: t?.medida || '',
        valor: t ? t.valor : null,
        anterior: t ? t.anterior : null,
        formula: t?.formula || '',
        ausente: !t,
        serie: t?.serie || [],
        serieAnterior: t?.serieAnterior || null,
        contexto: t?.contexto || [],
        bomQuandoSobe: t ? t.bomQuandoSobe !== false : true,
      };
    });
    const comSerie = linhas.filter(l => !l.ausente && l.serie.length);
    const padrao =
      comSerie.find(l => l.chave === m.padrao) ||
      comSerie[comSerie.length - 1] ||
      null;
    return {
      key: m.key,
      titulo: m.titulo,
      nota: bloco.nota,
      custos: m.custos,
      principal: bloco.principal,
      linhas,
      linhaPadrao: padrao?.chave || null,
      aneis: bloco.passos.map(p => ({
        chave: `${p.de}-${p.para}`,
        rotulo: p.rotulo,
        atual: p.atual,
        anterior: p.anterior,
      })),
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

// os anéis da gaveta do bloco: a taxa grande e os passos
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

// as faixas de nota da satisfação (P3Colunas, uma série; item 451: colunas
// em pé no lugar das barras deitadas)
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
  // item 451: o mesmo Agendaram do bloco de cima (o do funil, quando vier)
  const agendaram =
    num(journey?.funil?.contato?.agendaram) ??
    num(etapaPorChave(journey, 'agendaram')?.valor);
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
        valor: fonteCevico ? dividir(s.total, agendaram) : null,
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
// Cada quadrinho abre no MESMO molde da gaveta do bloco: colunas agora ×
// antes (ele e as etapas ligadas; item 451: em pé, nada de barra deitada),
// anéis com as taxas ligadas a ele e a linha dia a dia com pílulas.
// 🔗 item 451: as taxas leem o `funil` quando ele vem (as mesmas do cartão e
// das pílulas); sem ele, a conta de reserva de sempre.

// rótulo curto de etapas e desvios que não estão no bloco aberto
const ROTULO_CURTO = {
  chegaram: 'Chegaram',
  conversaram: 'Conversas',
  orcamento: 'Orçamentos',
  agendaram: 'Agendaram',
  confirmaram: 'Confirmaram',
  compareceram: 'Compareceram',
  indicacoes: 'Indicações dadas',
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
  consultas_tm: 'Consultas',
  indicacao_tm: 'Indicação',
  fecharam_tm: 'Fecharam',
  operaram_tm: 'Operaram',
  sem_indicacao_tm: 'Sem indicação',
};

// uma taxa da gaveta: para ÷ de (de pode ser uma lista: soma) ou a turma do
// orçamento (segue as mesmas pessoas). rótulo de até 4 palavras.
// `funil: [grupo, taxa]` (item 451) = a taxa pronta do servidor, quando vem;
// `soFunil` = sem o funil, o anel não aparece
const tx = (de, para, rotulo, extra = {}) => ({ de, para, rotulo, ...extra });
const TURMA = {
  turma: 'orcamento_consulta',
  funil: ['contato', 'agendamento_por_orcamento'],
  // item 457 (02/12): a mesma conta dos quadros (agendaram ÷ orçamentos)
  rotulo: 'Orçamento → agendou',
  dica: 'Agendaram ÷ orçamentos enviados no período (a mesma conta dos quadros).',
};
const CONTATO_ORCAMENTO = tx('chegaram', 'orcamento', 'Contato → orçamento', {
  funil: ['contato', 'orcamento_por_contato'],
});
const CONTATO_AGENDOU = tx('chegaram', 'agendaram', 'Contato → agendou', {
  funil: ['contato', 'agendamento_por_contato'],
});
// item 442: as taxas da AVALIAÇÃO (saem de `avaliacoes`, nunca passam de 100%)
const txAv = (de, para, rotulo, dica, funil) => ({
  avaliacoes: true,
  de,
  para,
  rotulo,
  dica,
  funil,
});
const CONFIRMACAO = txAv(
  'total',
  'confirmaram',
  'Confirmação',
  'Confirmaram ÷ avaliações com data no período.',
  ['agenda', 'confirmacao']
);
// item 451: comparecimento e falta sobre as AVALIAÇÕES (os números das
// pílulas e do cartão), não mais sobre quem veio + quem faltou
const COMPARECIMENTO = txAv(
  'total',
  'compareceram',
  'Comparecimento',
  'Vieram ÷ avaliações com data no período.',
  ['agenda', 'comparecimento_agendados']
);
const FALTA = txAv(
  'total',
  'faltaram',
  'Falta',
  'Faltaram ÷ avaliações com data no período.',
  ['agenda', 'falta_agendados']
);
const CONFIRMADOS_VIERAM = {
  soFunil: true,
  funil: ['agenda', 'comparecimento_confirmados'],
  rotulo: 'Confirmados que vieram',
  dica: 'Dos que confirmaram, quantos vieram.',
};
// a turma da cirurgia (item 451): sempre as mesmas pessoas
const txTm = (de, para, rotulo, taxaKey, dica) =>
  tx(de, para, rotulo, { funil: ['cirurgia', taxaKey], dica });
const CONSULTA_INDICACAO = txTm(
  'consultas_tm',
  'indicacao_tm',
  'Consulta → indicação',
  'indicacao_por_consulta',
  'Das consultas realizadas no período, quantas tiveram indicação de cirurgia (até hoje).'
);
const INDICACAO_FECHOU = txTm(
  'indicacao_tm',
  'fecharam_tm',
  'Indicação → fechou',
  'fechamento_por_indicacao',
  'Das indicações dessa turma, quantas fecharam a cirurgia (até hoje).'
);
const CONSULTA_FECHOU = txTm(
  'consultas_tm',
  'fecharam_tm',
  'Consulta → fechou',
  'fechamento_por_consulta',
  'Das consultas realizadas no período, quantas fecharam a cirurgia (até hoje).'
);
const FECHOU_OPEROU = txTm(
  'fecharam_tm',
  'operaram_tm',
  'Fechou → operou',
  'cirurgia_por_fechamento',
  'Dos que fecharam, quantos já operaram.'
);
const CONSULTA_OPEROU = tx(
  'consultas_tm',
  'operaram_tm',
  'Consulta → cirurgia',
  { dica: 'Das consultas realizadas no período, quantas já operaram.' }
);
// Agendaram também abre o "Tempo até agendar" (ele: "o tempo médio que leva
// para a pessoa agendar com a gente desde que ela chega a primeira vez")
const GAVETA_AGENDARAM = {
  ligadas: ['chegaram', 'orcamento', 'marcadas'],
  taxas: [CONTATO_AGENDOU, TURMA, CONTATO_ORCAMENTO],
  tempo: true,
};

// bloco → quadrinho → { ligadas: [chaves], taxas: [...] }
export const GAVETA_P3 = {
  aquisicao: {
    chegaram: {
      ligadas: ['orcamento', 'conversaram', 'agendaram'],
      taxas: [CONTATO_ORCAMENTO, CONTATO_AGENDOU],
    },
    orcamento: {
      ligadas: ['chegaram', 'agendaram'],
      taxas: [CONTATO_ORCAMENTO, TURMA],
    },
    // item 451: conversas é o total de conversas (passa do número de
    // contatos): os anéis ficam com as conversões do bloco
    conversaram: {
      ligadas: ['chegaram', 'orcamento', 'agendaram'],
      taxas: [CONTATO_ORCAMENTO, CONTATO_AGENDOU],
    },
    agendaram: GAVETA_AGENDARAM,
  },
  agendamento: {
    avaliacoes_av: {
      ligadas: ['agendaram', 'confirmaram_av', 'compareceram_av'],
      taxas: [CONFIRMACAO, COMPARECIMENTO, FALTA],
    },
    confirmaram_av: {
      ligadas: ['avaliacoes_av', 'compareceram_av'],
      taxas: [CONFIRMACAO, CONFIRMADOS_VIERAM, COMPARECIMENTO],
    },
    compareceram_av: {
      ligadas: [
        'avaliacoes_av',
        'confirmaram_av',
        'faltaram_av',
        'sem_registro',
      ],
      taxas: [COMPARECIMENTO, CONFIRMADOS_VIERAM, CONFIRMACAO],
    },
    faltaram_av: {
      ligadas: ['avaliacoes_av', 'compareceram_av', 'sem_registro'],
      taxas: [FALTA, COMPARECIMENTO, CONFIRMACAO],
    },
  },
  cirurgia: {
    consultas_tm: {
      ligadas: ['indicacao_tm', 'fecharam_tm', 'operaram_tm'],
      taxas: [CONSULTA_INDICACAO, CONSULTA_FECHOU, CONSULTA_OPEROU],
    },
    indicacao_tm: {
      ligadas: ['consultas_tm', 'fecharam_tm', 'indicacoes'],
      taxas: [CONSULTA_INDICACAO, INDICACAO_FECHOU],
    },
    fecharam_tm: {
      ligadas: ['indicacao_tm', 'operaram_tm'],
      taxas: [INDICACAO_FECHOU, CONSULTA_FECHOU, FECHOU_OPEROU],
    },
    operaram_tm: {
      ligadas: ['fecharam_tm', 'consultas_tm', 'operaram'],
      taxas: [FECHOU_OPEROU, CONSULTA_OPEROU],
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
// resumo, cai nas etapas da avaliação (item 449: avaliacoes_av = o total)
const AV_ETAPA = {
  total: 'avaliacoes_av',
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

const chaveDoAnel = t => {
  if (t.turma) return 'turma-orcamento';
  if (t.soFunil) return `funil-${t.funil[1]}`;
  if (t.avaliacoes) return `av-${t.para}`;
  return `${[].concat(t.de).join('+')}-${t.para}`;
};

// um anel da gaveta (null = só existe com o funil e ele não veio)
const anelDaGaveta = (journey, t) => {
  const chave = chaveDoAnel(t);
  const f = t.funil ? funilDo(journey, t.funil[0]) : null;
  let atual = null;
  let anterior = null;
  let dica = t.dica || NOTA_TAXA;
  if (f) {
    atual = num(f.agora.taxas?.[t.funil[1]]);
    anterior = f.antes ? num(f.antes.taxas?.[t.funil[1]]) : null;
    if (!t.dica) dica = '';
  } else if (t.soFunil) {
    return null;
  } else if (t.avaliacoes) {
    const de = valoresAvaliacao(journey, t.de);
    const para = valoresAvaliacao(journey, t.para);
    atual = taxa(de.valor, para.valor);
    anterior = taxa(de.anterior, para.anterior);
  } else if (t.turma) {
    const turma = journey?.[t.turma] || {};
    atual = num(turma.agora?.taxa);
    anterior = num(turma.antes?.taxa);
  } else {
    const de = valoresDe(journey, t.de);
    const para = valoresDe(journey, t.para);
    atual = taxa(de.valor, para.valor);
    anterior = taxa(de.anterior, para.anterior);
  }
  return {
    chave,
    rotulo: t.rotulo,
    atual,
    anterior,
    variacao: variacaoPontos(atual, anterior),
    dica,
  };
};

// peças que saem do resumo das avaliações (colunas; sem linha por dia)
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
  // item 451: o funil também traz o sem registro (agenda.sem_registro)
  const f = funilDo(journey, 'agenda');
  if (k === 'sem_registro' && f && num(f.agora.sem_registro) !== null) {
    return {
      chave: k,
      rotulo: ROTULO_CURTO[k],
      medida: 'consultas',
      formula: cfg.formula,
      valor: num(f.agora.sem_registro),
      anterior: f.antes ? num(f.antes.sem_registro) : null,
      serie: [],
      serieAnterior: null,
      contexto: [],
      bomQuandoSobe: cfg.bom,
    };
  }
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

// colunas agora × antes (P3Colunas, duas séries): uma por etapa
export const colunasAgoraAntes = pecas =>
  (pecas || []).map(p => ({
    key: p.chave,
    label: p.rotulo,
    values: [num(p.valor), num(p.anterior)],
    hint: p.formula || '',
  }));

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

  // as peças: o quadrinho (ou as suas partes) e as etapas ligadas. Um
  // quadrinho do próprio bloco entra com o número que ele mostra (o do funil)
  const pecaDaJornada = k => {
    if (PECAS_AVALIACAO[k]) return pecaDaAvaliacao(journey, k);
    const doBloco = bloco.tiles.find(t => t.chave === k && !t.ausente);
    if (doBloco) {
      return {
        chave: k,
        rotulo: doBloco.rotulo,
        medida: doBloco.medida,
        formula: doBloco.formula,
        valor: doBloco.valor,
        anterior: doBloco.anterior,
        serie: doBloco.serie,
        serieAnterior: doBloco.serieAnterior,
        contexto: doBloco.contexto,
        bomQuandoSobe: doBloco.bomQuandoSobe,
      };
    }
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

  // colunas: as partes (quando o quadrinho é uma soma) ou ele mesmo, e as ligadas
  const nasColunas = [...(tile.partes ? partes : [doTile]), ...ligadas].filter(
    Boolean
  );
  // pílulas da linha: ele primeiro (a soma), depois partes e ligadas
  const nasLinhas = [doTile, ...partes, ...ligadas].filter(
    p => p && p.serie.length
  );

  return {
    colunas: colunasAgoraAntes(nasColunas),
    aneis: cfg.taxas.map(t => anelDaGaveta(journey, t)).filter(Boolean),
    linhas: nasLinhas,
    linhaPadrao: nasLinhas[0]?.chave || null,
    // eslint-disable-next-line no-use-before-define
    tempo: cfg.tempo ? montarTempoAteAgendar(journey) : null,
  };
};

// 🧭 item 451: o "De onde vieram" da turma da cirurgia. O cevicoOrigem só
// conhece as etapas antigas; aqui vão as chaves novas do crm/acquisition/
// origin (consultas_tm = compareceram_av, as mesmas consultas)
const ETAPA_ORIGEM_P3 = { consultas_tm: 'compareceram_av' };
export const etapaDaOrigem = chave => ETAPA_ORIGEM_P3[chave] || chave;

const txOrigem = (de, para, rotulo) => ({
  chave: `${de}-${para}`,
  rotulo,
  de,
  para,
});
const ORIGEM_TURMA = {
  indicacao: txOrigem(
    'compareceram_av',
    'indicacao_tm',
    'Consulta → indicação'
  ),
  fechou: txOrigem('indicacao_tm', 'fecharam_tm', 'Indicação → fechou'),
  operou: txOrigem('fecharam_tm', 'operaram_tm', 'Fechou → operou'),
  total: txOrigem('compareceram_av', 'operaram_tm', 'Consulta → cirurgia'),
};
const ORIGEM_POR_TILE = {
  consultas_tm: [ORIGEM_TURMA.indicacao, ORIGEM_TURMA.total],
  indicacao_tm: [ORIGEM_TURMA.indicacao, ORIGEM_TURMA.fechou],
  fecharam_tm: [ORIGEM_TURMA.fechou, ORIGEM_TURMA.operou],
  operaram_tm: [ORIGEM_TURMA.operou, ORIGEM_TURMA.total],
};
// as taxas por fonte do bloco da cirurgia (gaveta de um quadrinho, `chave`,
// ou do bloco inteiro, sem chave). null = outro bloco: vale o cevicoOrigem
export const taxasOrigemTurma = (blocoKey, chave = '') => {
  if (blocoKey !== 'cirurgia') return null;
  if (chave) return ORIGEM_POR_TILE[chave] || [];
  const T = ORIGEM_TURMA;
  return [T.total, T.indicacao, T.fechou, T.operou];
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

// custo por lead de cada anúncio (channels[].cpl), Google × Meta, e a média
// (summary.cpl_ads). item 451: quadradinhos com número (nada de barra)
export const custoPorLeadCanal = cost => {
  const itens = (cost?.channels || [])
    .filter(c => ['google', 'meta'].includes(c.key) && num(c.cpl) !== null)
    .map(c => ({
      chave: c.key,
      rotulo: c.key === 'google' ? 'Google' : 'Meta',
      valor: num(c.cpl),
      titulo: `${formatarDinheiro(c.spend)} ÷ ${num(c.leads) ?? 0} leads`,
    }));
  if (!itens.length) return null;
  return { itens, media: num(cost?.summary?.cpl_ads) };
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
