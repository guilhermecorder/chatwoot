import {
  BASE_MINIMA,
  CAMPEOES,
  CAMPOS_CAMPANHA,
  CRITERIOS_CAMPANHA,
  ETAPAS_PADRAO,
  GUARDA,
  TOTAL_INFO,
  alternarFonte,
  alternarParte,
  anuncioInicial,
  anunciosCampeoes,
  caminhoSuave,
  campeoesUteis,
  cartaoFonte,
  cartoesDaLista,
  cartoesPalavras,
  chaveDoPeriodo,
  comSecao,
  criteriosUteis,
  curvaDoAnuncio,
  dinheiroCurto,
  donutsPorFonte,
  estaAberta,
  etapasDoBoard,
  evidenciasDe,
  fatiasPorFonte,
  fonteTemDados,
  fontesDoBoard,
  fontesVisiveis,
  formatar,
  funilComparado,
  graficoPeriodo,
  guardar,
  indicadoresFunil,
  infoFonte,
  itemTemAlgo,
  lerGuardado,
  lerPeriodo,
  marcasEixo,
  metricasDoItem,
  motivosDe,
  normalizarPartes,
  observacoes,
  ordenar,
  partesPadrao,
  periodoPadrao,
  pontosDaSerie,
  quedasDaCurva,
  rotuloDia,
  serieDesenhavel,
  serieSomada,
  taxaAgendamento,
  taxaDaEtapa,
  variacaoTexto,
} from '../cevicoAquisicao';

// 🧭 item 446: um board no formato antigo (crm/acquisition/board, item 446)
const etapas = pares =>
  Object.fromEntries(
    Object.entries(pares).map(([k, [valor, anterior]]) => [
      k,
      { valor, anterior },
    ])
  );
const BOARD = {
  fontes: [
    { key: 'google_ads', label: 'Google anúncio' },
    { key: 'meta_ads', label: 'Meta anúncio' },
    { key: 'instagram_organico', label: 'Instagram orgânico' },
    { key: 'google_organico', label: 'Google orgânico' },
    { key: 'outros', label: 'Outros' },
  ],
  colunas: {
    total: {
      etapas: etapas({
        chegaram: [100, 120],
        agendaram: [30, 40],
        compareceram: [20, 22],
        fecharam: [5, 5],
      }),
      investimento: 6000,
      investimento_anterior: 5000,
      roas: 6,
    },
    google_ads: {
      etapas: etapas({
        chegaram: [40, 40],
        agendaram: [16, 15],
        compareceram: [12, 10],
        fecharam: [3, 2],
      }),
      investimento: 2000,
      investimento_anterior: 2000,
      custo_por: { agendaram: 125 },
      roas: 9,
      receita: 18000,
    },
    meta_ads: {
      etapas: etapas({
        chegaram: [50, 60],
        agendaram: [4, 20],
        compareceram: [3, 8],
        fecharam: [1, 2],
      }),
      investimento: 4000,
      investimento_anterior: 3000,
      custo_por: { agendaram: 1000 },
      roas: 2,
      receita: 8000,
    },
    instagram_organico: {
      etapas: etapas({ chegaram: [6, 10], agendaram: [6, 3] }),
      investimento: 0,
      roas: null,
    },
    google_organico: {
      etapas: etapas({ chegaram: [2, 5], agendaram: [3, 1] }),
      investimento: 0,
    },
    outros: { etapas: etapas({ chegaram: [2, 5], agendaram: [1, 1] }) },
  },
};

