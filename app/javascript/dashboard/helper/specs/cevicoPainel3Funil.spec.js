import {
  BLOCOS_P3,
  MACRO_P3,
  etapaPorChave,
  desvio,
  taxa,
  formatarTaxa,
  formatarDinheiro,
  variacao,
  variacaoPontos,
  somarSeries,
  textoVariacao,
  montarBloco,
  montarMacro,
  custosGasto,
  custosPorEtapa,
  semNumeros,
  arcoAnel,
  arcosDonut,
  clarear,
  aneisDoBloco,
  barrasAgoraAntes,
  fatiasGasto,
  barrasCusto,
  barrasFaixas,
  tetoDoEixo,
  marcasDoEixo,
  GAVETA_P3,
  montarGaveta,
  montarTempoAteAgendar,
  formatarDias,
  custoPorLeadCanal,
  retornoDoGasto,
  formatarVezes,
  NOTA_TAXA,
} from '../cevicoPainel3Funil';

const etapa = (key, valor, anterior, extra = {}) => ({
  key,
  label: key,
  medida: 'pessoas',
  formula: `fórmula de ${key}`,
  serie: [valor],
  serie_anterior: [anterior],
  valor,
  anterior,
  ...extra,
});

const journey = {
  comparacao: { rotulo: 'período anterior' },
  etapas: [
    etapa('chegaram', 200, 100),
    etapa('conversaram', 150, 150),
    etapa('orcamento', 80, 0),
    etapa('agendaram', 40, 20),
    etapa('confirmaram', 30, 10),
    etapa('compareceram', 25, 12),
    etapa('indicacoes', 10, 5),
    etapa('fecharam', 4, 2),
    etapa('operaram', 3, 0),
  ],
  desvios: [
    etapa('faltas', 2, 1, {
      serie: [1, 1],
      serie_anterior: [null, 1],
      contexto: [0, 2],
    }),
    etapa('reagendamentos', 3, 1, {
      serie: [2, 1],
      serie_anterior: [null, 1],
      contexto: [1, 1],
    }),
    etapa('cancelamentos', 1, 0, { serie: [0, 1], serie_anterior: [null, 0] }),
    etapa('marcadas', 35, 30, { bom_quando_sobe: true }),
  ],
  // item 442: só a AVALIAÇÃO, pela data da consulta
  etapas_avaliacao: [
    etapa('avaliacoes_av', 30, 25, { medida: 'consultas' }),
    etapa('confirmaram_av', 18, 10, { medida: 'consultas' }),
    etapa('compareceram_av', 20, 15, { medida: 'consultas' }),
    etapa('faltaram_av', 5, 5, { medida: 'consultas' }),
  ],
  avaliacoes: {
    total: 30,
    confirmaram: 18,
    compareceram: 20,
    faltaram: 5,
    sem_registro: 5,
    anterior: {
      total: 25,
      confirmaram: 10,
      compareceram: 15,
      faltaram: 5,
      sem_registro: 5,
    },
  },
  orcamento_consulta: { agora: { taxa: 30 }, antes: { taxa: 25 } },
};

const fmt = s => s.replace(/\s/g, ' ');

