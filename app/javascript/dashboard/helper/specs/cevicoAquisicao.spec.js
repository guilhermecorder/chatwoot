import {
  CAMPOS_ANUNCIO,
  CAMPOS_CAMPANHA,
  CRITERIOS_CAMPANHA,
  GUARDA,
  RANKINGS,
  TOTAL_INFO,
  alternarFonte,
  alternarIndicador,
  anuncioInicial,
  barrasPalavras,
  caminhoSuave,
  cartaoFonte,
  cartoesDaLista,
  chaveDoPeriodo,
  colunasDoBoard,
  comSecao,
  criteriosUteis,
  curvaDoAnuncio,
  estaAberta,
  etapasDoBoard,
  fatiasPorFonte,
  fonteTemDados,
  fontesDoBoard,
  fontesVisiveis,
  formatar,
  funilDaFonte,
  graficosVisaoGeral,
  guardar,
  indicadoresPadrao,
  infoFonte,
  itemTemAlgo,
  lerGuardado,
  lerPeriodo,
  metricasDoItem,
  normalizarIndicadores,
  observacoes,
  ordenar,
  periodoPadrao,
  pontosDaSerie,
  rotuloDia,
  serieDesenhavel,
  serieSomada,
} from '../cevicoAquisicao';

// 🧭 item 446: um board no formato do contrato (crm/acquisition/board)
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

