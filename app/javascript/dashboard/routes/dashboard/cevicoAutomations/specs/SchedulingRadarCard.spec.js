import { mount, flushPromises } from '@vue/test-utils';
import SchedulingRadarCard from '../SchedulingRadarCard.vue';
import CrmAPI from 'dashboard/api/crm';

// 📡 item 434: cartão de configuração do radar do agendamento (só administrador mexe)
vi.mock('dashboard/api/crm', () => ({
  default: {
    getSchedulingWatch: vi.fn(),
    updateSchedulingRadar: vi.fn(),
    runSchedulingRadarPass: vi.fn(),
  },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const payload = (config = {}, over = {}, radarOver = {}) => ({
  can_configure: true,
  radar: {
    config: {
      enabled: false,
      mode: 'sombra',
      times: ['08:00', '11:00', '14:00', '18:00'],
      weekend: false,
      stage_ids: null,
      no_card: true,
      model: 'gpt-6-luna',
      template: 'retomar_agendamento',
      days: 7,
      quiet_minutes: 45,
      team_hours: 3,
      resumes_per_day: 1,
      messages_per_inbox: 30,
      bookings_per_day: 15,
      templates_per_pass: 5,
      template_days: 7,
      reads_per_pass: 200,
      ...config,
    },
    agent_live: true,
    stages: [
      { slot: 'sem_card', name: 'Sem card ainda (contato novo)', on: true },
      { slot: '1', name: 'Novos Contatos', on: true },
      { slot: '2', name: 'Envio de Orçamento', on: true },
    ],
    inboxes: [
      {
        id: 1,
        name: 'GOOGLE',
        template_ok: true,
        template_body: 'Oi, {{1}}! Aqui é o Guilherme, da CEVICO.',
      },
      {
        id: 6,
        name: 'ORGÂNICO',
        template_ok: false,
        template_note:
          'o modelo retomar_agendamento não está aprovado nesta caixa',
      },
    ],
    models: [
      { value: 'gpt-6-luna', label: 'GPT-6 Luna', hint: 'o mais barato' },
      { value: 'gpt-6.1-terra', label: 'GPT-6.1 Terra' },
    ],
    passes: [],
    ...radarOver,
  },
  ...over,
});

const build = async data => {
  CrmAPI.getSchedulingWatch.mockResolvedValue({ data });
  const wrapper = mount(SchedulingRadarCard, {
    global: { stubs: { Spinner: true } },
  });
  await flushPromises();
  return wrapper;
};

describe('SchedulingRadarCard', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    CrmAPI.updateSchedulingRadar.mockImplementation(async patch => ({
      data: payload(patch),
    }));
  });

  it('chega desligado e mostra os três modos; sombra e ativo gravam ligado + modo', async () => {
    const wrapper = await build(payload());
    expect(wrapper.find('.radar-state').text()).toBe('desligado');
    const modes = wrapper.findAll('.radar-mode');
    expect(modes.map(m => m.text().split(' ')[0])).toEqual([
      'Desligado',
      'Sombra',
      'Ativo',
    ]);
    expect(modes[1].text()).toContain('Não envia mensagem');

    await modes[1].trigger('click');
    expect(CrmAPI.updateSchedulingRadar).toHaveBeenLastCalledWith({
      enabled: true,
      mode: 'sombra',
    });
    await flushPromises();
    expect(wrapper.find('.radar-state').text()).toBe('sombra');

    await wrapper.findAll('.radar-mode')[2].trigger('click');
    expect(CrmAPI.updateSchedulingRadar).toHaveBeenLastCalledWith({
      enabled: true,
      mode: 'ativo',
    });
    await flushPromises();
    await wrapper.findAll('.radar-mode')[0].trigger('click');
    expect(CrmAPI.updateSchedulingRadar).toHaveBeenLastCalledWith({
      enabled: false,
    });
  });

  it('grava horários, fim de semana, colunas e limites', async () => {
    const wrapper = await build(payload({ enabled: true }));
    expect(wrapper.find('.radar-times-now').text()).toContain(
      '08:00 · 11:00 · 14:00 · 18:00'
    );

    await wrapper.find('.radar-times').setValue('9:00, 13:30');
    const gravar = wrapper
      .findAll('button')
      .find(b => b.text() === 'Gravar' && !b.attributes('disabled'));
    await gravar.trigger('click');
    expect(CrmAPI.updateSchedulingRadar).toHaveBeenLastCalledWith({
      times: ['9:00', '13:30'],
    });
    await flushPromises();

    await wrapper.find('.radar-weekend').trigger('click');
    expect(CrmAPI.updateSchedulingRadar).toHaveBeenLastCalledWith({
      weekend: true,
    });
    await flushPromises();

    // tirar "Novos Contatos" deixa só a coluna 2; "sem card" tem chave própria
    const stages = wrapper.findAll('.radar-stage');
    await stages[1].trigger('click');
    expect(CrmAPI.updateSchedulingRadar).toHaveBeenLastCalledWith({
      stage_ids: [2],
    });
    await flushPromises();
    await wrapper.findAll('.radar-stage')[0].trigger('click');
    expect(CrmAPI.updateSchedulingRadar).toHaveBeenLastCalledWith({
      no_card: false,
    });
    await flushPromises();

    const limit = wrapper
      .findAll('.radar-limit')
      .find(b => b.text() === '14 dias');
    await limit.trigger('click');
    expect(CrmAPI.updateSchedulingRadar).toHaveBeenLastCalledWith({ days: 14 });
  });

  it('mostra por caixa se a mensagem modelo está aprovada', async () => {
    const wrapper = await build(payload());
    const inboxes = wrapper.findAll('.radar-inbox');
    expect(inboxes[0].text()).toContain('GOOGLE');
    expect(inboxes[0].text()).toContain('aprovado');
    expect(inboxes[1].text()).toContain('não está aprovado nesta caixa');
  });

  it('avisa quando está ativo e o Atendente não está ao vivo', async () => {
    const off = await build(
      payload({ enabled: true, mode: 'ativo' }, {}, { agent_live: false })
    );
    expect(off.find('.radar-agent-off').exists()).toBe(true);
    const on = await build(payload({ enabled: true, mode: 'ativo' }));
    expect(on.find('.radar-agent-off').exists()).toBe(false);
  });

  it('placar das passadas e "Passar agora" só com o radar ligado', async () => {
    const passes = [
      {
        slot: '2026-11-30 11:00',
        mode: 'sombra',
        status: 'ok',
        lidas: 42,
        agendar: 2,
        retomadas: 9,
        encerradas: 4,
        adiadas: 6,
        equipe: 3,
        sem_acao: 18,
        custo: 0.0213,
        puladas: { conversa_andando: 5, ja_tratada: 30 },
      },
    ];
    const off = await build(payload({}, {}, { passes }));
    const pass = off.find('.radar-pass').text();
    expect(pass).toContain('30/11 11:00');
    expect(pass).toContain('sombra');
    expect(pass).toContain('42 lidas');
    expect(pass).toContain('2 para agendar');
    expect(pass).toContain('35 fora da leitura');
    expect(pass).toContain('US$ 0.021');
    expect(off.find('.radar-run').attributes('disabled')).toBeDefined();

    CrmAPI.runSchedulingRadarPass.mockResolvedValue({ data: { queued: true } });
    const on = await build(payload({ enabled: true }, {}, { passes }));
    await on.find('.radar-run').trigger('click');
    expect(CrmAPI.runSchedulingRadarPass).toHaveBeenCalled();
  });

  it('quem não é administrador só vê: nada grava', async () => {
    const wrapper = await build(payload({}, { can_configure: false }));
    expect(wrapper.text()).toContain('Só administrador muda');
    await wrapper.findAll('.radar-mode')[1].trigger('click');
    expect(CrmAPI.updateSchedulingRadar).not.toHaveBeenCalled();
    expect(wrapper.find('.radar-run').exists()).toBe(false);
  });
});