describe('cevicoPainel3Funil', () => {
  it('acha etapa e desvio pela chave, e null quando falta', () => {
    expect(etapaPorChave(journey, 'agendaram').valor).toBe(40);
    expect(etapaPorChave(journey, 'nao_existe')).toBeNull();
    expect(etapaPorChave(null, 'agendaram')).toBeNull();
    expect(desvio(journey, 'faltas').valor).toBe(2);
    expect(desvio({}, 'faltas')).toBeNull();
  });

  it('calcula a taxa e devolve null com base zero ou ausente', () => {
    expect(taxa(200, 40)).toBe(20);
    expect(taxa(0, 40)).toBeNull();
    expect(taxa(null, 4)).toBeNull();
    expect(taxa(10, undefined)).toBeNull();
    expect(taxa(10, 0)).toBe(0);
  });

  it('formata a taxa: inteira acima de 10%, uma casa abaixo, traço sem base', () => {
    expect(formatarTaxa(34.4)).toBe('34%');
    expect(formatarTaxa(4.56)).toBe('4,6%');
    expect(formatarTaxa(0)).toBe('0%');
    expect(formatarTaxa(null)).toBe('—');
    expect(formatarTaxa(undefined)).toBe('—');
    expect(formatarTaxa(1250)).toBe('1.250%');
  });

  it('formata dinheiro com centavos só abaixo de R$ 100', () => {
    expect(fmt(formatarDinheiro(1234.5))).toBe('R$ 1.235');
    expect(fmt(formatarDinheiro(8.4))).toBe('R$ 8,40');
    expect(formatarDinheiro(null)).toBe('—');
  });

  it('dá o sentido da variação e "sem base" quando antes era zero', () => {
    expect(variacao(112, 100)).toEqual({ sentido: 'sobe', pct: 12 });
    expect(variacao(90, 100)).toEqual({ sentido: 'desce', pct: 10 });
    expect(variacao(100, 100)).toEqual({ sentido: 'igual', pct: 0 });
    expect(variacao(1001, 1000)).toEqual({ sentido: 'igual', pct: 0 });
    expect(variacao(5, 0)).toEqual({ sentido: 'sem_base', pct: null });
    expect(variacao(5, null)).toEqual({ sentido: 'sem_base', pct: null });
    expect(variacao(null, 5)).toEqual({ sentido: 'sem_base', pct: null });
  });

  it('dá a variação de taxa em pontos', () => {
    expect(variacaoPontos(25, 20)).toEqual({ sentido: 'sobe', pontos: 5 });
    expect(variacaoPontos(20, 25.25)).toEqual({
      sentido: 'desce',
      pontos: 5.3,
    });
    expect(variacaoPontos(20, 20)).toEqual({ sentido: 'igual', pontos: 0 });
    expect(variacaoPontos(20, null)).toEqual({
      sentido: 'sem_base',
      pontos: null,
    });
  });

  it('escreve a variação com seta e palavra', () => {
    expect(textoVariacao({ sentido: 'sobe', pct: 12 })).toEqual({
      icone: 'i-lucide-arrow-up',
      texto: 'subiu 12%',
      classe: 'p3-var-sobe',
    });
    expect(textoVariacao({ sentido: 'desce', pontos: 2.5 }).texto).toBe(
      'caiu 2,5 pts'
    );
    expect(textoVariacao({ sentido: 'igual', pct: 0 }).texto).toBe(
      'igual a antes'
    );
    expect(textoVariacao({ sentido: 'sem_base', pct: null }).texto).toBe(
      'sem base'
    );
    expect(textoVariacao(null).texto).toBe('sem base');
  });

  it('soma séries balde a balde e mantém o buraco quando todas são vazias', () => {
    expect(
      somarSeries([
        [1, null, 2],
        [1, null],
      ])
    ).toEqual([2, null, 2]);
    expect(somarSeries([])).toEqual([]);
    expect(somarSeries([null, [3]])).toEqual([3]);
  });

  it('tem três blocos de quatro etapas e dois macroindicadores', () => {
    expect(BLOCOS_P3.map(b => b.key)).toEqual([
      'aquisicao',
      'agendamento',
      'cirurgia',
    ]);
    BLOCOS_P3.forEach(b => {
      expect(b.etapas).toHaveLength(4);
      expect(b.conversoes).toHaveLength(2);
    });
    expect(MACRO_P3).toHaveLength(2);
  });

  it('monta o bloco de aquisição com números, variação e taxas', () => {
    const b = montarBloco(journey, BLOCOS_P3[0]);
    expect(b.tiles.map(t => [t.n, t.chave, t.valor])).toEqual([
      [1, 'chegaram', 200],
      [2, 'orcamento', 80],
      [3, 'conversaram', 150],
      [4, 'agendaram', 40],
    ]);
    expect(b.tiles[0].variacao).toEqual({ sentido: 'sobe', pct: 100 });
    expect(b.tiles[1].variacao.sentido).toBe('sem_base');
    expect(b.principal.atual).toBe(20);
    expect(b.principal.anterior).toBe(20);
    expect(b.principal.variacao.sentido).toBe('igual');
    expect(b.passos[0].atual).toBe(40);
    // orçamento antes era zero: o passo orçamento → agendaram não tem base
    expect(b.passos[1].anterior).toBeNull();
    expect(b.passos[1].variacao.sentido).toBe('sem_base');
    expect(b.funil).toHaveLength(4);
    expect(b.vazio).toBe(false);
  });

  it('soma faltas, remarcações e cancelamentos num quadrinho só', () => {
    const blocoComPartes = {
      ...BLOCOS_P3[1],
      etapas: [
        { chave: 'agendaram', rotulo: 'Agendaram' },
        {
          chave: 'desvios_consulta',
          rotulo: 'Faltas e remarcações',
          partes: ['faltas', 'reagendamentos', 'cancelamentos'],
        },
      ],
    };
    const b = montarBloco(journey, blocoComPartes);
    const t = b.tiles[1];
    expect(t.valor).toBe(6);
    expect(t.anterior).toBe(2);
    expect(t.serie).toEqual([3, 3]);
    expect(t.serieAnterior).toEqual([null, 2]);
    expect(t.contexto).toEqual([1, 3]);
    expect(t.bomQuandoSobe).toBe(false);
    expect(t.partes.map(p => [p.chave, p.valor])).toEqual([
      ['faltas', 2],
      ['reagendamentos', 3],
      ['cancelamentos', 1],
    ]);
    // o funil do detalhe deixa os desvios de fora
    expect(b.funil.map(f => f.key)).toEqual(['agendaram']);
  });

  // 🩺 item 442: "consulta realizada é o que importa… a AVALIAÇÃO"
  it('monta o bloco do agendamento só com a avaliação, sem passar de 100%', () => {
    const b = montarBloco(journey, BLOCOS_P3[1]);
    // item 449: o 1º quadro é o volume de avaliações NA AGENDA no período
    expect(b.tiles.map(t => [t.chave, t.rotulo, t.valor])).toEqual([
      ['avaliacoes_av', 'Avaliações', 30],
      ['confirmaram_av', 'Confirmaram', 18],
      ['compareceram_av', 'Compareceram', 20],
      ['faltaram_av', 'Faltaram', 5],
    ]);
    // Faltaram: fora do caminho e cair é bom
    expect(b.tiles[3].bomQuandoSobe).toBe(false);
    expect(b.funil.map(f => f.key)).toEqual([
      'avaliacoes_av',
      'confirmaram_av',
      'compareceram_av',
    ]);
    // comparecimento = 20 ÷ (20 + 5); antes 15 ÷ 20
    expect(b.principal.atual).toBe(80);
    expect(b.principal.anterior).toBe(75);
    expect(b.principal.variacao).toEqual({ sentido: 'sobe', pontos: 5 });
    // confirmação = 18 ÷ 30 avaliações; falta = 5 ÷ 25
    expect(b.passos.map(p => [p.rotulo, p.atual, p.anterior])).toEqual([
      ['Confirmaram', 60, 40],
      ['Faltaram', 20, 25],
    ]);
    expect(b.nota).not.toBe(NOTA_TAXA);
    expect(b.linhaPadrao).toBe('compareceram_av');
  });

  it('sem o resumo das avaliações, usa as etapas e deixa a confirmação sem base', () => {
    const { avaliacoes, ...semResumo } = journey;
    expect(avaliacoes).toBeTruthy();
    const b = montarBloco(semResumo, BLOCOS_P3[1]);
    expect(b.principal.atual).toBe(80);
    expect(b.passos[0].atual).toBeNull();
    expect(b.passos[1].atual).toBe(20);
    const nada = montarBloco({ etapas: journey.etapas }, BLOCOS_P3[1]);
    expect(nada.tiles[1].ausente).toBe(true);
    expect(nada.principal.atual).toBeNull();
  });

  it('não inventa zero quando a etapa não veio', () => {
    const parcial = { etapas: [etapa('compareceram', 10, 5)] };
    const b = montarBloco(parcial, BLOCOS_P3[2]);
    expect(b.tiles[0].valor).toBe(10);
    expect(b.tiles[1].ausente).toBe(true);
    expect(b.tiles[1].valor).toBeNull();
    expect(b.tiles[1].serie).toEqual([]);
    expect(b.principal.atual).toBeNull();
    expect(b.funil.map(f => f.key)).toEqual(['compareceram']);

    const vazio = montarBloco(null, BLOCOS_P3[1]);
    expect(vazio.vazio).toBe(true);
    expect(vazio.tiles[2].ausente).toBe(true);
    expect(vazio.principal.atual).toBeNull();
  });

  it('monta os macroindicadores com agora e antes', () => {
    const [contato, cirurgia] = montarMacro(journey);
    expect(contato.principal.atual).toBe(20);
    expect(contato.linhas.map(l => [l.rotulo, l.valor, l.anterior])).toEqual([
      ['Leads', 200, 100],
      ['Orçamentos', 80, 0],
      ['Agendaram', 40, 20],
    ]);
    expect(cirurgia.principal.atual).toBe(12);
    expect(cirurgia.principal.anterior).toBe(0);
    expect(cirurgia.linhas).toHaveLength(4);
    const semDados = montarMacro({});
    expect(semDados[0].linhas[0].valor).toBeNull();
    expect(semDados[0].principal.atual).toBeNull();
  });

  const cost = {
    spend: {
      google: { configured: true, cost: 1000 },
      meta: { configured: true, spend: 2000, source: 'meta' },
      whatsapp: { brl: 300 },
      ai: { brl: 200 },
      ads: 3000,
      tech: 500,
      total: 3500,
    },
    summary: { cpl_ads: 12.5, cac_total: 1166.67 },
  };

  it('lista o gasto sem contar nada duas vezes', () => {
    const g = custosGasto(cost);
    expect(g.itens.map(i => [i.chave, i.valor])).toEqual([
      ['google', 1000],
      ['meta', 2000],
      ['whatsapp_ia', 500],
    ]);
    expect(g.soma.valor).toBe(3500);
    expect(g.itens.reduce((s, i) => s + i.valor, 0)).toBe(g.soma.valor);
  });

  it('mostra traço no canal que não está ligado e soma WhatsApp + IA sem o tech', () => {
    const g = custosGasto({
      spend: {
        google: { configured: false, cost: 0 },
        meta: { configured: false, spend: 0, source: null },
        whatsapp: { brl: 30 },
        ai: { brl: 20 },
        total: 50,
      },
    });
    expect(g.itens[0].valor).toBeNull();
    expect(g.itens[1].valor).toBeNull();
    expect(g.itens[2].valor).toBe(50);
  });

  it('não monta custos sem os dados do Financeiro', () => {
    expect(custosGasto(null)).toBeNull();
    expect(custosGasto({})).toBeNull();
    expect(custosPorEtapa(undefined, journey)).toBeNull();
  });

  it('calcula quanto custou cada etapa', () => {
    const c = custosPorEtapa(cost, journey);
    expect(c.itens.map(i => [i.chave, i.valor])).toEqual([
      ['por_lead', 12.5],
      ['por_agendamento', 87.5],
      ['por_cirurgia', 1166.67],
    ]);
    expect(c.soma.valor).toBe(3500);
  });

  it('dá traço no custo por agendamento com base zero, sem etapa ou em outra fonte', () => {
    const zero = { etapas: [etapa('agendaram', 0, 0)] };
    expect(custosPorEtapa(cost, zero).itens[1].valor).toBeNull();
    expect(custosPorEtapa(cost, {}).itens[1].valor).toBeNull();
    expect(
      custosPorEtapa(cost, journey, { fonteCevico: false }).itens[1].valor
    ).toBeNull();
    const semResumo = custosPorEtapa({ spend: cost.spend }, journey);
    expect(semResumo.itens[0].valor).toBeNull();
    expect(semResumo.itens[2].valor).toBeNull();
  });

  // 📊 retorno dele de 30/11: as peças dos gráficos
  it('dá ao bloco as linhas por etapa e abre na etapa final da taxa', () => {
    const aq = montarBloco(journey, BLOCOS_P3[0]);
    expect(aq.linhas.map(l => l.chave)).toEqual([
      'chegaram',
      'orcamento',
      'conversaram',
      'agendaram',
    ]);
    expect(aq.linhas[3]).toMatchObject({
      serie: [40],
      serieAnterior: [20],
      bomQuandoSobe: true,
    });
    expect(aq.linhaPadrao).toBe('agendaram');

    const ag = montarBloco(journey, BLOCOS_P3[1]);
    const faltaram = ag.linhas.find(l => l.chave === 'faltaram_av');
    expect(faltaram.serie).toEqual([5]);
    expect(faltaram.bomQuandoSobe).toBe(false);
    expect(ag.linhaPadrao).toBe('compareceram_av');

    // a etapa final não veio: abre na última que tem série
    const parcial = montarBloco(
      { etapas: [etapa('compareceram', 10, 5)] },
      BLOCOS_P3[2]
    );
    expect(parcial.linhaPadrao).toBe('compareceram');
    const vazio = montarBloco(null, BLOCOS_P3[0]);
    expect(vazio.linhas).toEqual([]);
    expect(vazio.linhaPadrao).toBeNull();
  });

  it('diz quando a linha não tem número nenhum', () => {
    expect(semNumeros([], null)).toBe(true);
    expect(semNumeros(undefined, [1])).toBe(true);
    expect(semNumeros([0, 0], [0, null])).toBe(true);
    expect(semNumeros([0, 1], null)).toBe(false);
    expect(semNumeros([0, 0], [2])).toBe(false);
  });

  it('dá aos macroindicadores a linha da etapa final', () => {
    const [contato, cirurgia] = montarMacro(journey);
    expect(contato.final).toEqual({
      chave: 'agendaram',
      rotulo: 'Agendaram',
      serie: [40],
      serieAnterior: [20],
    });
    expect(cirurgia.final.chave).toBe('operaram');
    expect(contato.linhas[0].serie).toEqual([200]);
    expect(montarMacro({})[0].final).toBeNull();
  });

  it('mede o arco do anel e fecha em 100% mesmo acima disso', () => {
    const meio = arcoAnel(50, 10);
    expect(meio.total).toBeCloseTo(62.83, 2);
    expect(meio.cheio).toBeCloseTo(31.42, 1);
    expect(arcoAnel(150, 10).cheio).toBe(arcoAnel(150, 10).total);
    expect(arcoAnel(-5, 10).cheio).toBe(0);
    expect(arcoAnel(null, 10)).toBeNull();
    expect(arcoAnel(50, 0)).toBeNull();
  });

  it('clareia a cor em direção ao branco e deixa passar o que não é hex', () => {
    expect(clarear('#2563eb', 0)).toBe('#2563eb');
    expect(clarear('#2563eb', 1)).toBe('#ffffff');
    expect(clarear('#000000', 0.5)).toBe('#808080');
    expect(clarear('var(--x)', 0.5)).toBe('var(--x)');
  });

  it('desenha as fatias do donut como arcos, com ponto e círculo inteiro', () => {
    const arcos = arcosDonut([3, 1, 0], { tamanho: 120, espessura: 16 });
    expect(arcos).toHaveLength(3);
    expect(arcos[2]).toBeNull();
    // começa às 12 h (um pouco depois, pela ponta redonda)
    expect(arcos[0].d.startsWith('M ')).toBe(true);
    expect(arcos[0].y1).toBeLessThan(60);
    expect(arcos[0].ponto).toBe(false);
    // 75% do círculo: arco longo
    expect(arcos[0].d).toContain(' 0 1 1 ');
    expect(arcos[1].d).toContain(' 0 0 1 ');
    // fatia minúscula vira ponto
    const mini = arcosDonut([500, 1], { tamanho: 120, espessura: 16 });
    expect(mini[1].ponto).toBe(true);
    // uma fatia só: o círculo inteiro, em dois meios arcos
    const so = arcosDonut([0, 7], { tamanho: 100, espessura: 10 });
    expect(so[0]).toBeNull();
    expect(so[1].d.match(/A /g)).toHaveLength(2);
    expect(arcosDonut([], { tamanho: 100, espessura: 10 })).toEqual([]);
    expect(arcosDonut([1], { tamanho: 10, espessura: 10 })).toEqual([]);
  });

  it('monta os três anéis da gaveta do bloco', () => {
    const aneis = aneisDoBloco(montarBloco(journey, BLOCOS_P3[0]));
    expect(aneis.map(a => [a.rotulo, a.atual])).toEqual([
      ['de quem chegou, agendou', 20],
      ['Chegaram → orçamento', 40],
      ['Orçamento → agendaram', 50],
    ]);
    expect(aneis[2].variacao.sentido).toBe('sem_base');
    expect(aneisDoBloco(null)).toEqual([]);
  });

  it('monta as barras agora × antes, com zero onde a etapa não veio', () => {
    const [contato] = montarMacro(journey);
    expect(barrasAgoraAntes(contato.linhas)).toEqual([
      {
        key: 'chegaram',
        label: 'Leads',
        values: [200, 100],
        hint: 'fórmula de chegaram',
      },
      {
        key: 'orcamento',
        label: 'Orçamentos',
        values: [80, 0],
        hint: 'fórmula de orcamento',
      },
      {
        key: 'agendaram',
        label: 'Agendaram',
        values: [40, 20],
        hint: 'fórmula de agendaram',
      },
    ]);
    const [semDados] = montarMacro({});
    expect(barrasAgoraAntes(semDados.linhas)[0].values).toEqual([0, 0]);
    expect(barrasAgoraAntes(null)).toEqual([]);
  });

  it('reparte o gasto em fatias só com as fontes que têm valor', () => {
    expect(fatiasGasto(custosGasto(cost))).toEqual([
      { key: 'google', label: 'Google', value: 1000, color: '#2563eb' },
      { key: 'meta', label: 'Meta', value: 2000, color: '#7c3aed' },
      {
        key: 'whatsapp_ia',
        label: 'WhatsApp e IA',
        value: 500,
        color: '#ea580c',
      },
    ]);
    const soTech = custosGasto({
      spend: {
        google: { configured: false, cost: 0 },
        meta: { configured: false, spend: 0, source: null },
        whatsapp: { brl: 30 },
        ai: { brl: 20 },
        total: 50,
      },
    });
    expect(fatiasGasto(soTech).map(f => f.key)).toEqual(['whatsapp_ia']);
    expect(fatiasGasto(null)).toEqual([]);
  });

  it('monta as barras do quanto custou cada, com zero (traço) sem base', () => {
    expect(
      barrasCusto(custosPorEtapa(cost, journey)).map(b => [b.key, b.values])
    ).toEqual([
      ['por_lead', [12.5]],
      ['por_agendamento', [87.5]],
      ['por_cirurgia', [1166.67]],
    ]);
    const outraFonte = barrasCusto(
      custosPorEtapa(cost, journey, { fonteCevico: false })
    );
    expect(outraFonte[1].values).toEqual([0]);
    expect(outraFonte[1].hint).toBe('Só na fonte CEVICO: o gasto é da CEVICO.');
    expect(barrasCusto(null)).toEqual([]);
  });

  it('monta as barras das faixas de nota da satisfação', () => {
    expect(
      barrasFaixas([
        { key: '9-10', label: 'Muito satisfeito', total: 3, pct: 75 },
        { key: '1-2', total: null, pct: 0 },
      ])
    ).toEqual([
      {
        key: '9-10',
        label: 'Muito satisfeito',
        values: [3],
        hint: 'nota 9-10 · 75%',
      },
      { key: '1-2', label: '1-2', values: [0], hint: 'nota 1-2 · 0%' },
    ]);
    expect(barrasFaixas(undefined)).toEqual([]);
  });

  // 📏 item 442: "o topo é 20… poderia mostrar até o 30… 50% acima só do topo"
  it('põe o teto do eixo 50% acima do maior número, num número redondo', () => {
    expect(tetoDoEixo(20)).toBe(30);
    expect(tetoDoEixo(26)).toBe(40);
    expect(tetoDoEixo(16)).toBe(25);
    expect(tetoDoEixo(3)).toBe(5);
    expect(tetoDoEixo(1)).toBe(2);
    expect(tetoDoEixo(7)).toBe(15);
    expect(tetoDoEixo(100)).toBe(150);
    expect(tetoDoEixo(0)).toBe(1);
    expect(tetoDoEixo(null)).toBe(1);
    // linhas pequenas dos cartões: folga menor
    expect(tetoDoEixo(21, 1.1)).toBe(25);
    // nunca abaixo do maior número
    [0.4, 2, 9, 13, 49, 333, 1234].forEach(m => {
      expect(tetoDoEixo(m)).toBeGreaterThanOrEqual(m * 1.5 - 1e-9);
    });
  });

  it('marca o eixo com passos redondos, de 3 a 6 marcas', () => {
    expect(marcasDoEixo(30)).toEqual([0, 10, 20, 30]);
    expect(marcasDoEixo(40)).toEqual([0, 10, 20, 30, 40]);
    expect(marcasDoEixo(25)).toEqual([0, 5, 10, 15, 20, 25]);
    expect(marcasDoEixo(5)).toEqual([0, 1, 2, 3, 4, 5]);
    expect(marcasDoEixo(2)).toEqual([0, 1, 2]);
    expect(marcasDoEixo(150)).toEqual([0, 50, 100, 150]);
    [2, 3, 4, 5, 6, 8, 10, 15, 20, 25, 30, 40, 60, 80, 100, 250].forEach(t => {
      const marcas = marcasDoEixo(t);
      expect(marcas[0]).toBe(0);
      expect(marcas[marcas.length - 1]).toBe(t);
      expect(marcas.length).toBeGreaterThanOrEqual(3);
      expect(marcas.length).toBeLessThanOrEqual(6);
      marcas.forEach(v => expect(Number.isInteger(v)).toBe(true));
    });
  });

  // 💎 item 442: a gaveta de cada número no molde da gaveta da taxa
  it('tem gaveta configurada para os quatro números de cada bloco', () => {
    BLOCOS_P3.forEach(b => {
      b.etapas.forEach(e => {
        const cfg = GAVETA_P3[b.key][e.chave];
        expect(cfg).toBeTruthy();
        expect(cfg.taxas.length).toBeGreaterThanOrEqual(2);
        cfg.taxas.forEach(t => {
          expect(t.rotulo.split(' ').length).toBeLessThanOrEqual(4);
        });
      });
    });
  });

  it('monta a gaveta de Chegaram: barras, anéis e linhas, sem tempo', () => {
    const g = montarGaveta(
      journey,
      montarBloco(journey, BLOCOS_P3[0]),
      'chegaram'
    );
    expect(g.barras.map(b => [b.label, ...b.values])).toEqual([
      ['Chegaram', 200, 100],
      ['Orçamentos enviados', 80, 0],
      ['Conversaram', 150, 150],
      ['Agendaram', 40, 20],
    ]);
    expect(g.aneis.map(a => [a.rotulo, a.atual, a.anterior])).toEqual([
      ['Chegaram → orçamento', 40, 0],
      ['Chegaram → conversaram', 75, 150],
      ['Chegaram → agendaram', 20, 20],
    ]);
    expect(g.variacoes[0].variacao).toEqual({ sentido: 'sobe', pct: 100 });
    expect(g.linhas.map(l => l.chave)).toEqual([
      'chegaram',
      'orcamento',
      'conversaram',
      'agendaram',
    ]);
    expect(g.linhaPadrao).toBe('chegaram');
    expect(g.tempo).toBeNull();
  });

  it('dá ao orçamento o anel da turma, que segue as mesmas pessoas', () => {
    const g = montarGaveta(
      journey,
      montarBloco(journey, BLOCOS_P3[0]),
      'orcamento'
    );
    const turma = g.aneis.find(a => a.chave === 'turma-orcamento');
    expect([turma.atual, turma.anterior]).toEqual([30, 25]);
    expect(turma.variacao).toEqual({ sentido: 'sobe', pontos: 5 });
  });

  it('monta as gavetas da avaliação com as taxas certas e o sem registro', () => {
    const b = montarBloco(journey, BLOCOS_P3[1]);
    const comp = montarGaveta(journey, b, 'compareceram_av');
    expect(comp.barras.map(x => [x.label, ...x.values])).toEqual([
      ['Compareceram', 20, 15],
      ['Avaliações', 30, 25],
      ['Confirmaram', 18, 10],
      ['Faltaram', 5, 5],
      ['Sem registro', 5, 5],
    ]);
    expect(comp.aneis.map(a => [a.rotulo, a.atual])).toEqual([
      ['Comparecimento', 80],
      ['Confirmação', 60],
      ['Falta', 20],
    ]);
    // sem registro não tem linha por dia; avaliações (item 449) tem
    expect(comp.linhas.map(l => l.chave)).toEqual([
      'compareceram_av',
      'avaliacoes_av',
      'confirmaram_av',
      'faltaram_av',
    ]);
    const falt = montarGaveta(journey, b, 'faltaram_av');
    expect(falt.linhas[0].bomQuandoSobe).toBe(false);
    expect(falt.aneis[0].rotulo).toBe('Falta');
    expect(montarGaveta(journey, b, 'nao_existe')).toBeNull();
  });

  it('dá a Agendaram o tempo até agendar, quando o servidor manda', () => {
    const tempo = {
      pessoas: 40,
      media_dias: 6.2,
      mediana_dias: 4,
      anterior: { pessoas: 20, media_dias: 7, mediana_dias: 5 },
      faixas: [
        { key: 'mesmo_dia', label: 'No mesmo dia', valor: 10 },
        { key: 'ate_3', label: '1 a 3 dias', valor: 12 },
      ],
      chegada: [
        { key: 'no_periodo', label: 'No período', valor: 25 },
        { key: 'periodo_anterior', label: 'Período anterior', valor: 15 },
        { key: 'antes', label: 'Antes', valor: 0 },
      ],
      serie_media: [3, null, 5],
    };
    const j = {
      ...journey,
      rotulos: ['01/11', '02/11', '03/11'],
      tempo_ate_agendar: tempo,
    };
    // item 449: Agendaram mora só no bloco de cima
    const b = montarBloco(j, BLOCOS_P3[0]);
    const g = montarGaveta(j, b, 'agendaram');
    expect(g.aneis.map(a => a.rotulo)).toEqual([
      'Chegaram → agendaram',
      'Confirmação',
      'Comparecimento',
    ]);
    expect(g.barras.map(x => x.label)).toContain('Consultas marcadas');
    expect(g.tempo).toMatchObject({
      pessoas: 40,
      mediana: 4,
      media: 6.2,
      medianaAntes: 5,
      variacao: { sentido: 'desce', pct: 20 },
      serieMedia: [3, 5],
      rotulosMedia: ['01/11', '03/11'],
    });
    expect(g.tempo.faixas[1]).toEqual({
      key: 'ate_3',
      label: '1 a 3 dias',
      values: [12],
    });
    // fatia zerada sai do donut
    expect(g.tempo.chegada.map(c => c.key)).toEqual([
      'no_periodo',
      'periodo_anterior',
    ]);
    // modo úteis × fim de semana: anterior null
    const semAntes = montarTempoAteAgendar({
      tempo_ate_agendar: { ...tempo, anterior: null },
    });
    expect(semAntes.medianaAntes).toBeNull();
    expect(semAntes.variacao.sentido).toBe('sem_base');
    expect(montarTempoAteAgendar({})).toBeNull();
    const ag = montarBloco(journey, BLOCOS_P3[1]);
    expect(montarGaveta(journey, ag, 'confirmaram_av').tempo).toBeNull();
  });

  it('escreve os dias sem jargão', () => {
    expect(formatarDias(0)).toBe('no mesmo dia');
    expect(formatarDias(1)).toBe('1 dia');
    expect(formatarDias(2.54)).toBe('2,5 dias');
    expect(formatarDias(null)).toBe('—');
  });

  // 🧱 item 442: o segundo cartão da coluna do dinheiro
  it('monta o custo por lead do Google e da Meta com a média', () => {
    const c = custoPorLeadCanal({
      summary: { cpl_ads: 15 },
      channels: [
        { key: 'google', spend: 1000, leads: 50, cpl: 20 },
        { key: 'meta', spend: 2000, leads: 200, cpl: 10 },
        { key: 'organico', spend: 0, leads: 30, cpl: null },
      ],
    });
    expect(c.linhas.map(l => [l.key, l.label, l.values[0]])).toEqual([
      ['google', 'Google', 20],
      ['meta', 'Meta', 10],
    ]);
    expect(c.media).toBe(15);
    expect(
      custoPorLeadCanal({ channels: [{ key: 'google', cpl: null }] })
    ).toBeNull();
    expect(custoPorLeadCanal(null)).toBeNull();
  });

  it('monta investido × faturado e o retorno', () => {
    const r = retornoDoGasto({
      spend: { total: 3500 },
      summary: { revenue: 11200, roas_total: 3.2 },
    });
    expect(r.barras.map(b => [b.key, b.values[0]])).toEqual([
      ['investido', 3500],
      ['faturado', 11200],
    ]);
    expect(r.retorno).toBe(3.2);
    expect(fmt(formatarVezes(3.2))).toBe('3,2×');
    expect(formatarVezes(null)).toBe('—');
    expect(
      retornoDoGasto({ spend: { total: 0 }, summary: { revenue: 0 } })
    ).toBeNull();
    expect(retornoDoGasto(null)).toBeNull();
  });
});
