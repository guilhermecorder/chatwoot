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
  ],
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
    const b = montarBloco(journey, BLOCOS_P3[1]);
    const t = b.tiles[2];
    expect(t.valor).toBe(6);
    expect(t.anterior).toBe(2);
    expect(t.serie).toEqual([3, 3]);
    expect(t.serieAnterior).toEqual([null, 2]);
    expect(t.contexto).toEqual([1, 3]);
    expect(t.partes.map(p => [p.chave, p.valor])).toEqual([
      ['faltas', 2],
      ['reagendamentos', 3],
      ['cancelamentos', 1],
    ]);
    // o funil do detalhe deixa os desvios de fora
    expect(b.funil.map(f => f.key)).toEqual([
      'agendaram',
      'confirmaram',
      'compareceram',
    ]);
    expect(Math.round(b.principal.atual * 10) / 10).toBe(62.5);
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
    const desvios = ag.linhas.find(l => l.chave === 'desvios_consulta');
    expect(desvios.serie).toEqual([3, 3]);
    expect(desvios.bomQuandoSobe).toBe(false);
    expect(ag.linhaPadrao).toBe('compareceram');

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
});
