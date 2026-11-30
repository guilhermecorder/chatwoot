import { mount, flushPromises } from '@vue/test-utils';
import SchedulingWatchCard from '../SchedulingWatchCard.vue';
import CrmAPI from 'dashboard/api/crm';

// 🔎 item 433: cartão de configuração do vigia do agendamento (só administrador mexe)
vi.mock('dashboard/api/crm', () => ({
  default: { getSchedulingWatch: vi.fn(), updateSchedulingWatch: vi.fn() },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => ({
    value: [
      { id: 6, name: 'ORGÂNICO', channel_type: 'Channel::Whatsapp' },
      { id: 9, name: 'Site', channel_type: 'Channel::WebWidget' },
    ],
  }),
}));

const payload = (config = {}, over = {}) => ({
  config: {
    enabled: false,
    mode: 'lista',
    hours: 72,
    daily_cap: 15,
    notify: {
      enabled: false,
      inbox_id: null,
      template_params: {},
      message_preview: '',
      times: ['11:00', '14:00'],
      phases: {
        agendamento: { name: '', phone: '', enabled: false },
        conducao: { name: '', phone: '', enabled: false },
        cirurgia: { name: '', phone: '', enabled: false },
      },
      ...(config.notify || {}),
    },
    ...Object.fromEntries(
      Object.entries(config).filter(([k]) => k !== 'notify')
    ),
  },
  can_configure: true,
  phases: {
    agendamento: 'Do primeiro contato até a consulta',
    conducao: 'Da consulta até a indicação de cirurgia',
    cirurgia: 'Da indicação até o fim',
  },
  phase_owners: { agendamento: 'Vaneide', conducao: null, cirurgia: null },
  suggested_template: {
    name: 'aviso_equipe_pacientes_aguardando',
    language: 'pt_BR',
    category: 'UTILITY',
    body: 'Oi, {{1}}! Você tem {{2}} paciente(s) esperando para agendar no Meu Painel: {{3}}. Dá uma olhada quando puder?',
  },
  notices: [],
  ...over,
});

const build = async data => {
  CrmAPI.getSchedulingWatch.mockResolvedValue({ data });
  const wrapper = mount(SchedulingWatchCard, {
    global: {
      stubs: {
        Spinner: true,
        TemplatesPicker: { template: '<div class="picker" />' },
      },
    },
  });
  await flushPromises();
  return wrapper;
};