describe('cevicoAquisicao (item 446)', () => {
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

  describe('fontes, etapas e colunas', () => {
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

    it('sem fontes/etapas no payload usa a lista padrão', () => {
      expect(fontesDoBoard({})).toHaveLength(5);
      const e = etapasDoBoard({});
      expect(e).toHaveLength(8);
      expect(e.find(x => x.chave).key).toBe('agendaram');
    });

    it('a primeira coluna é a soma', () => {
      const cols = colunasDoBoard(BOARD);
      expect(cols[0].key).toBe(TOTAL_INFO.key);
      expect(cols[0].dados.investimento).toBe(6000);
      expect(cols).toHaveLength(6);
    });

    it('donut só com valor', () => {
      expect(fatiasPorFonte(BOARD, 'investimento').map(s => s.key)).toEqual([
        'google_ads',
        'meta_ads',
      ]);
      expect(fatiasPorFonte(BOARD, 'agendaram')).toHaveLength(5);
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
      const temOrg = obs.some(x => x.key === 'organico');
      // até 5 linhas: o orgânico só entra se couber
      expect(typeof temOrg).toBe('boolean');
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

  describe('visão detalhada', () => {
    const CAMPANHAS = [
      {
        id: 'a',
        nome: 'A',
        investimento: 100,
        agendaram: 2,
        custo_agendamento: 50,
        ctr: null,
      },
      {
        id: 'b',
        nome: 'B',
        investimento: 300,
        agendaram: 1,
        custo_agendamento: 300,
        ctr: null,
      },
      {
        id: 'c',
        nome: 'C',
        investimento: 50,
        agendaram: 0,
        custo_agendamento: null,
        ctr: null,
      },
    ];

    it('ordena com vazio no fim', () => {
      expect(
        ordenar(CAMPANHAS, 'custo_agendamento', 'asc').map(c => c.id)
      ).toEqual(['a', 'b', 'c']);
      expect(
        ordenar(CAMPANHAS, 'custo_agendamento', 'desc').map(c => c.id)
      ).toEqual(['b', 'a', 'c']);
      expect(ordenar(CAMPANHAS, 'nome', 'asc').map(c => c.id)).toEqual([
        'a',
        'b',
        'c',
      ]);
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

    it('curva suave sem passar do vizinho', () => {
      expect(caminhoSuave([])).toBe('');
      expect(caminhoSuave([{ x: 1, y: 2 }])).toBe('M1,2');
      const d = caminhoSuave([
        { x: 0, y: 10 },
        { x: 10, y: 0 },
        { x: 20, y: 10 },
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
  });

  // 🧭 item 448: dashboard em vez de planilha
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

  describe('indicadores dos cartões', () => {
    it('padrão e lista estragada', () => {
      expect(indicadoresPadrao()).toEqual([
        'chegaram',
        'agendaram',
        'compareceram',
        'fecharam',
        'operaram',
        'investimento',
        'custo_agendamento',
        'roas',
      ]);
      expect(normalizarIndicadores(null)).toEqual(indicadoresPadrao());
      expect(normalizarIndicadores(['chegaram', 'xx'])).toEqual([
        'chegaram',
        'agendaram',
      ]);
    });

    it('agendamento é fixo; os outros ligam e desligam', () => {
      expect(alternarIndicador(null, 'agendaram')).toContain('agendaram');
      expect(alternarIndicador(null, 'chegaram')).not.toContain('chegaram');
      expect(alternarIndicador(null, 'orcamento')).toContain('orcamento');
    });
  });

  describe('cartão da fonte', () => {
    const meta = cartaoFonte(BOARD, infoFonte(BOARD.fontes[1]));

    it('agendamento grande, com a variação em palavra', () => {
      expect(meta.principal.texto).toBe('4');
      expect(meta.principal.variacao.texto).toBe('caiu 80%');
      expect(meta.principal.variacao.icone).toMatch(/^i-lucide-/);
    });

    it('só os números com valor (zero e vazio somem)', () => {
      expect(meta.metricas.map(m => m.key)).toEqual([
        'chegaram',
        'compareceram',
        'fecharam',
      ]);
      expect(meta.metricas[0].variacao.texto).toBe('caiu 17%');
    });

    it('dinheiro só com verba; custo e verba com seta neutra', () => {
      expect(meta.dinheiro.map(m => m.key)).toEqual([
        'investimento',
        'custo_agendamento',
        'roas',
      ]);
      expect(meta.dinheiro[0].variacao.classe).toBe('p3-var-igual');
      expect(meta.dinheiro[1].variacao.texto).toBe('subiu 567%');
      expect(meta.dinheiro[2].texto).toBe('2,0×');
      expect(meta.dinheiro[2].sub).toMatch(/8\.000/);
      const insta = cartaoFonte(BOARD, infoFonte(BOARD.fontes[2]));
      expect(insta.dinheiro).toEqual([]);
      expect(insta.metricas.map(m => m.key)).toEqual(['chegaram']);
    });

    it('total: custo por agendamento calculado quando não vem', () => {
      const t = cartaoFonte(BOARD, TOTAL_INFO);
      expect(t.total).toBe(true);
      expect(t.dinheiro.find(m => m.key === 'custo_agendamento').texto).toMatch(
        /R\$\s?200$/
      );
    });

    it('indicadores desligados somem do cartão', () => {
      const so = cartaoFonte(BOARD, infoFonte(BOARD.fontes[1]), ['agendaram']);
      expect(so.metricas).toEqual([]);
      expect(so.dinheiro).toEqual([]);
      expect(so.principal.texto).toBe('4');
    });
  });

  describe('funil e gráficos', () => {
    it('funil: só etapas com gente, largura contra a maior, % da entrada', () => {
      const f = funilDaFonte(BOARD, 'google_ads');
      expect(f.map(p => p.key)).toEqual([
        'chegaram',
        'agendaram',
        'compareceram',
        'fecharam',
      ]);
      expect(f.map(p => p.largura)).toEqual([100, 40, 30, 8]);
      expect(f.map(p => p.pct)).toEqual([null, '40%', '30%', '7,5%']);
      expect(f.find(p => p.chave).key).toBe('agendaram');
      expect(funilDaFonte(BOARD, 'outros')).toHaveLength(2);
      expect(funilDaFonte(BOARD, 'nada')).toEqual([]);
    });

    it('linha só com 2 pontos ou mais e algo acima de zero', () => {
      expect(serieDesenhavel([5])).toBe(false);
      expect(serieDesenhavel([0, 0])).toBe(false);
      expect(serieDesenhavel([null, 3])).toBe(false);
      expect(serieDesenhavel([0, null, 3])).toBe(true);
    });

    it('donut de 1 fatia some; linha sem dias some', () => {
      const g = graficosVisaoGeral(BOARD);
      expect(g.agendamentos).toHaveLength(5);
      expect(g.verba.map(s => s.key)).toEqual(['google_ads', 'meta_ads']);
      expect(g.linha).toBeNull();
      const so = graficosVisaoGeral(BOARD, ['google_ads']);
      expect(so.agendamentos).toBeNull();
      expect(so.verba).toBeNull();
    });

    it('linha do total: só as séries com desenho', () => {
      const comSerie = {
        ...BOARD,
        colunas: {
          ...BOARD.colunas,
          total: {
            ...BOARD.colunas.total,
            serie: [
              { dia: '2026-11-01', investimento: 100, agendaram: 0 },
              { dia: '2026-11-02', investimento: 50, agendaram: 0 },
            ],
          },
        },
      };
      const g = graficosVisaoGeral(comSerie);
      expect(g.linha.labels).toEqual(['01/11', '02/11']);
      expect(g.linha.series.map(s => s.key)).toEqual(['investimento']);
      expect(g.linha.series[0].total).toMatch(/150/);
    });
  });

  describe('cartões de campanha e anúncio', () => {
    const LISTA = [
      {
        id: 'a',
        nome: 'A',
        investimento: 100,
        agendaram: 2,
        custo_agendamento: 50,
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

    it('sem verba e sem resultado fica escondido (a menos que peça)', () => {
      const r = cartoesDaLista(LISTA, { criterio: 'agendaram' });
      expect(r.escondidos).toBe(1);
      expect(r.cartoes.map(c => c.key)).toEqual(['a', 'b', 'c']);
      expect(r.cartoes.map(c => c.barra)).toEqual([100, 50, 0]);
      expect(r.cartoes[0].posicao).toBe(1);
      expect(
        cartoesDaLista(LISTA, { criterio: 'agendaram', mostrarTudo: true })
          .cartoes
      ).toHaveLength(4);
      expect(itemTemAlgo({ investimento: 0, agendaram: null })).toBe(false);
      expect(itemTemAlgo({ cliques: 3 })).toBe(true);
    });

    it('ordem pelo critério; empate = quem gastou mais', () => {
      expect(
        cartoesDaLista(LISTA, { criterio: 'custo_agendamento' }).cartoes.map(
          c => c.key
        )
      ).toEqual(['a', 'b', 'c']);
      expect(
        cartoesDaLista(
          [
            { id: 'x', agendaram: 1, investimento: 10 },
            { id: 'y', agendaram: 1, investimento: 90 },
          ],
          { criterio: 'agendaram' }
        ).cartoes.map(c => c.key)
      ).toEqual(['y', 'x']);
    });

    it('números do cartão: zero e vazio somem; o critério fica em foco', () => {
      const r = cartoesDaLista(LISTA, { criterio: 'custo_agendamento' });
      const m = r.cartoes[0].metricas;
      expect(m.map(x => x.key)).toEqual(['investimento', 'custo_agendamento']);
      expect(m.find(x => x.foco).key).toBe('custo_agendamento');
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
        ['agendaram', 'custo_agendamento']
      );
      const ads = [
        { id: 1, ctr_link: 1.2, gancho: 30, agendaram: 0, investimento: 10 },
      ];
      expect(criteriosUteis(RANKINGS, ads).map(c => c.key)).toEqual([
        'agendaram',
        'ctr_link',
        'gancho',
      ]);
      const r = cartoesDaLista(
        [...ads, { id: 2, ctr_link: 2.4, gancho: 20, agendaram: 3 }],
        { criterio: 'gancho', criterios: RANKINGS, campos: CAMPOS_ANUNCIO }
      );
      expect(r.cartoes.map(c => c.key)).toEqual([1, 2]);
      expect(r.cartoes[0].metricas.find(x => x.foco).texto).toBe('30%');
    });

    it('palavras: leads quando houver; senão cliques', () => {
      const p = [
        { termo: 'lasik', cliques: 30, custo: 90, leads: 3 },
        { termo: 'prk', cliques: 50, leads: 0 },
        { termo: 'x', cliques: 0 },
      ];
      const b = barrasPalavras(p, '#000');
      expect(b.campo).toBe('leads');
      expect(b.linhas.map(l => l.key)).toEqual(['lasik']);
      expect(b.linhas[0].sub).toMatch(/90/);
      const c = barrasPalavras(
        p.map(x => ({ ...x, leads: 0 })),
        '#000'
      );
      expect(c.linhas.map(l => l.key)).toEqual(['prk', 'lasik']);
      expect(c.linhas[0].melhor).toBe(true);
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
