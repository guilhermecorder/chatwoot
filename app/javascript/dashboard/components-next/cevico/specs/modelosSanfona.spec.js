import { mount } from '@vue/test-utils';
import ModelosSanfona from '../conversas/ModelosSanfona.vue';

const VAR_1 = '{{1}}';
const tpl = (name, body, extra = {}) => ({
  id: name,
  name,
  language: 'pt_BR',
  category: 'UTILITY',
  components: [{ type: 'BODY', text: body }],
  ...extra,
});

const TEMPLATES = [
  tpl('antecipar_consulta_1_dia', `Olá ${VAR_1}, surgiu uma vaga amanhã.`, {
    category: 'MARKETING',
    components: [
      { type: 'HEADER', format: 'TEXT', text: 'Vaga antes do previsto' },
      { type: 'BODY', text: `Olá ${VAR_1}, surgiu uma vaga amanhã.` },
      { type: 'FOOTER', text: 'CEVICO' },
      {
        type: 'BUTTONS',
        buttons: [
          { type: 'QUICK_REPLY', text: 'Quero antecipar' },
          { type: 'QUICK_REPLY', text: 'Prefiro manter' },
        ],
      },
    ],
  }),
  tpl('antecipar_consulta_2_dias', 'Surgiu uma vaga em dois dias.'),
  tpl('confirmacao_consulta_paulista', 'Confirma a sua consulta na Paulista?'),
  tpl('lembrete_consulta_dia', 'Sua consulta é hoje.'),
  tpl('hello_world', 'Hello World'),
];

const factory = (props = {}) =>
  mount(ModelosSanfona, {
    props: { templates: TEMPLATES, ...props },
    attachTo: document.body,
  });

const group = (w, key) => w.find(`[data-test="grupo-${key}"]`);
// o nome leva um espaço invisível depois de cada "_" (quebra de linha no celular)
const names = w =>
  w
    .findAll('[data-test="modelo-nome"]')
    .map(n => n.text().replaceAll('\u200b', ''));
// "Antecipar consulta · 2" = nome do grupo e quantidade de modelos
const headOf = h =>
  `${h.find('[data-test="grupo-nome"]').text()} · ${h.find('[data-test="grupo-total"]').text()}`;