describe('SchedulingWatchCard', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    CrmAPI.updateSchedulingWatch.mockImplementation(async () => ({
      data: payload(),
    }));
  });

  it('vem desligado, em modo lista, 3 dias e teto de 15', async () => {
    const wrapper = await build(payload());
    expect(wrapper.find('.vigia-enabled').classes()).not.toContain(
      'cv-switch-on'
    );
    expect(wrapper.findAll('.vigia-mode')[0].classes()).toContain('cv-sub-on');
    expect(wrapper.find('.vigia-hours.cv-chip-on').text()).toBe('3 dias');
    expect(wrapper.find('.vigia-cap.cv-chip-on').text()).toBe('15');
  });

  it('liga o vigia, troca o modo, o alcance e o teto, um campo por vez', async () => {
    const wrapper = await build(payload());
    await wrapper.find('.vigia-enabled').trigger('click');
    await flushPromises();
    expect(CrmAPI.updateSchedulingWatch).toHaveBeenLastCalledWith({
      enabled: true,
    });

    await wrapper.findAll('.vigia-mode')[1].trigger('click');
    await flushPromises();
    expect(CrmAPI.updateSchedulingWatch).toHaveBeenLastCalledWith({
      mode: 'ativo',
    });

    await wrapper.findAll('.vigia-hours')[0].trigger('click');
    await flushPromises();
    expect(CrmAPI.updateSchedulingWatch).toHaveBeenLastCalledWith({
      hours: 24,
    });

    await wrapper.findAll('.vigia-cap')[0].trigger('click');
    await flushPromises();
    expect(CrmAPI.updateSchedulingWatch).toHaveBeenLastCalledWith({
      daily_cap: 5,
    });
  });

  it('aviso: só caixas de WhatsApp; trocar a caixa solta o modelo', async () => {
    const wrapper = await build(payload());
    const options = wrapper.findAll('.vigia-inbox option').map(o => o.text());
    expect(options).toEqual(['Nenhuma (não envia)', 'ORGÂNICO']);

    await wrapper.find('.vigia-inbox').setValue('6');
    await flushPromises();
    expect(CrmAPI.updateSchedulingWatch).toHaveBeenLastCalledWith({
      notify: { inbox_id: 6, template_params: {}, message_preview: '' },
    });
  });

  it('aviso: o modelo sugerido entra com um toque (nome, idioma, categoria e corpo)', async () => {
    const semCaixa = await build(payload());
    expect(
      semCaixa.find('.vigia-suggested').attributes('disabled')
    ).toBeDefined();

    const wrapper = await build(payload({ notify: { inbox_id: 6 } }));
    expect(wrapper.text()).toContain('Sem modelo: o aviso não envia.');
    await wrapper.find('.vigia-suggested').trigger('click');
    await flushPromises();
    expect(CrmAPI.updateSchedulingWatch).toHaveBeenLastCalledWith({
      notify: {
        template_params: {
          name: 'aviso_equipe_pacientes_aguardando',
          language: 'pt_BR',
          category: 'UTILITY',
        },
        message_preview: expect.stringContaining('Oi, {{1}}!'),
      },
    });
  });

  it('aviso: grava horários e a linha de cada fase (nome, telefone, ligado)', async () => {
    const wrapper = await build(payload());
    expect(wrapper.findAll('.vigia-phase')).toHaveLength(3);
    expect(wrapper.text()).toContain('painel de Vaneide');
    // nenhum telefone de verdade escrito na tela: só o formato
    expect(wrapper.find('.vigia-phase-phone').attributes('placeholder')).toBe(
      '+55 11 9XXXX-XXXX'
    );

    await wrapper.find('.vigia-times').setValue('10:30, 15:00');
    await wrapper
      .findAll('button')
      .filter(b => b.text() === 'Gravar')[0]
      .trigger('click');
    await flushPromises();
    expect(CrmAPI.updateSchedulingWatch).toHaveBeenLastCalledWith({
      notify: { times: ['10:30', '15:00'] },
    });

    await wrapper.find('.vigia-phase-name').setValue('Vaneide');
    await wrapper.find('.vigia-phase-phone').setValue('+55 11 90000-1111');
    await wrapper
      .findAll('.vigia-phase')[0]
      .findAll('button')
      .find(b => b.text() === 'Gravar')
      .trigger('click');
    await flushPromises();
    expect(CrmAPI.updateSchedulingWatch).toHaveBeenLastCalledWith({
      notify: {
        phases: {
          agendamento: { name: 'Vaneide', phone: '+55 11 90000-1111' },
        },
      },
    });

    await wrapper.findAll('.vigia-phase .cv-switch')[0].trigger('click');
    await flushPromises();
    expect(CrmAPI.updateSchedulingWatch).toHaveBeenLastCalledWith({
      notify: { phases: { agendamento: { enabled: true } } },
    });
  });

  it('quem não é administrador vê tudo travado e sem campos de telefone', async () => {
    const wrapper = await build(payload({}, { can_configure: false }));
    expect(wrapper.text()).toContain(
      'Só administrador muda esta configuração.'
    );
    expect(wrapper.find('.vigia-phase-phone').exists()).toBe(false);
    await wrapper.find('.vigia-enabled').trigger('click');
    await flushPromises();
    expect(CrmAPI.updateSchedulingWatch).not.toHaveBeenCalled();
  });

  it('mostra os últimos avisos com o motivo de quando não saiu', async () => {
    const wrapper = await build(
      payload(
        {},
        {
          notices: [
            {
              key: '2026-11-30 14:00|agendamento',
              status: 'enviado',
              count: 3,
            },
            {
              key: '2026-11-30 11:00|agendamento',
              status: 'pulou',
              reason: 'sem mensagem modelo escolhida para o aviso',
            },
          ],
        }
      )
    );
    const text = wrapper.text();
    expect(text).toContain('2026-11-30 14:00 · agendamento');
    expect(text).toContain('enviado');
    expect(text).toContain('(3 em aberto)');
    expect(text).toContain('não saiu: sem mensagem modelo');
  });
});
