import { mount, flushPromises } from '@vue/test-utils';
import QuaseAgendou from '../QuaseAgendou.vue';
import CrmAPI from 'dashboard/api/crm';

// 🔎 item 433: lista "Quase agendou" (vigia do agendamento) na tela de Agendamentos
const push = vi.fn();

vi.mock('dashboard/api/crm', () => ({
  default: {
    getSchedulingWatch: vi.fn(),
    markSchedulingWatch: vi.fn(),
    scanSchedulingWatch: vi.fn(),
  },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('vue-router', () => ({
  useRoute: () => ({ params: { accountId: 3 } }),
  useRouter: () => ({ push }),
}));

const row = (over = {}) => ({
  conversation_id: 10557,
  contact_id: 1,
  name: 'Rosani',
  inbox: 'GOOGLE',
  motivo: 'horario_recusado',
  rotulo: 'Horário recusado pelo sistema',
  tipo: 'sistema',
  resumo: 'O sistema recusou o horário e pediu outra escolha.',
  desde: new Date(Date.now() - 2 * 3600 * 1000).toISOString(),
  detectado_at: new Date().toISOString(),
  acao: 'aguardando',
  acao_rotulo: 'Aguardando',
  status: 'aberto',
  ...over,
});

const payload = (over = {}) => ({
  config: { enabled: true, mode: 'ativo', hours: 72, daily_cap: 15 },
  can_configure: true,
  rows: [row()],
  counts: {
    abertos: 1,
    abertos_hoje: 1,
    retomados: 4,
    agendaram_retomada: 2,
    tarefas: 3,
    precisa_modelo: 1,
  },
  last_run: { at: new Date().toISOString() },
  ...over,
});

const build = async data => {
  CrmAPI.getSchedulingWatch.mockResolvedValue({ data });
  const wrapper = mount(QuaseAgendou);
  await flushPromises();
  return wrapper;
};

describe('QuaseAgendou', () => {
  beforeEach(() => {
    vi.clearAllMocks();
  });

  it('mostra paciente, caixa, motivo, há quanto tempo, o que o vigia fez e os contadores', async () => {
    const wrapper = await build(payload());
    const text = wrapper.text();

    expect(text).toContain('Quase agendou');
    expect(text).toContain('vigia ativo');
    expect(text).toContain('Rosani');
    expect(text).toContain('GOOGLE');
    expect(text).toContain('Horário recusado pelo sistema');
    expect(text).toContain('há 2 h');
    expect(wrapper.find('.quase-acao').text()).toBe('Aguardando a vez');
    expect(wrapper.find('.quase-n-abertos').text()).toBe('1');
    expect(wrapper.find('.quase-n-retomados').text()).toBe('4');
    expect(wrapper.find('.quase-n-agendaram').text()).toBe('2');
    expect(text).toContain('1 precisam de modelo');
  });

  it('diz o que o vigia fez em cada caso: retomou, abriu tarefa, precisa de modelo, só lista', async () => {
    const wrapper = await build(
      payload({
        rows: [
          row({
            conversation_id: 1,
            acao: 'retomou',
            acao_rotulo: 'IA retomou',
          }),
          row({
            conversation_id: 2,
            acao: 'tarefa',
            task_id: 88,
            tipo: 'equipe',
          }),
          row({
            conversation_id: 3,
            acao: 'modelo',
            acao_rotulo: 'Precisa de mensagem modelo',
          }),
        ],
      })
    );
    const actions = wrapper.findAll('.quase-acao').map(n => n.text());
    expect(actions).toEqual([
      'IA retomou',
      'Abriu a tarefa #88',
      'Precisa de mensagem modelo',
    ]);

    const lista = await build(
      payload({ config: { enabled: true, mode: 'lista' } })
    );
    expect(lista.find('.quase-acao').text()).toContain('Só na lista');
    expect(lista.text()).toContain('vigia em modo lista');
  });

  it('abre a conversa do paciente', async () => {
    const wrapper = await build(payload());
    await wrapper.find('.quase-abrir').trigger('click');
    expect(push).toHaveBeenCalledWith(
      expect.stringContaining('accounts/3/conversations/10557')
    );
  });

  it('"Visto" grava e tira o caso da aba Em aberto; "Descartar" tira da lista', async () => {
    const wrapper = await build(payload());
    CrmAPI.markSchedulingWatch.mockResolvedValue({
      data: row({ status: 'visto', visto_por: 'Vaneide' }),
    });
    await wrapper.find('.quase-visto').trigger('click');
    await flushPromises();

    expect(CrmAPI.markSchedulingWatch).toHaveBeenCalledWith(10557, 'visto');

    const other = await build(payload());
    CrmAPI.markSchedulingWatch.mockResolvedValue({
      data: row({ status: 'descartado' }),
    });
    CrmAPI.getSchedulingWatch.mockResolvedValue({
      data: payload({ rows: [], counts: {} }),
    });
    await other.find('.quase-descartar').trigger('click');
    await flushPromises();
    expect(CrmAPI.markSchedulingWatch).toHaveBeenLastCalledWith(
      10557,
      'descartado'
    );
    expect(other.findAll('.quase-row')).toHaveLength(0);
    expect(other.text()).toContain('Ninguém ficou para trás');
  });

  it('quem vê a lista pode marcar, mesmo sem ser administrador', async () => {
    const wrapper = await build(payload({ can_configure: false }));
    expect(wrapper.find('.quase-visto').exists()).toBe(true);
    expect(wrapper.find('.quase-descartar').exists()).toBe(true);
    expect(wrapper.find('.quase-abrir').exists()).toBe(true);
  });

  it('casos fechados ficam na aba Fechados, com "agendou depois da retomada"', async () => {
    const wrapper = await build(
      payload({
        rows: [
          row({
            status: 'agendou',
            acao: 'retomou',
            retomada_at: new Date().toISOString(),
          }),
          row({ conversation_id: 2, status: 'expirado' }),
        ],
        counts: { abertos: 0, expirados: 1 },
      })
    );
    expect(wrapper.findAll('.quase-row')).toHaveLength(0);
    expect(wrapper.text()).toContain('1 caso(s) saíram do alcance');

    await wrapper.findAll('.cv-seg-item')[2].trigger('click');
    const actions = wrapper.findAll('.quase-acao').map(n => n.text());
    expect(actions).toEqual(['Agendou depois da retomada', 'Ninguém viu']);
    expect(wrapper.find('.quase-visto').exists()).toBe(false);
  });

  it('vigia desligado: o administrador vê onde ligar; a equipe não vê nada', async () => {
    const off = {
      config: { enabled: false, mode: 'lista' },
      rows: [],
      counts: {},
    };
    const admin = await build({ ...off, can_configure: true });
    expect(admin.text()).toContain('desligado');
    expect(admin.text()).toContain('Vigia do agendamento');

    const team = await build({ ...off, can_configure: false });
    expect(team.find('.cv-quase').exists()).toBe(false);
  });

  it('"Varrer agora" só para quem configura', async () => {
    CrmAPI.scanSchedulingWatch.mockResolvedValue({ data: { queued: true } });
    const wrapper = await build(payload());
    const button = wrapper
      .findAll('button')
      .find(b => b.text().includes('Varrer agora'));
    await button.trigger('click');
    expect(CrmAPI.scanSchedulingWatch).toHaveBeenCalled();

    const team = await build(payload({ can_configure: false }));
    expect(team.text()).not.toContain('Varrer agora');
  });
});
