import { mount, flushPromises } from '@vue/test-utils';
import AiBlockButton from '../conversas/AiBlockButton.vue';
import CrmAPI from 'dashboard/api/crm';

vi.mock('dashboard/api/crm', () => ({ default: { setAiBlock: vi.fn() } }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const REASONS = {
  pediu: 'o paciente pediu para não receber mensagens automáticas',
  equipe: 'a equipe conduz este paciente só à mão',
  sensivel: 'caso sensível (reclamação ou cuidado especial)',
  outro: 'outro motivo',
};
const free = {
  blocked: false,
  reasons: REASONS,
  can_unblock: false,
  history: [],
};
const blocked = {
  blocked: true,
  by: 'Vaneide',
  at: '2026-11-27T18:40:00-03:00',
  reason: 'pediu',
  reason_text: REASONS.pediu,
  reasons: REASONS,
  can_unblock: false,
  history: [
    { acao: 'desligou', by: 'Vaneide', at: '2026-11-27T18:40:00-03:00' },
  ],
};

// 🛑 item 428: o terceiro botão — cinza normalmente, vermelho com ícone + texto quando desligado de vez
describe('AiBlockButton', () => {
  afterEach(() => {
    document.body.innerHTML = '';
    vi.clearAllMocks();
  });

  it('normal: botão cinza só com o ícone, sem o texto vermelho', () => {
    const w = mount(AiBlockButton, {
      props: { conversationId: 7, block: free },
      attachTo: document.body,
    });
    const btn = w.find('[data-test="ai-block-button"]');
    expect(btn.classes()).not.toContain('cv-iablock-on');
    expect(btn.find('.i-lucide-octagon-x').exists()).toBe(true);
    expect(btn.text()).toBe('');
    expect(btn.attributes('aria-pressed')).toBe('false');
    w.unmount();
  });

  it('desligada de vez: vermelho COM ícone e texto (não depende só da cor)', () => {
    const w = mount(AiBlockButton, {
      props: { conversationId: 7, block: blocked },
      attachTo: document.body,
    });
    const btn = w.find('[data-test="ai-block-button"]');
    expect(btn.classes()).toContain('cv-iablock-on');
    expect(btn.find('.i-lucide-octagon-x').exists()).toBe(true);
    expect(btn.find('.cv-iablock-label').text()).toBe('IA desligada de vez');
    expect(btn.find('.cv-iablock-short').text()).toBe('Sem IA'); // celular
    expect(btn.attributes('aria-pressed')).toBe('true');
    w.unmount();
  });

  it('confirma com o motivo e avisa a mudança', async () => {
    CrmAPI.setAiBlock.mockResolvedValue({
      data: { responder: { block: blocked } },
    });
    const w = mount(AiBlockButton, {
      props: { conversationId: 7, block: free },
      attachTo: document.body,
    });
    await w.find('[data-test="ai-block-button"]').trigger('click');
    const pop = document.querySelector('[data-test="ai-block-pop"]');
    expect(pop.textContent).toContain(
      'Desligar a IA de vez para este paciente?'
    );
    expect(pop.textContent).toContain(REASONS.sensivel);
    pop.querySelector('[data-test="ai-block-confirm"]').click();
    await flushPromises();
    expect(CrmAPI.setAiBlock).toHaveBeenCalledWith(7, true, {
      reason: 'pediu',
      obs: '',
    });
    expect(w.emitted('changed')[0][0].block.blocked).toBe(true);
    w.unmount();
  });

  it('quem não é administrador vê quem desligou e não vê o botão de tirar', async () => {
    const w = mount(AiBlockButton, {
      props: { conversationId: 7, block: blocked },
      attachTo: document.body,
    });
    await w.find('[data-test="ai-block-button"]').trigger('click');
    const pop = document.querySelector('[data-test="ai-block-pop"]');
    expect(pop.textContent).toContain('Vaneide');
    expect(pop.textContent).toContain('Só um administrador (ou quem ele liberou) tira este bloqueio');
    expect(pop.querySelector('[data-test="ai-block-unblock"]')).toBeNull();
    w.unmount();
  });

  it('administrador tira o bloqueio', async () => {
    CrmAPI.setAiBlock.mockResolvedValue({
      data: { responder: { block: free } },
    });
    const w = mount(AiBlockButton, {
      props: { conversationId: 7, block: { ...blocked, can_unblock: true } },
      attachTo: document.body,
    });
    await w.find('[data-test="ai-block-button"]').trigger('click');
    document.querySelector('[data-test="ai-block-unblock"]').click();
    await flushPromises();
    expect(CrmAPI.setAiBlock).toHaveBeenCalledWith(
      7,
      false,
      expect.any(Object)
    );
    w.unmount();
  });
});
