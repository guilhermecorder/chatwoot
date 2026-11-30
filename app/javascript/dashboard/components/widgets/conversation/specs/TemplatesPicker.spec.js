import { ref } from 'vue';
import { mount } from '@vue/test-utils';
import TemplatesPicker from '../WhatsappTemplates/TemplatesPicker.vue';
import { useFunctionGetter, useStore } from 'dashboard/composables/store';

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/store', () => ({
  useFunctionGetter: vi.fn(),
  useStore: vi.fn(),
}));

const tpl = (name, body) => ({
  id: name,
  name,
  language: 'pt_BR',
  category: 'UTILITY',
  components: [{ type: 'BODY', text: body }],
});
const TEMPLATES = [
  tpl('antecipar_consulta_1_dia', 'Surgiu uma vaga amanhã.'),
  tpl('antecipar_consulta_2_dias', 'Surgiu uma vaga em dois dias.'),
  tpl('confirmacao_consulta_paulista', 'Confirma a sua consulta?'),
  tpl('nfe_envio', 'Segue a sua nota fiscal.'),
];

// o nome leva um espaço invisível depois de cada "_" (quebra de linha no celular)
const names = w =>
  w
    .findAll('[data-test="modelo-nome"]')
    .map(n => n.text().replaceAll('\u200b', ''));

// 🪗 item 432: a janela "Templates do Whatsapp" (conversa, CRM, robôs) em sanfona por grupo
describe('TemplatesPicker em sanfona (item 432)', () => {
  let dispatch;
  const factory = (templates = TEMPLATES) => {
    dispatch = vi.fn().mockResolvedValue();
    vi.mocked(useFunctionGetter).mockReturnValue(ref(templates));
    vi.mocked(useStore).mockReturnValue({ dispatch });
    return mount(TemplatesPicker, {
      props: { inboxId: 5 },
      global: { stubs: { FluentIcon: true, Icon: true } },
      attachTo: document.body,
    });
  };

  afterEach(() => {
    document.body.innerHTML = '';
  });

  it('abre mostrando os grupos recolhidos, sem o texto de nenhum modelo', () => {
    const w = factory();
    expect(w.findAll('[data-test="grupo-nome"]').map(h => h.text())).toEqual([
      'Antecipar consulta',
      'Confirmação de consulta',
      'Avisos',
    ]);
    expect(w.findAll('[data-test="grupo-total"]').map(h => h.text())).toEqual([
      '2',
      '1',
      '1',
    ]);
    expect(names(w)).toEqual([]);
    expect(w.text()).not.toContain('Surgiu uma vaga');
    w.unmount();
  });

  it('abrir o grupo, abrir o modelo e usar: devolve o modelo escolhido', async () => {
    const w = factory();
    await w
      .find('[data-test="grupo-antecipar"] [data-test="grupo-cabecalho"]')
      .trigger('click');
    expect(names(w)).toEqual([
      'antecipar_consulta_1_dia',
      'antecipar_consulta_2_dias',
    ]);
    // só o nome ainda não escolhe nada
    await w.findAll('[data-test="modelo-nome"]')[1].trigger('click');
    expect(w.emitted('onSelect')).toBeUndefined();
    expect(w.find('[data-test="modelo-texto"]').text()).toBe(
      'Surgiu uma vaga em dois dias.'
    );
    await w.find('[data-test="modelo-usar"]').trigger('click');
    expect(w.emitted('onSelect')).toHaveLength(1);
    expect(w.emitted('onSelect')[0][0]).toEqual(TEMPLATES[1]);
    w.unmount();
  });

  it('a busca continua funcionando: grupos com resultado abertos; pelo nome e pelo texto', async () => {
    const w = factory();
    const search = w.find('input[type="search"]');
    await search.setValue('consulta');
    expect(names(w)).toEqual([
      'antecipar_consulta_1_dia',
      'antecipar_consulta_2_dias',
      'confirmacao_consulta_paulista',
    ]);
    expect(w.find('[data-test="grupo-avisos"]').exists()).toBe(false);
    await search.setValue('nota fiscal');
    expect(names(w)).toEqual(['nfe_envio']);
    await search.setValue('não tem esse');
    expect(w.find('[data-test="modelos-sanfona"]').exists()).toBe(false);
    expect(w.text()).toContain('WHATSAPP_TEMPLATES.PICKER.NO_TEMPLATES_FOUND');
    await search.setValue('');
    expect(names(w)).toEqual([]);
    expect(w.findAll('[data-test="grupo-cabecalho"]')).toHaveLength(3);
    w.unmount();
  });

  it('sem modelos: o aviso de sincronizar; a lista rola dentro da janela', () => {
    const w = factory([]);
    expect(w.text()).toContain(
      'WHATSAPP_TEMPLATES.PICKER.NO_TEMPLATES_AVAILABLE'
    );
    expect(w.find('[data-test="modelos-lista"]').classes()).toContain(
      'overflow-y-auto'
    );
    w.unmount();
  });

  it('o botão de atualizar continua sincronizando os modelos da caixa', async () => {
    const w = factory();
    await w.find('button[title]').trigger('click');
    expect(dispatch).toHaveBeenCalledWith('inboxes/syncTemplates', 5);
    w.unmount();
  });
});
