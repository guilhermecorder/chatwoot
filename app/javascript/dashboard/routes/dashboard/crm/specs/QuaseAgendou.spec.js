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

const build = async (data, props = {}) => {
  CrmAPI.getSchedulingWatch.mockResolvedValue({ data });
  const wrapper = mount(QuaseAgendou, { props });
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
    expect(text).toContain('1 sem modelo');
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

  // 📡 item 434: com o radar ligado a lista mostra o veredito da IA e o que ele faria
  describe('com o radar do agendamento ligado', () => {
    const radar = (mode = 'sombra', over = {}) => ({
      config: { enabled: true, mode },
      vereditos: {
        agendar_agora: { rotulo: 'Escolheu o horário e não foi gravado' },
        retomar: { rotulo: 'Parou no meio do agendamento' },
        nada: { rotulo: 'Nada a fazer' },
      },
      passes: [
        {
          slot: '2026-11-30 11:00',
          mode,
          status: 'ok',
          lidas: 12,
          retomadas: 3,
          agendar: 1,
          custo: 0.0061,
        },
      ],
      ...over,
    });
    const radarRow = (over = {}) =>
      row({
        fonte: 'radar',
        motivo: 'retomar',
        rotulo: 'Parou no meio do agendamento',
        resumo: 'Recebeu duas opções de horário e não respondeu.',
        faria: 'Devolveu ao Atendente para retomar: ofereceu 03/12 e sumiu',
        ...over,
      });

    it('mostra "radar em sombra" e o que ele FARIA; no ativo, o que está esperando', async () => {
      const shadow = await build(
        payload({
          config: { enabled: false, mode: 'lista' },
          radar: radar('sombra'),
          rows: [radarRow()],
        })
      );
      expect(shadow.find('.quase-estado').text()).toBe('radar em sombra');
      expect(shadow.find('.quase-acao').text()).toBe(
        'Na sombra, faria: Devolveu ao Atendente para retomar: ofereceu 03/12 e sumiu'
      );
      expect(shadow.find('.quase-sub').text()).toContain('IA do radar');

      const live = await build(
        payload({
          radar: radar('ativo'),
          rows: [radarRow({ faria: 'Aguardando a vez: já retomou hoje' })],
        })
      );
      expect(live.find('.quase-estado').text()).toBe('radar ativo');
      expect(live.find('.quase-acao').text()).toBe(
        'Aguardando a vez: já retomou hoje'
      );
    });

    it('quem precisa de gente vem primeiro na lista', async () => {
      const wrapper = await build(
        payload({
          radar: radar('ativo'),
          rows: [
            radarRow({ conversation_id: 1, name: 'IA Conduz' }),
            radarRow({
              conversation_id: 2,
              name: 'Precisa de Gente',
              tipo: 'equipe',
              precisa_gente: true,
            }),
          ],
        })
      );
      expect(wrapper.findAll('.quase-row')[0].text()).toContain(
        'Precisa de Gente'
      );
    });

    it('aba "Leituras da IA": carrega a auditoria só ao abrir, com placar, veredito, ação e custo', async () => {
      const wrapper = await build(payload({ radar: radar('sombra') }));
      expect(CrmAPI.getSchedulingWatch).toHaveBeenCalledTimes(1);
      CrmAPI.getSchedulingWatch.mockResolvedValue({
        data: payload({
          radar: radar('sombra', {
            rows: [
              {
                conversation_id: 77,
                name: 'Cris Machado',
                inbox: 'GOOGLE',
                veredito: 'agendar_agora',
                rotulo: 'Escolheu o horário e não foi gravado',
                leitura: 'Escolheu quinta 9:45 na Paulista e ninguém gravou.',
                detalhe: {
                  dia: '2026-12-03',
                  hora: '09:45',
                  unidade: 'paulista',
                  evidencia: 'pode ser quinta 9:45',
                },
                confianca: 'alta',
                modo: 'sombra',
                acao: 'agendar',
                acao_rotulo: 'Devolveu ao Atendente para agendar',
                feito: false,
                custo: 0.0005,
                lido_at: new Date().toISOString(),
              },
              {
                conversation_id: 78,
                name: 'Sem Pendência',
                inbox: 'GOOGLE',
                veredito: 'nada',
                rotulo: 'Nada a fazer',
                leitura: 'Só agradeceu.',
                confianca: 'alta',
                modo: 'sombra',
                acao: 'nada',
                acao_rotulo: 'Nada a fazer',
                feito: false,
                custo: 0.0004,
                lido_at: new Date().toISOString(),
              },
            ],
          }),
        }),
      });

      const tab = wrapper
        .findAll('.cv-seg-item')
        .find(b => b.text().includes('Leituras da IA'));
      await tab.trigger('click');
      await flushPromises();

      expect(CrmAPI.getSchedulingWatch).toHaveBeenLastCalledWith({ audit: 1 });
      const placar = wrapper.find('.quase-placar').text();
      expect(placar).toContain('30/11 às 11:00');
      expect(placar).toContain('12 lidas');
      expect(placar).toContain('US$ 0.006');
      const leituras = wrapper.findAll('.quase-leitura');
      expect(leituras).toHaveLength(2);
      expect(leituras[0].text()).toContain('Escolheu 03/12/2026 às 09:45');
      expect(leituras[0].find('.quase-leitura-acao').text()).toBe(
        'Na sombra, faria: Devolveu ao Atendente para agendar'
      );
      expect(leituras[1].find('.quase-leitura-acao').text()).toBe(
        'Nada a fazer'
      );

      // filtro por veredito
      const filtro = wrapper
        .findAll('.cv-seg-item')
        .find(b => b.text().includes('Nada a fazer'));
      await filtro.trigger('click');
      expect(wrapper.findAll('.quase-leitura')).toHaveLength(1);
    });

    it('sem o radar não existe a aba de leituras', async () => {
      const wrapper = await build(payload());
      expect(wrapper.text()).not.toContain('Leituras da IA');
    });
  });

  // 📡 item 434: a mesma lista no Meu Painel da responsável
  describe('no Meu Painel (prop painel)', () => {
    it('mostra os casos em aberto, sem "Varrer agora", sem Fechados e sem auditoria', async () => {
      const wrapper = await build(
        payload({ radar: { config: { enabled: true, mode: 'ativo' } } }),
        { painel: true }
      );
      const text = wrapper.text();
      expect(text).toContain('Quase agendou');
      expect(text).toContain('Rosani');
      expect(text).not.toContain('Varrer agora');
      expect(text).not.toContain('Fechados');
      expect(text).not.toContain('Leituras da IA');
    });

    it('some quando não há ninguém esperando ou quando tudo está desligado', async () => {
      const empty = await build(payload({ rows: [] }), { painel: true });
      expect(empty.find('.cv-quase').exists()).toBe(false);

      const off = await build(
        payload({ config: { enabled: false, mode: 'lista' } }),
        { painel: true }
      );
      expect(off.find('.cv-quase').exists()).toBe(false);
    });
  });
});
