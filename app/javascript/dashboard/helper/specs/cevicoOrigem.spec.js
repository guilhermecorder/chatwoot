import {
  FONTES_ORIGEM,
  CORES_CAIXAS,
  chaveOrigem,
  temOrigem,
  montarOrigem,
  montarTaxaOrigem,
  taxasDaGavetaOrigem,
  taxasDoBlocoOrigem,
  gradienteDe,
} from '../cevicoOrigem';

// 🧭 item 446: a resposta de crm/acquisition/origin, no formato do contrato
const FONTES = [
  { key: 'google_ads', label: 'Google anúncio' },
  { key: 'meta_ads', label: 'Meta anúncio' },
  { key: 'instagram_organico', label: 'Instagram orgânico' },
  { key: 'google_organico', label: 'Google orgânico' },
  { key: 'outros', label: 'Outros' },
];
const f = (valor, anterior) => ({ valor, anterior });
const origem = {
  periodo: { since: '2026-11-01', until: '2026-11-30', rotulo: '1–30 nov' },
  fontes: FONTES,
  etapas: {
    chegaram: {
      total: 66,
      anterior: 179,
      fontes: {
        google_ads: f(20, 50),
        meta_ads: f(30, 100),
        instagram_organico: f(6, 9),
        google_organico: f(0, 0),
        outros: f(10, 20),
      },
      caixas: [
        { key: '12', label: 'GOOGLE', valor: 18, anterior: 40 },
        { key: '5', label: 'INSTAGRAM', valor: 40, anterior: 120 },
        { key: '9', label: 'SITE', valor: 8, anterior: 19 },
      ],
    },
    agendaram: {
      total: 12,
      anterior: 20,
      fontes: {
        google_ads: f(8, 10),
        meta_ads: f(3, 8),
        instagram_organico: f(0, 1),
        google_organico: f(0, 0),
        outros: f(1, 1),
      },
      caixas: [
        { key: '12', label: 'GOOGLE', valor: 7, anterior: 9 },
        { key: '5', label: 'INSTAGRAM', valor: 5, anterior: 11 },
      ],
    },
    compareceram: {
      total: 6,
      anterior: 8,
      fontes: { google_ads: f(4, 5), meta_ads: f(2, 3) },
      caixas: [],
    },
    faltaram: {
      total: 2,
      anterior: 2,
      fontes: { google_ads: f(1, 1), meta_ads: f(1, 1) },
      caixas: [],
    },
    compareceram_av: {
      total: 5,
      anterior: 7,
      fontes: { google_ads: f(3, 4), meta_ads: f(2, 3) },
      caixas: [],
    },
  },
};

