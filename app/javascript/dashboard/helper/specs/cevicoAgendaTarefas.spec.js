import { isAppointmentTask } from '../cevicoAgenda';

// item 452 (02/12): a grade do médico só recebe AGENDAMENTO. Tarefa da equipe
// (pedido de atendimento humano, Campanhas, Páginas) vence às 23:59, não tem
// unidade e caía no fim do bloco do Dr. Henrique como se fosse paciente.
describe('isAppointmentTask (grade do médico)', () => {
  const at2359 = '2026-12-02T23:59:59-03:00';

  it('pedido de atendimento humano (🙋) não é agendamento', () => {
    expect(
      isAppointmentTask({
        task_type: 'pos_op',
        unit: null,
        due_at: at2359,
        title: '🙋 Atendimento · Maria — quer falar com alguém',
      })
    ).toBe(false);
  });

  it('tarefas diárias de Campanhas (🎯) e Páginas (📄) não são agendamento', () => {
    ['🎯 Campanhas: 3 recomendação(ões)', '📄 Páginas: 2 ponto(s)'].forEach(
      title =>
        expect(
          isAppointmentTask({ task_type: 'gestao', due_at: at2359, title })
        ).toBe(false)
    );
  });

  it('consulta, exame com unidade e cirurgia continuam na grade', () => {
    expect(isAppointmentTask({ task_type: 'consulta', unit: 'paulista' })).toBe(
      true
    );
    expect(isAppointmentTask({ task_type: 'exame', unit: 'paulista' })).toBe(
      true
    );
    expect(isAppointmentTask({ task_type: 'cirurgia', unit: null })).toBe(true);
  });
});