// 🧭 item 451: o board NOVO (etapas com grupo, taxas, atividade,
// evidências, motivos, série com mais campos, 6 fontes)
const NOVO = {
  fontes: [
    { key: 'google_ads', label: 'Google anúncio' },
    { key: 'meta_ads', label: 'Meta anúncio' },
    { key: 'parceiros', label: 'Parceiros e indicação' },
    { key: 'outros', label: 'Sem origem' },
  ],
  etapas: ETAPAS_PADRAO,
  atividade: [
    { key: 'operaram', label: 'Cirurgias no período' },
    { key: 'cirurgias_marcadas', label: 'Cirurgias marcadas' },
  ],
  colunas: {
    total: {
      etapas: etapas({
        chegaram: [100, 90],
        orcamento: [60, 50],
        agendaram: [20, 18],
        avaliacoes_av: [30, 25],
        confirmaram_av: [12, 10],
        compareceram_av: [20, 18],
        indicacao_tm: [8, 6],
        fecharam_tm: [3, 2],
        operaram_tm: [2, 1],
      }),
      atividade: {
        operaram: { valor: 7, anterior: 5 },
        cirurgias_marcadas: { valor: 0, anterior: 1 },
      },
      taxas: {
        orcamento_por_contato: 60,
        agendamento_por_orcamento: 33.3,
        agendamento_por_contato: 20,
        confirmacao: 40,
        comparecimento_agendados: 66.7,
        indicacao_por_consulta: 40,
        fechamento_por_indicacao: 37.5,
        fechamento_por_consulta: 15,
        cirurgia_por_fechamento: null,
      },
      investimento: 1000,
      investimento_anterior: 800,
      roas: 3,
      serie: [
        {
          dia: '2026-11-01',
          investimento: 400,
          chegaram: 50,
          agendaram: 8,
          operaram: 3,
        },
        {
          dia: '2026-11-02',
          investimento: 600,
          chegaram: 50,
          agendaram: 12,
          operaram: 4,
        },
      ],
    },
    google_ads: {
      etapas: etapas({
        chegaram: [40, 30],
        orcamento: [20, 20],
        agendaram: [10, 8],
      }),
      evidencias: {
        agendaram: { clique: 5, mensagem: 3, caixa: 0, equipe: 2 },
      },
      investimento: 1000,
      custo_por: { agendaram: 100 },
    },
    meta_ads: { etapas: etapas({ chegaram: [0, 3] }) },
    parceiros: {
      etapas: etapas({ chegaram: [0, 0] }),
      atividade: { operaram: { valor: 2, anterior: 0 } },
    },
    outros: {
      etapas: etapas({ chegaram: [10, 5], agendaram: [4, 3] }),
      motivos: {
        agendaram: [
          { key: 'sem_pista', label: 'Escreveu sem nenhuma pista', valor: 1 },
          {
            key: 'clinica_abriu',
            label: 'Conversa aberta pela clínica',
            valor: 3,
          },
          { key: 'sem_conversa', label: 'Cadastrado pela equipe', valor: 0 },
        ],
      },
    },
  },
};