// 🪗 item 432: a janela de modelos em sanfona por grupo
describe('ModelosSanfona (item 432)', () => {
  afterEach(() => {
    document.body.innerHTML = '';
  });

  it('começa só com os grupos: nome, quantidade e tudo recolhido', () => {
    const w = factory();
    const heads = w.findAll('[data-test="grupo-cabecalho"]');
    expect(heads.map(headOf)).toEqual([
      'Antecipar consulta · 2',
      'Confirmação de consulta · 1',
      'Lembretes · 1',
      'Outros · 1',
    ]);
    heads.forEach(h => expect(h.attributes('aria-expanded')).toBe('false'));
    expect(w.findAll('[data-test="modelo-nome"]')).toHaveLength(0);
    expect(w.text()).not.toContain('surgiu uma vaga');
    w.unmount();
  });

  it('abrir o grupo mostra só os NOMES dos modelos (sem o texto)', async () => {
    const w = factory();
    await group(w, 'antecipar')
      .find('[data-test="grupo-cabecalho"]')
      .trigger('click');
    expect(names(w)).toEqual([
      'antecipar_consulta_1_dia',
      'antecipar_consulta_2_dias',
    ]);
    expect(w.findAll('[data-test="modelo-detalhe"]')).toHaveLength(0);
    expect(w.text()).not.toContain('surgiu uma vaga');
    // fechar o grupo esconde de novo
    await group(w, 'antecipar')
      .find('[data-test="grupo-cabecalho"]')
      .trigger('click');
    expect(names(w)).toEqual([]);
    w.unmount();
  });

  it('clicar no nome abre ali o texto, os botões e a categoria, com o botão de usar', async () => {
    const w = factory();
    await group(w, 'antecipar')
      .find('[data-test="grupo-cabecalho"]')
      .trigger('click');
    await w.findAll('[data-test="modelo-nome"]')[0].trigger('click');
    const detail = w.find('[data-test="modelo-detalhe"]');
    expect(detail.find('[data-test="modelo-cabecalho"]').text()).toBe(
      'Vaga antes do previsto'
    );
    expect(detail.find('[data-test="modelo-texto"]').text()).toBe(
      `Olá ${VAR_1}, surgiu uma vaga amanhã.`
    );
    expect(detail.find('[data-test="modelo-botoes"]').text()).toContain(
      'Quero antecipar'
    );
    expect(detail.find('[data-test="modelo-botoes"]').text()).toContain(
      'Prefiro manter'
    );
    expect(detail.text()).toContain('Categoria: Marketing');
    expect(detail.text()).toContain('Idioma: pt_BR');
    expect(detail.text()).toContain('CEVICO');
    expect(detail.find('[data-test="modelo-usar"]').text()).toBe(
      'Usar este modelo'
    );
    expect(w.emitted('select')).toBeUndefined();
    w.unmount();
  });

  it('só um modelo aberto por vez; clicar de novo fecha', async () => {
    const w = factory();
    await group(w, 'antecipar')
      .find('[data-test="grupo-cabecalho"]')
      .trigger('click');
    await group(w, 'lembretes')
      .find('[data-test="grupo-cabecalho"]')
      .trigger('click');
    const rows = () => w.findAll('[data-test="modelo-nome"]');
    await rows()[0].trigger('click');
    expect(w.findAll('[data-test="modelo-detalhe"]')).toHaveLength(1);
    await rows()[2].trigger('click'); // o do grupo Lembretes
    const open = w.findAll('[data-test="modelo-detalhe"]');
    expect(open).toHaveLength(1);
    expect(open[0].text()).toContain('Sua consulta é hoje.');
    expect(rows()[0].attributes('aria-expanded')).toBe('false');
    await rows()[2].trigger('click');
    expect(w.findAll('[data-test="modelo-detalhe"]')).toHaveLength(0);
    w.unmount();
  });

  it('"Usar este modelo" devolve o modelo inteiro', async () => {
    const w = factory();
    await group(w, 'confirmacao')
      .find('[data-test="grupo-cabecalho"]')
      .trigger('click');
    await w.find('[data-test="modelo-nome"]').trigger('click');
    await w.find('[data-test="modelo-usar"]').trigger('click');
    expect(w.emitted('select')).toHaveLength(1);
    expect(w.emitted('select')[0][0]).toEqual(TEMPLATES[2]);
    w.unmount();
  });

  it('com texto na busca, os grupos com resultado já vêm abertos', async () => {
    const found = TEMPLATES.filter(t => t.name.includes('consulta_'));
    const w = factory({ templates: found, query: 'consulta_' });
    w.findAll('[data-test="grupo-cabecalho"]').forEach(h =>
      expect(h.attributes('aria-expanded')).toBe('true')
    );
    expect(names(w)).toEqual([
      'antecipar_consulta_1_dia',
      'antecipar_consulta_2_dias',
      'confirmacao_consulta_paulista',
      'lembrete_consulta_dia',
    ]);
    expect(group(w, 'outros').exists()).toBe(false);
    // dá para recolher um grupo no meio da busca; busca nova abre de novo
    await group(w, 'antecipar')
      .find('[data-test="grupo-cabecalho"]')
      .trigger('click');
    expect(names(w)).toHaveLength(2);
    await w.setProps({ query: 'consulta' });
    expect(names(w)).toHaveLength(4);
    // limpou a busca: volta a lista inteira, recolhida
    await w.setProps({ templates: TEMPLATES, query: '' });
    expect(names(w)).toHaveLength(0);
    expect(w.findAll('[data-test="grupo-cabecalho"]')).toHaveLength(4);
    w.unmount();
  });

  it('um grupo só já vem aberto; nome bonito quando pedido', () => {
    const w = factory({ templates: [TEMPLATES[4]], prettyNames: true });
    expect(names(w)).toEqual(['Hello world']);
    w.unmount();
  });

  it('modelo com mídia no cabeçalho avisa o que vai junto', async () => {
    const media = tpl('campanha_refrativa3', 'Veja o vídeo.', {
      components: [
        { type: 'HEADER', format: 'VIDEO' },
        { type: 'BODY', text: 'Veja o vídeo.' },
      ],
    });
    const w = factory({ templates: [media] });
    await w.find('[data-test="modelo-nome"]').trigger('click');
    expect(w.find('[data-test="modelo-cabecalho"]').text()).toBe(
      'Vai com um vídeo no começo.'
    );
    expect(w.find('[data-test="modelo-botoes"]').exists()).toBe(false);
    w.unmount();
  });
});
