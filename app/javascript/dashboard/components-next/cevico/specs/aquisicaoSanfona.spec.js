import { mount } from '@vue/test-utils';
import AqSecao from '../aquisicao/AqSecao.vue';
import AqVisaoGeral from '../aquisicao/AqVisaoGeral.vue';
import AqFunil from '../aquisicao/AqFunil.vue';
import {
  ETAPAS_PADRAO,
  GUARDA,
  fontesVisiveis,
  partesPadrao,
} from 'dashboard/helper/cevicoAquisicao';

// 🧭 item 448: sanfona lembrada + cartões só das fontes com dados
// 🧭 item 451: cartões por grupo com a conversão (sem "subiu/caiu"),
// motivos na "Sem origem" e o funil com o indicador escolhido
const secao = (props = {}) =>
  mount(AqSecao, {
    props: {
      id: 'teste',
      titulo: 'Visão geral',
      subtitulo: 'Uma linha.',
      ...props,
    },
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
    { key: 'outros', label: 'Sem origem' },
  ],
  etapas: ETAPAS_PADRAO,
  atividade: [{ key: 'operaram', label: 'Cirurgias no período' }],
  colunas: {
    total: {
      etapas: etapas({
        chegaram: [10, 8],
        orcamento: [6, 5],
        agendaram: [4, 2],
      }),
      taxas: { orcamento_por_contato: 60, agendamento_por_contato: 40 },
      investimento: 500,
    },
    google_ads: {
      etapas: etapas({ chegaram: [6, 5], agendaram: [3, 1] }),
      evidencias: { agendaram: { clique: 2, mensagem: 1 } },
      investimento: 300,
    },
    meta_ads: {
      etapas: etapas({ chegaram: [4, 3], agendaram: [1, 1] }),
      investimento: 200,
    },
    instagram_organico: { etapas: etapas({ chegaram: [0, 2] }) },
    outros: {
      etapas: etapas({ chegaram: [2, 1], agendaram: [1, 0] }),
      motivos: {
        agendaram: [
          {
            key: 'clinica_abriu',
            label: 'Conversa aberta pela clínica',
            valor: 1,
          },
        ],
      },
    },
  },
};
const visao = () =>
  mount(AqVisaoGeral, {
    props: {
      board: BOARD,
      fontes: fontesVisiveis(BOARD, null),
      partes: partesPadrao(),
    },
  });

describe('Meu Painel · Aquisição (item 448 → 451)', () => {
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

  it('ambiente fechado por padrão quando pedido; moldura com a cor', () => {
    const w = secao({ nivel: 3, padraoAberta: false, cor: '#7c3aed' });
    expect(w.get('section').classes()).toContain('aq-sec-n3');
    expect(w.get('section').attributes('style')).toContain('#7c3aed');
    expect(w.get('button.aq-sec-botao').attributes('aria-expanded')).toBe(
      'false'
    );
  });

  it('cartões: Resultados + só as fontes com dados; zero vira linha calma', () => {
    const w = visao();
    // item 457: cada fonte é uma sanfona (Resultados aberta) com a jornada
    const nomes = w.findAll('.aq-vg-cartoes .aq-sec-titulo').map(n => n.text());
    expect(nomes).toEqual([
      'Resultados',
      'Google anúncio',
      'Meta anúncio',
      'Sem origem',
    ]);
    expect(w.text()).toContain('Sem dados no período: Instagram orgânico.');
    const chips = w.findAll('.aq-vg-fontes .aq-chip');
    expect(chips).toHaveLength(4);
    expect(chips[2].attributes('aria-pressed')).toBe('false');
  });

  it('a conversão no lugar do "subiu/caiu"; sem barra', () => {
    const w = visao();
    const total = w.findAll('.aq-vg-cartoes .aq-sec')[0];
    expect(total.text()).toContain('60% dos contatos');
    // item 457: 4 quadros + o cartão azul da conversão do bloco
    expect(total.findAll('.aq-bl-conv').length).toBeGreaterThan(0);
    expect(total.text()).toContain('de quem chegou, agendou');
    expect(w.text()).not.toMatch(/subiu|caiu/);
    expect(w.find('.aq-fn-trilho').exists()).toBe(false);
  });

  it('evidências na fonte e motivos na "Sem origem"', async () => {
    const w = visao();
    const google = w.findAll('.aq-vg-cartoes .aq-sec')[1];
    expect(google.text()).toContain('clique 2');
    expect(google.text()).toContain('mensagem do anúncio 1');
    const ajuda = google.get('button.aq-jo-ajuda');
    expect(ajuda.attributes('aria-expanded')).toBe('false');
    await ajuda.trigger('click');
    expect(google.text()).toContain('Clique: veio do anúncio');
    const outros = w.findAll('.aq-vg-cartoes .aq-sec')[3];
    expect(outros.text()).toContain('Por que sem origem');
    expect(outros.text()).toContain('Conversa aberta pela clínica');
  });

  it('tocar no chip pede para pôr/tirar a fonte', async () => {
    const w = visao();
    await w.findAll('.aq-vg-fontes .aq-chip')[1].trigger('click');
    expect(w.emitted('alternarFonte')[0][0].key).toBe('meta_ads');
  });

  it('funil: escolhe o indicador e compara as fontes em colunas', async () => {
    const fontes = fontesVisiveis(BOARD, null).filter(f => f.visivel);
    const w = mount(AqFunil, { props: { board: BOARD, fontes } });
    expect(w.findAll('.aq-fn-col')).toHaveLength(3);
    const ligado = () =>
      w.findAll('.aq-fn-chips .aq-chip[aria-pressed="true"]');
    expect(ligado()).toHaveLength(1);
    expect(ligado()[0].text()).toContain('Agendamento');
    const novos = w
      .findAll('.aq-fn-chips .aq-chip')
      .find(b => b.text().includes('Novos contatos'));
    await novos.trigger('click');
    expect(ligado()[0].text()).toContain('Novos contatos');
    expect(w.get('.aq-fn-total').text()).toContain('10');
  });
});
