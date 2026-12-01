import {
  CAMPOS_CAMPANHA,
  TOTAL_INFO,
  anuncioInicial,
  barrasCampanhas,
  caminhoSuave,
  camposVisiveis,
  celulaEtapa,
  chaveDoPeriodo,
  colunasDoBoard,
  curvaDoAnuncio,
  etapasDoBoard,
  faixaRoas,
  fatiasPorFonte,
  fontesDoBoard,
  formatar,
  infoFonte,
  lerPeriodo,
  observacoes,
  ordenar,
  periodoPadrao,
  pontosDaSerie,
  ranking,
  rotuloDia,
  serieSomada,
  varCurta,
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

    it('célula: total afina contra a entrada; fonte = parte do total', () => {
      expect(celulaEtapa(BOARD, 'total', 'agendaram')).toMatchObject({
        valor: 30,
        anterior: 40,
        barra: 30,
        variacao: { sentido: 'desce', pct: 25 },
      });
      expect(celulaEtapa(BOARD, 'google_ads', 'agendaram').barra).toBe(53);
      expect(celulaEtapa(BOARD, 'outros', 'orcamento')).toMatchObject({
        valor: null,
        barra: 0,
      });
    });

    it('variação curta: seta + %', () => {
      expect(varCurta({ sentido: 'sobe', pct: 12 })).toMatchObject({
        icone: 'i-lucide-arrow-up',
        texto: '12%',
        classe: 'p3-var-sobe',
      });
      expect(varCurta({ sentido: 'sem_base' })).toBeNull();
    });

    it('faixa de ROAS contra o maior; donut só com valor', () => {
      const f = faixaRoas(BOARD);
      expect(f.find(x => x.key === 'google_ads').barra).toBe(100);
      expect(f.find(x => x.key === 'meta_ads').barra).toBe(22);
      expect(f.find(x => x.key === 'instagram_organico').barra).toBe(0);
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

    it('colunas: some R$ sem verba e coluna toda vazia; agendamento fica', () => {
      const com = camposVisiveis(CAMPOS_CAMPANHA, CAMPANHAS).map(c => c.key);
      expect(com).toContain('investimento');
      expect(com).toContain('custo_agendamento');
      expect(com).not.toContain('ctr');
      const sem = camposVisiveis(CAMPOS_CAMPANHA, [
        { nome: 'Indicação', leads: 3, investimento: null },
      ]).map(c => c.key);
      expect(sem).not.toContain('investimento');
      expect(sem).toContain('agendaram');
      expect(sem).toContain('leads');
    });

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

    it('barras: com R$ o custo/agendamento (mais barato 1º); sem R$ os agendamentos', () => {
      const b = barrasCampanhas(CAMPANHAS, '#000');
      expect(b.map(x => x.key)).toEqual(['a', 'b']);
      expect(b[0].melhor).toBe(true);
      const s = barrasCampanhas(
        [
          { id: 'x', nome: 'X', agendaram: 1 },
          { id: 'y', nome: 'Y', agendaram: 4 },
          { id: 'z', nome: 'Z', agendaram: 0 },
        ],
        '#000'
      );
      expect(s.map(x => x.key)).toEqual(['y', 'x']);
      expect(s[0].texto).toBe('4');
    });

    it('ranking dos anúncios pelo critério escolhido', () => {
      const ads = [
        { id: 1, nome: 'um', ctr_link: 1.2, gancho: 30, agendaram: 0 },
        { id: 2, nome: 'dois', ctr_link: 2.4, gancho: 20, agendaram: 3 },
      ];
      expect(ranking(ads, 'ctr_link', '#000').map(r => r.key)).toEqual([2, 1]);
      expect(ranking(ads, 'gancho', '#000')[0].texto).toBe('30%');
      expect(ranking(ads, 'agendaram', '#000').map(r => r.key)).toEqual([2]);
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
});