describe('cevicoAquisicao (item 446 → 451)', () => {
  describe('formatação', () => {
    it('formata por tipo, com "—" para vazio', () => {
      expect(formatar(1234)).toBe('1.234');
      expect(formatar(null)).toBe('—');
      expect(formatar('Mensagens', 'texto')).toBe('Mensagens');
      expect(formatar('', 'texto')).toBe('—');
      expect(formatar(1.8, 'pct')).toBe('1,8%');
      expect(formatar(7.5, 'vezes')).toBe('7,5×');
      expect(formatar(150, 'dinheiro')).toMatch(/R\$\s?150$/);
    });

    it('rótulo do dia e do mês', () => {
      expect(rotuloDia('2026-11-05')).toBe('05/11');
      expect(rotuloDia('2026-11')).toBe('nov');
      expect(rotuloDia('qualquer')).toBe('qualquer');
    });

    it('R$ curto para o eixo', () => {
      expect(dinheiroCurto(1500)).toBe('R$ 1,5 mil');
      expect(dinheiroCurto(250)).toBe('R$ 250');
      expect(dinheiroCurto(null)).toBe('—');
    });
  });

  describe('período', () => {
    it('primeira semana do mês abre no mês passado; depois, este mês', () => {
      expect(periodoPadrao(new Date(2026, 11, 1)).preset).toBe('last_month');
      expect(periodoPadrao(new Date(2026, 11, 20)).preset).toBe('month');
    });

    it('lê o guardado e cai no padrão quando estragado', () => {
      const now = new Date(2026, 11, 20);
      expect(lerPeriodo('{"preset":"last7"}', now).preset).toBe('last7');
      expect(lerPeriodo('{oops', now).preset).toBe('month');
      expect(
        lerPeriodo(
          '{"preset":"custom","from":"2026-11-01","to":"2026-11-30"}',
          now
        )
      ).toEqual({ preset: 'custom', from: '2026-11-01', to: '2026-11-30' });
      expect(lerPeriodo('{"preset":"custom"}', now).preset).toBe('month');
      expect(chaveDoPeriodo({ preset: 'custom', from: 'a', to: 'b' })).toBe(
        'custom:a:b'
      );
    });
  });

  describe('fontes e etapas', () => {
    it('desenha as fontes que o servidor manda (fonte nova ganha cor neutra)', () => {
      const fontes = fontesDoBoard({
        fontes: [...BOARD.fontes, { key: 'tiktok', label: 'TikTok' }],
      });
      expect(fontes).toHaveLength(6);
      expect(fontes[1]).toMatchObject({ key: 'meta_ads', cor: '#7c3aed' });
      expect(fontes[5]).toMatchObject({ key: 'tiktok', label: 'TikTok' });
      expect(fontes[5].icone).toBeTruthy();
      expect(infoFonte({ key: 'google_ads' }).paga).toBe(true);
    });

    it('sem fontes no payload: as 6, com Parceiros e "Sem origem"', () => {
      const f = fontesDoBoard({});
      expect(f).toHaveLength(6);
      expect(f[4]).toMatchObject({
        key: 'parceiros',
        cor: '#0d9488',
        icone: 'i-lucide-handshake',
      });
      expect(f[5].label).toBe('Sem origem');
    });

    it('etapas em três grupos; formato antigo ganha o grupo pela chave', () => {
      const e = etapasDoBoard({});
      expect(e).toHaveLength(9);
      expect(e.map(x => x.grupo)).toEqual([
        'contato',
        'contato',
        'contato',
        'agenda',
        'agenda',
        'agenda',
        'cirurgia',
        'cirurgia',
        'cirurgia',
      ]);
      expect(e.find(x => x.chave).key).toBe('agendaram');
      const antigo = etapasDoBoard({
        etapas: [{ key: 'compareceram', label: 'Comparecimento' }],
      });
      expect(antigo[0].grupo).toBe('agenda');
    });

    it('donut só com valor; 1 fatia só não compara nada', () => {
      expect(fatiasPorFonte(BOARD, 'investimento').map(s => s.key)).toEqual([
        'google_ads',
        'meta_ads',
      ]);
      expect(fatiasPorFonte(BOARD, 'agendaram')).toHaveLength(5);
      const d = donutsPorFonte(BOARD);
      expect(d.agendamentos).toHaveLength(5);
      const so = donutsPorFonte(BOARD, ['google_ads']);
      expect(so.agendamentos).toBeNull();
      expect(so.verba).toBeNull();
    });
  });

  describe('conversão entre etapas (no lugar do "subiu/caiu")', () => {
    it('usa a taxa do servidor (null = sem base)', () => {
      const t = NOVO.colunas.total;
      expect(taxaDaEtapa(t, 'orcamento')).toEqual({
        pct: 60,
        texto: '60%',
        frase: 'dos contatos',
      });
      expect(taxaDaEtapa(t, 'confirmaram_av').frase).toBe('das avaliações');
      expect(taxaDaEtapa(t, 'operaram_tm')).toBeNull();
      expect(taxaDaEtapa(t, 'chegaram')).toBeNull();
    });

    it('sem taxas (formato antigo): calcula, nunca acima de 100%', () => {
      const g = NOVO.colunas.google_ads;
      expect(taxaDaEtapa(g, 'orcamento').pct).toBe(50);
      expect(taxaDaEtapa(g, 'agendaram').pct).toBe(50);
      expect(
        taxaDaEtapa(
          { etapas: etapas({ agendaram: [10, 0], compareceram: [12, 0] }) },
          'compareceram'
        )
      ).toBeNull();
    });
  });

  describe('cartão da fonte', () => {
    it('agendamentos + anel de contato → agendamento; sem selo de variação', () => {
      const t = cartaoFonte(NOVO, TOTAL_INFO);
      expect(t.total).toBe(true);
      expect(t.principal).toEqual({ valor: 20, texto: '20' });
      expect(t.anel.pct).toBe(20);
      expect(JSON.stringify(t)).not.toMatch(/subiu|caiu/);
    });

    it('três grupos com a conversão de cada etapa', () => {
      const t = cartaoFonte(NOVO, TOTAL_INFO);
      expect(t.grupos.map(g => g.key)).toEqual([
        'contato',
        'agenda',
        'cirurgia',
      ]);
      const contato = t.grupos[0].etapas;
      expect(contato.map(e => e.key)).toEqual([
        'chegaram',
        'orcamento',
        'agendaram',
      ]);
      expect(contato[1].taxa.texto).toBe('60%');
      expect(contato[0].taxa).toBeNull();
    });

    it('grupo todo zerado some; atividade e dinheiro à parte', () => {
      const g = cartaoFonte(NOVO, infoFonte(NOVO.fontes[0]));
      expect(g.grupos.map(x => x.key)).toEqual(['contato']);
      const t = cartaoFonte(NOVO, TOTAL_INFO);
      expect(t.atividade.map(a => a.key)).toEqual(['operaram']);
      expect(t.dinheiro.map(d => d.key)).toEqual([
        'investimento',
        'custo_agendamento',
        'roas',
      ]);
      expect(t.dinheiro[1].texto).toMatch(/50/);
    });

    it('evidências na fonte; motivos só na "Sem origem"', () => {
      const g = cartaoFonte(NOVO, infoFonte(NOVO.fontes[0]));
      expect(g.evidencias.map(e => `${e.label} ${e.valor}`)).toEqual([
        'clique 5',
        'mensagem do anúncio 3',
        'equipe 2',
      ]);
      expect(g.motivos).toEqual([]);
      const o = cartaoFonte(NOVO, infoFonte(NOVO.fontes[3]));
      expect(o.semOrigem).toBe(true);
      expect(o.evidencias).toEqual([]);
      expect(o.motivos.map(m => m.key)).toEqual(['clinica_abriu', 'sem_pista']);
      expect(o.motivos[0].color).toMatch(/^#/);
      expect(evidenciasDe({})).toEqual([]);
      expect(motivosDe(null)).toEqual([]);
    });

    it('partes desligadas somem do cartão (a última não desliga)', () => {
      const so = cartaoFonte(NOVO, TOTAL_INFO, ['dinheiro']);
      expect(so.grupos).toEqual([]);
      expect(so.atividade).toEqual([]);
      expect(so.dinheiro).toHaveLength(3);
      expect(normalizarPartes(null)).toEqual(partesPadrao());
      expect(normalizarPartes(['xx', 'agenda'])).toEqual(['agenda']);
      expect(alternarParte(['agenda'], 'agenda')).toEqual(['agenda']);
      expect(alternarParte(null, 'dinheiro')).not.toContain('dinheiro');
      expect(alternarParte(['agenda'], 'contato')).toEqual([
        'agenda',
        'contato',
      ]);
    });

    it('formato antigo não quebra', () => {
      const m = cartaoFonte(BOARD, infoFonte(BOARD.fontes[1]));
      expect(m.principal.texto).toBe('4');
      expect(m.anel.pct).toBe(8);
      expect(m.atividade).toEqual([]);
      expect(m.evidencias).toEqual([]);
    });
  });

  describe('funil comparado', () => {
    const fontes = fontesVisiveis(NOVO, null).filter(f => f.visivel);

    it('indicadores: as 9 etapas + a atividade', () => {
      const i = indicadoresFunil(NOVO);
      expect(i).toHaveLength(11);
      expect(i[10]).toMatchObject({
        key: 'cirurgias_marcadas',
        tipo: 'atividade',
      });
    });

    it('colunas por fonte contra a maior + anel da conversão', () => {
      const f = funilComparado(NOVO, fontes, 'orcamento');
      expect(f.indicador.key).toBe('orcamento');
      expect(f.conversao).toBe(true);
      expect(f.legenda).toBe('dos contatos');
      const g = f.colunas.find(c => c.key === 'google_ads');
      expect(g).toMatchObject({ valor: 20, altura: 100, pct: 50 });
      expect(f.taxaTotal.texto).toBe('60%');
    });

    it('sem conversão (atividade): a parte da fonte no total', () => {
      const f = funilComparado(NOVO, fontes, 'operaram');
      expect(f.conversao).toBe(false);
      expect(f.colunas.find(c => c.key === 'parceiros').pct).toBe(28.6);
    });

    it('indicador desconhecido cai no agendamento', () => {
      expect(funilComparado(NOVO, fontes, 'nada').indicador.key).toBe(
        'agendaram'
      );
    });
  });

  describe('gráfico do período', () => {
    it('investido à esquerda, o indicador à direita, totais e variação', () => {
      const g = graficoPeriodo(NOVO, { campo: 'operaram' });
      expect(g.labels).toEqual(['01/11', '02/11']);
      expect(g.series.map(s => [s.key, s.eixo])).toEqual([
        ['investimento', 'esq'],
        ['operaram', 'dir'],
      ]);
      expect(g.campos.map(c => c.key)).toEqual([
        'agendaram',
        'chegaram',
        'operaram',
      ]);
      expect(g.totais[1]).toMatchObject({
        texto: '7',
        variacao: '+40% contra o período anterior',
      });
    });

    it('fonte sem série ou com 1 dia: nada', () => {
      expect(graficoPeriodo(NOVO, { fonte: 'google_ads' })).toBeNull();
      expect(graficoPeriodo(null)).toBeNull();
    });

    it('variação em texto discreto', () => {
      expect(variacaoTexto(80, 100)).toBe('−20% contra o período anterior');
      expect(variacaoTexto(5, 0)).toBeNull();
    });

    it('marcas redondas do eixo', () => {
      expect(marcasEixo(669)).toEqual({
        teto: 750,
        marcas: [0, 250, 500, 750],
      });
      expect(marcasEixo(7, { inteiro: true }).marcas).toEqual([0, 3, 6, 9]);
      expect(marcasEixo(0, { inteiro: true }).marcas).toEqual([0, 1, 2, 3]);
      expect(marcasEixo(100, { quantas: 5 }).marcas).toEqual([
        0, 25, 50, 75, 100,
      ]);
    });
  });

  describe('O que importa observar', () => {
    const obs = observacoes(BOARD);

    it('gargalos primeiro, no máximo 5 linhas', () => {
      expect(obs.length).toBeLessThanOrEqual(5);
      expect(obs[0].tipo).toBe('gargalo');
      const ultimoGargalo = obs.map(o => o.tipo).lastIndexOf('gargalo');
      const primeiraOport = obs.map(o => o.tipo).indexOf('oportunidade');
      expect(ultimoGargalo).toBeLessThan(primeiraOport);
    });

    it('acha a fonte com mais verba e menos agendamentos', () => {
      const o = obs.find(x => x.key === 'verba-meta_ads');
      expect(o.numero).toBe('+33%');
      expect(o.fonte.label).toBe('Meta anúncio');
    });

    it('acha a passagem em que a fonte perde mais que a média', () => {
      const o = obs.find(x => x.key === 'passo-meta_ads');
      expect(o.numero).toBe('8,0%');
      expect(o.texto).toContain('contato → agendamento');
    });

    it('oportunidades: agendamento mais barato, melhor retorno, orgânico', () => {
      expect(obs.find(x => x.key === 'custo').fonte.key).toBe('google_ads');
      expect(obs.find(x => x.key === 'roas').numero).toBe('9,0×');
      const so = observacoes({
        colunas: {
          total: { etapas: etapas({ agendaram: [10, 10] }) },
          instagram_organico: { etapas: etapas({ agendaram: [3, 1] }) },
        },
      });
      expect(so.find(x => x.key === 'organico').numero).toBe('30%');
    });

    it('cada linha tem ícone e palavra (nunca só cor)', () => {
      obs.forEach(o => {
        expect(o.icone).toMatch(/^i-lucide-/);
        expect(['Gargalo', 'Oportunidade']).toContain(o.palavra);
      });
    });

    it('sem dados: nada', () => {
      expect(observacoes(null)).toEqual([]);
    });
  });

  describe('o que é zero some · adicionar e tirar', () => {
    const SEM_ORGANICO = {
      ...BOARD,
      colunas: {
        ...BOARD.colunas,
        instagram_organico: {
          etapas: etapas({ chegaram: [0, 3], agendaram: [0, 1] }),
          investimento: 0,
        },
        google_organico: { etapas: {} },
      },
    };
    const visiveis = (board, escolha) =>
      fontesVisiveis(board, escolha)
        .filter(f => f.visivel)
        .map(f => f.key);

    it('fonte sem nada no período não tem dados (o anterior não conta)', () => {
      expect(fonteTemDados(SEM_ORGANICO, 'instagram_organico')).toBe(false);
      expect(fonteTemDados(SEM_ORGANICO, 'google_organico')).toBe(false);
      expect(fonteTemDados(SEM_ORGANICO, 'meta_ads')).toBe(true);
      expect(fonteTemDados(SEM_ORGANICO, 'tiktok')).toBe(false);
      expect(fonteTemDados({ colunas: { x: { investimento: 10 } } }, 'x')).toBe(
        true
      );
      // só atividade no período também conta
      expect(fonteTemDados(NOVO, 'parceiros')).toBe(true);
    });

    it('padrão = só as fontes com dados (escolha estragada também)', () => {
      expect(visiveis(SEM_ORGANICO, null)).toEqual([
        'google_ads',
        'meta_ads',
        'outros',
      ]);
      expect(visiveis(SEM_ORGANICO, 'lixo')).toEqual(
        visiveis(SEM_ORGANICO, null)
      );
    });

    it('tirar uma fonte com dados e pôr de volta', () => {
      const sem = alternarFonte(null, 'meta_ads', true);
      expect(sem).toEqual({ tirar: ['meta_ads'], por: [] });
      expect(visiveis(SEM_ORGANICO, sem)).toEqual(['google_ads', 'outros']);
      expect(alternarFonte(sem, 'meta_ads', true)).toEqual({
        tirar: [],
        por: [],
      });
    });

    it('pôr uma fonte sem dados e tirar de novo', () => {
      const com = alternarFonte(null, 'google_organico', false);
      expect(com).toEqual({ tirar: [], por: ['google_organico'] });
      expect(visiveis(SEM_ORGANICO, com)).toContain('google_organico');
      expect(alternarFonte(com, 'google_organico', false)).toEqual({
        tirar: [],
        por: [],
      });
    });
  });

  describe('campanhas', () => {
    const LISTA = [
      {
        id: 'a',
        nome: 'A',
        investimento: 100,
        agendaram: 2,
        leads: 10,
        custo_agendamento: 50,
        serie: [
          { dia: '2026-11-01', agendaram: 0 },
          { dia: '2026-11-02', agendaram: 2 },
        ],
      },
      {
        id: 'b',
        nome: 'B',
        investimento: 300,
        agendaram: 1,
        custo_agendamento: 300,
      },
      { id: 'c', nome: 'C', investimento: 50, agendaram: 0 },
      { id: 'd', nome: 'D', investimento: 0, agendaram: 0, leads: null },
    ];

    it('ordena com vazio no fim', () => {
      expect(ordenar(LISTA, 'custo_agendamento', 'asc').map(c => c.id)).toEqual(
        ['a', 'b', 'c', 'd']
      );
      expect(ordenar(LISTA, 'nome', 'asc').map(c => c.id)).toEqual([
        'a',
        'b',
        'c',
        'd',
      ]);
    });

    it('sem verba e sem resultado fica escondido; sem barra, com anel e linha', () => {
      const r = cartoesDaLista(LISTA, { criterio: 'agendaram' });
      expect(r.escondidos).toBe(1);
      expect(r.cartoes.map(c => c.key)).toEqual(['a', 'b', 'c']);
      expect(r.cartoes[0]).not.toHaveProperty('barra');
      expect(r.cartoes.map(c => c.participacao)).toEqual([
        (2 / 3) * 100,
        (1 / 3) * 100,
        null,
      ]);
      expect(r.cartoes[0].linha).toEqual([0, 2]);
      expect(r.cartoes[1].linha).toBeNull();
      expect(
        cartoesDaLista(LISTA, { criterio: 'agendaram', mostrarTudo: true })
          .cartoes
      ).toHaveLength(4);
      expect(itemTemAlgo({ investimento: 0, agendaram: null })).toBe(false);
      expect(itemTemAlgo({ cliques: 3 })).toBe(true);
    });

    it('% de agendamento a cada 100 leads (do servidor ou calculada)', () => {
      expect(taxaAgendamento({ taxa_agendamento: 12.5 })).toBe(12.5);
      expect(taxaAgendamento({ agendaram: 2, leads: 10 })).toBe(20);
      expect(taxaAgendamento({ agendaram: 2, leads: 0 })).toBeNull();
      const r = cartoesDaLista(LISTA, { criterio: 'taxa_agendamento' });
      expect(r.cartoes[0].key).toBe('a');
      const m = r.cartoes[0].metricas;
      expect(m.find(x => x.foco).texto).toBe('20%');
    });

    it('números do cartão: zero e vazio somem', () => {
      expect(
        metricasDoItem({ leads: 0, cpl: null, ctr: 1.8 }, CAMPOS_CAMPANHA)
      ).toEqual([
        { key: 'ctr', label: 'CTR', chave: false, foco: false, texto: '1,8%' },
      ]);
    });

    it('critérios só os que fazem sentido', () => {
      expect(
        criteriosUteis(CRITERIOS_CAMPANHA, [{ agendaram: 1 }]).map(c => c.key)
      ).toEqual(['agendaram']);
      expect(criteriosUteis(CRITERIOS_CAMPANHA, LISTA).map(c => c.key)).toEqual(
        ['agendaram', 'custo_agendamento', 'taxa_agendamento']
      );
    });

    it('soma as séries das campanhas por dia', () => {
      const s = serieSomada(
        [
          [{ dia: '2026-11-02', investimento: 10, agendaram: 1 }],
          [
            { dia: '2026-11-01', investimento: 5, agendaram: 0 },
            { dia: '2026-11-02', investimento: 20, agendaram: null },
          ],
        ],
        ['investimento', 'agendaram']
      );
      expect(s.labels).toEqual(['01/11', '02/11']);
      expect(s.investimento).toEqual([5, 30]);
      expect(s.agendaram).toEqual([0, 1]);
    });
  });

  describe('anúncios: campeões', () => {
    const ADS = [
      {
        id: 1,
        leads: 2,
        agendaram: 2,
        custo_agendamento: 10,
        investimento: 20,
        impressoes: 500,
      },
      {
        id: 2,
        leads: 10,
        agendaram: 3,
        custo_agendamento: 50,
        investimento: 150,
        impressoes: 5000,
        ctr: 1.2,
        gancho: 30,
      },
      {
        id: 3,
        leads: 8,
        agendaram: 1,
        custo_agendamento: 80,
        investimento: 80,
        impressoes: 3000,
        ctr_link: 2.5,
        gancho: 40,
      },
      { id: 4, nome: 'parado' },
    ];
    const ordem = f => anunciosCampeoes(ADS, f).cartoes.map(c => c.key);
    const medalhas = f => anunciosCampeoes(ADS, f).cartoes.map(c => c.medalha);

    it('mais agendamentos: 1º, 2º e 3º com medalha; parado por último', () => {
      expect(ordem('agendaram')).toEqual([2, 1, 3, 4]);
      expect(medalhas('agendaram')).toEqual([1, 2, 3, null]);
      const c = anunciosCampeoes(ADS, 'agendaram').cartoes;
      expect(c[3].semAlgo).toBe(true);
      expect(c[0].numeros.map(n => n.label)).toEqual([
        'Por lead',
        'Por agend.',
        '% de agend.',
        'CTR',
        'Gancho 3 s',
        'Retenção',
      ]);
    });

    it(`base mínima: custo e % só com ${BASE_MINIMA} leads`, () => {
      // o anúncio 1 tem o menor custo, mas só 2 leads: fica sem medalha
      expect(ordem('custo_agendamento')).toEqual([2, 3, 1, 4]);
      expect(medalhas('custo_agendamento')).toEqual([1, 2, null, null]);
      const t = anunciosCampeoes(ADS, 'taxa_agendamento');
      expect(t.naBase).toBe(2);
      expect(t.cartoes[0].numeros.find(n => n.foco).texto).toBe('30%');
    });

    it('CTR e gancho só com impressões; CTR cai no ctr quando falta o do link', () => {
      expect(ordem('ctr_link')).toEqual([3, 2, 1, 4]);
      expect(ordem('gancho')).toEqual([3, 2, 1, 4]);
      expect(medalhas('gancho')).toEqual([1, 2, null, null]);
    });

    it('filtros só os que têm alguém na base', () => {
      expect(campeoesUteis(ADS).map(c => c.key)).toEqual([
        'agendaram',
        'custo_agendamento',
        'taxa_agendamento',
        'ctr_link',
        'gancho',
      ]);
      expect(campeoesUteis([]).map(c => c.key)).toEqual([CAMPEOES[0].key]);
    });

    it('anúncio inicial = o que mais agendou', () => {
      expect(
        anuncioInicial([
          { id: 1, agendaram: 1, investimento: 900 },
          { id: 2, agendaram: 3, investimento: 10 },
        ]).id
      ).toBe(2);
      expect(anuncioInicial([])).toBeNull();
    });
  });

  describe('curva de retenção e as quedas', () => {
    it('curva: por segundo quando houver; senão os pontos', () => {
      expect(curvaDoAnuncio({ curva: [100, 80, 61] }).labels).toEqual([
        '0s',
        '1s',
        '2s',
      ]);
      const p = curvaDoAnuncio({
        curva: [],
        retencao: [
          { ponto: '3s', pct: 32 },
          { ponto: '25%', pct: 20 },
          { ponto: '50%', pct: null },
        ],
      });
      expect(p).toEqual({ labels: ['3s', '25%'], values: [32, 20] });
    });

    it('por segundo: os trechos que mais perdem e a frase do gancho', () => {
      const values = [
        100, 80, 62, 55, 50, 48, 46, 44, 43, 41, 40, 39, 38, 37, 36, 35,
      ];
      const q = quedasDaCurva({
        labels: values.map((_, i) => `${i}s`),
        values,
      });
      expect(q.trechos.map(t => [t.rotulo, t.perda])).toEqual([
        ['0 a 3 s', 45],
        ['3 a 8 s', 12],
        ['8 a 15 s', 8],
      ]);
      expect(q.trechos[0]).toMatchObject({ de: 0, ate: 3 });
      expect(q.trechos[0].texto).toBe('perde 45 pontos');
      expect(q.frase).toBe(
        'A maior queda é nos 3 primeiros segundos: o gancho segura 55%.'
      );
    });

    it('por pontos: de um ponto ao seguinte', () => {
      const q = quedasDaCurva({
        labels: ['3s', '25%', '50%', '75%', '100%'],
        values: [40, 20, 15, 12, 5],
      });
      expect(q.trechos.map(t => t.rotulo)).toEqual([
        '3s a 25%',
        '75% a 100%',
        '25% a 50%',
      ]);
      expect(q.frase).toBe(
        'A maior queda é de 3s a 25%: ficam 20% assistindo.'
      );
    });

    it('curva calma ou vazia', () => {
      expect(
        quedasDaCurva({ labels: ['0s', '1s', '2s'], values: [100, 99, 98] })
      ).toEqual({
        trechos: [],
        frase: 'A curva cai devagar: sem queda forte.',
      });
      expect(quedasDaCurva(null)).toEqual({ trechos: [], frase: '' });
    });
  });

  describe('palavras-chave em quadradinhos', () => {
    it('leads quando houver; senão cliques', () => {
      const p = [
        { termo: 'lasik', cliques: 30, custo: 90, leads: 3 },
        { termo: 'prk', cliques: 50, leads: 0 },
        { termo: 'x', cliques: 0 },
      ];
      const b = cartoesPalavras(p);
      expect(b.campo).toBe('leads');
      expect(b.cartoes.map(l => l.key)).toEqual(['lasik']);
      expect(b.cartoes[0].sub).toMatch(/90/);
      const c = cartoesPalavras(p.map(x => ({ ...x, leads: 0 })));
      expect(c.cartoes.map(l => [l.key, l.posicao])).toEqual([
        ['prk', 1],
        ['lasik', 2],
      ]);
    });
  });

  describe('linhas', () => {
    it('pontos dentro da caixa, pulando vazios', () => {
      const p = pontosDaSerie([0, null, 10], {
        largura: 100,
        altura: 50,
        teto: 10,
      });
      expect(p).toEqual([
        { i: 0, x: 0, y: 50 },
        { i: 2, x: 100, y: 0 },
      ]);
    });

    it('curva monotone: não passa do vizinho (não inventa pico)', () => {
      expect(caminhoSuave([])).toBe('');
      expect(caminhoSuave([{ x: 1, y: 2 }])).toBe('M1,2');
      const d = caminhoSuave([
        { x: 0, y: 10 },
        { x: 10, y: 0 },
        { x: 20, y: 0 },
        { x: 30, y: 10 },
      ]);
      expect(d.startsWith('M0,10 C')).toBe(true);
      const ys = d
        .replace(/[MC]/g, ' ')
        .trim()
        .split(/\s+/)
        .map(par => Number(par.split(',')[1]));
      ys.forEach(y => {
        expect(y).toBeGreaterThanOrEqual(0);
        expect(y).toBeLessThanOrEqual(10);
      });
    });

    it('linha só com 2 pontos ou mais e algo acima de zero', () => {
      expect(serieDesenhavel([5])).toBe(false);
      expect(serieDesenhavel([0, 0])).toBe(false);
      expect(serieDesenhavel([null, 3])).toBe(false);
      expect(serieDesenhavel([0, null, 3])).toBe(true);
    });
  });

  describe('guardado neste navegador', () => {
    afterEach(() => window.localStorage.clear());

    it('chaves com o prefixo cevico.aquisicao.', () => {
      Object.values(GUARDA).forEach(k =>
        expect(k.startsWith('cevico.aquisicao.')).toBe(true)
      );
    });

    it('sanfona lembra aberta/fechada; padrão aberta', () => {
      guardar(GUARDA.abertas, comSecao(null, 'geral', false));
      const mapa = lerGuardado(GUARDA.abertas, {});
      expect(mapa).toEqual({ geral: false });
      expect(estaAberta(mapa, 'geral')).toBe(false);
      expect(estaAberta(mapa, 'funil')).toBe(true);
      expect(estaAberta(null, 'x', false)).toBe(false);
      expect(comSecao(mapa, 'funil', true)).toEqual({
        geral: false,
        funil: true,
      });
    });

    it('guardado estragado volta ao padrão', () => {
      window.localStorage.setItem(GUARDA.fontes, '{oops');
      expect(lerGuardado(GUARDA.fontes, null)).toBeNull();
      expect(lerGuardado('cevico.aquisicao.nada', 7)).toBe(7);
    });
  });
});
