import { mount } from '@vue/test-utils';
import AqSecao from '../aquisicao/AqSecao.vue';
import AqVisaoGeral from '../aquisicao/AqVisaoGeral.vue';
import {
  GUARDA,
  fontesVisiveis,
  indicadoresPadrao,
} from 'dashboard/helper/cevicoAquisicao';

// 🧭 item 448: sanfona lembrada + cartões só das fontes com dados
const secao = () =>
  mount(AqSecao, {
    props: { id: 'teste', titulo: 'Visão geral', subtitulo: 'Uma linha.' },
    slots: { default: '<p class="miolo">conteúdo</p>' },
  });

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
  ],
  colunas: {
    total: {
      etapas: etapas({ chegaram: [10, 8], agendaram: [4, 2] }),
      investimento: 500,
    },
    google_ads: {
      etapas: etapas({ chegaram: [6, 5], agendaram: [3, 1] }),
      investimento: 300,
    },
    meta_ads: {
      etapas: etapas({ chegaram: [4, 3], agendaram: [1, 1] }),
      investimento: 200,
    },
    instagram_organico: { etapas: etapas({ chegaram: [0, 2] }) },
  },
};

describe('Meu Painel · Aquisição (item 448)', () => {
  afterEach(() => window.localStorage.clear());

  it('a sanfona abre, fecha e lembra', async () => {
    const w = secao();
    const botao = w.get('button.aq-sec-botao');
    expect(botao.attributes('aria-expanded')).toBe('true');
    expect(w.get('.aq-sec-corpo').isVisible()).toBe(true);
    await botao.trigger('click');
    expect(botao.attributes('aria-expanded')).toBe('false');
    expect(
      JSON.parse(window.localStorage.getItem(GUARDA.abertas))
    ).toMatchObject({ teste: false });
    // abrir de novo a tela: continua fechada
    const outra = secao();
    expect(outra.get('button.aq-sec-botao').attributes('aria-expanded')).toBe(
      'false'
    );
  });

  it('cartões: Resultados + só as fontes com dados; zero vira linha calma', () => {
    const w = mount(AqVisaoGeral, {
      props: {
        board: BOARD,
        fontes: fontesVisiveis(BOARD, null),
        indicadores: indicadoresPadrao(),
      },
    });
    const nomes = w.findAll('.aq-cf-nome').map(n => n.text());
    expect(nomes).toEqual(['Resultados', 'Google anúncio', 'Meta anúncio']);
    expect(w.text()).toContain('Sem dados no período: Instagram orgânico.');
    // os chips das 3 fontes (a sem dados começa desligada)
    const chips = w.findAll('.aq-vg-fontes .aq-chip');
    expect(chips).toHaveLength(3);
    expect(chips[2].attributes('aria-pressed')).toBe('false');
  });

  it('tocar no chip pede para pôr/tirar a fonte', async () => {
    const w = mount(AqVisaoGeral, {
      props: {
        board: BOARD,
        fontes: fontesVisiveis(BOARD, null),
        indicadores: indicadoresPadrao(),
      },
    });
    await w.findAll('.aq-vg-fontes .aq-chip')[1].trigger('click');
    expect(w.emitted('alternarFonte')[0][0].key).toBe('meta_ads');
  });
});