describe('cevicoOrigem (item 446)', () => {
  it('tem as 5 fontes com cor, ícone e palavra', () => {
    expect(Object.keys(FONTES_ORIGEM)).toEqual(FONTES.map(x => x.key));
    Object.values(FONTES_ORIGEM).forEach(x => {
      expect(x.rotulo).toBeTruthy();
      expect(x.icone).toMatch(/^i-lucide-/);
      expect(x.cor).toMatch(/^#[0-9a-f]{6}$/i);
    });
  });

  it('liga os quadrinhos às etapas do origin', () => {
    expect(chaveOrigem('chegaram')).toBe('chegaram');
    expect(chaveOrigem('confirmaram_av')).toBe('confirmaram_av');
    expect(chaveOrigem('compareceram_av')).toBe('compareceram_av');
    expect(chaveOrigem('faltaram_av')).toBe('faltaram_av');
    expect(chaveOrigem('marcadas')).toBeNull();
  });

  it('temOrigem: só com etapas', () => {
    expect(temOrigem(null)).toBe(false);
    expect(temOrigem({})).toBe(false);
    expect(temOrigem(origem)).toBe(true);
  });

  describe('montarOrigem', () => {
    it('por fonte: do maior para o menor, zerados no fim, parte do total', () => {
      const o = montarOrigem(origem, 'chegaram');
      expect(o.total).toBe(66);
      expect(o.anterior).toBe(179);
      expect(o.linhas.map(l => l.key)).toEqual([
        'meta_ads',
        'google_ads',
        'outros',
        'instagram_organico',
        'google_organico',
      ]);
      const meta = o.linhas[0];
      expect(meta.rotulo).toBe('Meta anúncio');
      expect(meta.icone).toBe('i-lucide-megaphone');
      expect(meta.parte).toBeCloseTo((30 / 66) * 100);
      // a maior barra (antes: 100) é a régua
      expect(meta.larguraAntes).toBe(100);
      expect(meta.largura).toBe(30);
      expect(meta.variacao).toEqual({ sentido: 'desce', pct: 70 });
      const zero = o.linhas[4];
      expect(zero.zero).toBe(true);
      expect(zero.largura).toBe(0);
      expect(o.vazio).toBe(false);
    });

    it('fonte que não veio na etapa entra zerada', () => {
      const o = montarOrigem(origem, 'compareceram_av');
      expect(o.linhas).toHaveLength(5);
      expect(o.linhas.filter(l => l.zero)).toHaveLength(3);
    });

    it('por caixa: rótulo do servidor, ícone de caixa, cor por posição', () => {
      const o = montarOrigem(origem, 'chegaram', 'caixa');
      expect(o.linhas.map(l => l.rotulo)).toEqual([
        'INSTAGRAM',
        'GOOGLE',
        'SITE',
      ]);
      expect(o.linhas[0].icone).toBe('i-lucide-inbox');
      expect(o.linhas.find(l => l.key === '12').cor).toBe(CORES_CAIXAS[0]);
      expect(o.linhas.reduce((s, l) => s + l.parte, 0)).toBeCloseTo(100);
    });

    it('caixa vazia agora e antes some; etapa sem caixas = lista vazia', () => {
      const o = montarOrigem(origem, 'compareceram', 'caixa');
      expect(o.linhas).toEqual([]);
      expect(o.vazio).toBe(true);
    });

    it('etapa ausente ou resposta ruim = null', () => {
      expect(montarOrigem(origem, 'operaram')).toBeNull();
      expect(montarOrigem(null, 'chegaram')).toBeNull();
      expect(montarOrigem({ etapas: null }, 'chegaram')).toBeNull();
    });

    it('fonte nova do servidor entra no fim, com cor calma', () => {
      const comTiktok = {
        fontes: [...FONTES, { key: 'tiktok', label: 'TikTok' }],
        etapas: {
          chegaram: { total: 3, anterior: 0, fontes: { tiktok: f(3, 0) } },
        },
      };
      const o = montarOrigem(comTiktok, 'chegaram');
      expect(o.linhas[0].key).toBe('tiktok');
      expect(o.linhas[0].rotulo).toBe('TikTok');
      expect(o.linhas[0].icone).toBe('i-lucide-circle-dot');
      expect(o.linhas[0].parte).toBe(100);
    });
  });

  describe('montarTaxaOrigem', () => {
    it('a taxa de cada fonte com x de y; sem base no fim', () => {
      const t = montarTaxaOrigem(origem, 'chegaram', 'agendaram');
      // empate em 10%: a fonte com mais gente vem antes
      expect(t.linhas.map(l => l.key)).toEqual([
        'google_ads',
        'meta_ads',
        'outros',
        'instagram_organico',
        'google_organico',
      ]);
      const g = t.linhas[0];
      expect(g.de).toBe(20);
      expect(g.para).toBe(8);
      expect(g.atual).toBeCloseTo(40);
      expect(g.anterior).toBeCloseTo(20);
      expect(g.largura).toBeCloseTo(40);
      expect(g.variacao).toEqual({ sentido: 'sobe', pontos: 20 });
      const semBase = t.linhas[4];
      expect(semBase.semBase).toBe(true);
      expect(semBase.atual).toBeNull();
      expect(t.geral).toBeCloseTo((12 / 66) * 100);
    });

    it('de como lista soma (vieram ÷ vieram + faltaram)', () => {
      const t = montarTaxaOrigem(
        origem,
        ['compareceram', 'faltaram'],
        'compareceram'
      );
      const g = t.linhas.find(l => l.key === 'google_ads');
      expect(g.de).toBe(5);
      expect(g.atual).toBeCloseTo(80);
    });

    it('por caixa liga as caixas pela chave', () => {
      const t = montarTaxaOrigem(origem, 'chegaram', 'agendaram', 'caixa');
      const google = t.linhas.find(l => l.key === '12');
      expect(google.atual).toBeCloseTo((7 / 18) * 100);
      const site = t.linhas.find(l => l.key === '9');
      expect(site.para).toBe(0);
      expect(site.atual).toBe(0);
    });

    it('passou de 100%: a barra fica cheia', () => {
      const o = {
        etapas: {
          chegaram: { fontes: { meta_ads: f(2, 0) } },
          agendaram: { fontes: { meta_ads: f(3, 0) } },
        },
      };
      const t = montarTaxaOrigem(o, 'chegaram', 'agendaram');
      expect(t.linhas[0].atual).toBeCloseTo(150);
      expect(t.linhas[0].largura).toBe(100);
    });

    it('falta uma etapa = null', () => {
      expect(montarTaxaOrigem(origem, 'chegaram', 'operaram')).toBeNull();
    });
  });

  describe('quais taxas cada gaveta mostra', () => {
    it('quadrinho: as taxas dos anéis que dá para montar', () => {
      expect(taxasDaGavetaOrigem('aquisicao', 'chegaram')).toEqual([
        {
          chave: 'chegaram-orcamento',
          rotulo: 'Contato → orçamento',
          de: 'chegaram',
          para: 'orcamento',
        },
        // item 451: "Chegaram → conversaram" saiu (as conversas passam do
        // número de contatos, dava mais de 100%)
        {
          chave: 'chegaram-agendaram',
          rotulo: 'Contato → agendou',
          de: 'chegaram',
          para: 'agendaram',
        },
      ]);
    });

    // item 449: a confirmação sobre o total agora tem origem (avaliacoes_av)
    it('a turma do orçamento fica fora; a confirmação usa as avaliações da agenda', () => {
      const orc = taxasDaGavetaOrigem('aquisicao', 'orcamento');
      // item 451: "orçamento → agendou" é conta de turma (vem do funil)
      expect(orc.map(t => t.chave)).toEqual(['chegaram-orcamento']);
      const conf = taxasDaGavetaOrigem('agendamento', 'confirmaram_av');
      // item 451: comparecimento sobre as avaliações da agenda (a conta fecha)
      expect(conf.map(t => t.rotulo)).toEqual([
        'Confirmação',
        'Comparecimento',
      ]);
      expect(conf[0].de).toBe('avaliacoes_av');
      expect(conf[1].de).toBe('avaliacoes_av');
    });

    it('gaveta sem configuração = nenhuma taxa', () => {
      expect(taxasDaGavetaOrigem('nada', 'chegaram')).toEqual([]);
    });

    it('bloco: a taxa grande primeiro, depois os passos', () => {
      expect(taxasDoBlocoOrigem('aquisicao').map(t => t.rotulo)).toEqual([
        'Chegaram → agendaram',
        'Contato → orçamento',
        'Orçamento → agendou',
      ]);
      expect(taxasDoBlocoOrigem('agendamento').map(t => t.rotulo)).toEqual([
        'Comparecimento',
        'Confirmaram',
        'Faltaram',
      ]);
      // item 451: a cirurgia segue a turma (taxasOrigemTurma, no helper do funil)
      expect(taxasDoBlocoOrigem('cirurgia')).toEqual([]);
      expect(taxasDoBlocoOrigem('nada')).toEqual([]);
    });
  });

  it('gradiente do tom claro ao forte', () => {
    expect(gradienteDe('#2563eb')).toMatch(
      /^linear-gradient\(90deg, #[0-9a-f]{6}, #2563eb\)$/
    );
  });
});
