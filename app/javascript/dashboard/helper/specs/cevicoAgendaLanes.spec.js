import {
  scanAgenda,
  windowLanes,
  laneWindow,
  laneOfTask,
  laneOfForm,
  lockCovers,
  resolveLaneSteps,
  slotsFor,
} from '../cevicoAgenda';

// 🗂️ AGENDAS INDEPENDENTES (28/11): a faixa do médico vira duas grades —
// avaliação (15 min) e retorno + pós-op (10 min) — que não disputam horário
describe('agendas independentes', () => {
  const day = new Date(2030, 0, 2); // quarta-feira
  const win = {
    dow: 3,
    unit: 'tatuape',
    doctor: 'Dr. Gustavo Bittar',
    start: '08:00',
    end: '09:00',
    block: 10,
  };
  const steps = resolveLaneSteps({});
  const task = (hm, modality = 'avaliacao', extra = {}) => ({
    due_at: new Date(`2030-01-02T${hm}:00`).toISOString(),
    unit: 'tatuape',
    task_type: 'consulta',
    modality,
    ...extra,
  });
  const scan = (tasks, opts = {}) =>
    scanAgenda({
      windows: [win],
      tasks,
      blockedSet: new Set(),
      from: day,
      days: 1,
      freeLimit: 0,
      laneSteps: steps,
      blockedList: [],
      ...opts,
    });

  it('faixa comum = duas grades; reservada só pós-op = só retorno; sem encaixe = grade única', () => {
    expect(windowLanes(win)).toEqual(['avaliacao', 'retorno']);
    expect(windowLanes({ ...win, only: ['pos_op'] })).toEqual(['retorno']);
    expect(windowLanes({ ...win, only: ['avaliacao'] })).toEqual([
      'avaliacao',
    ]);
    expect(windowLanes({ ...win, solo: true })).toEqual([]);
    expect(windowLanes({ ...win, exam: true })).toEqual([]);
  });

  it('avaliação de 15 em 15 e retorno de 10 em 10, valendo o que a conta salvou', () => {
    expect(slotsFor(laneWindow(win, 'avaliacao', steps))).toEqual([
      '08:00',
      '08:15',
      '08:30',
      '08:45',
    ]);
    expect(slotsFor(laneWindow(win, 'retorno', steps))).toHaveLength(6);
    const custom = resolveLaneSteps({ agenda_lane_steps: { retorno: 20 } });
    expect(slotsFor(laneWindow(win, 'retorno', custom))).toEqual([
      '08:00',
      '08:20',
      '08:40',
    ]);
  });

  it('cada agendamento é de uma agenda só', () => {
    expect(laneOfTask(task('08:00'))).toBe('avaliacao');
    expect(laneOfTask(task('08:00', null))).toBe('avaliacao');
    expect(laneOfTask(task('08:00', 'retorno'))).toBe('retorno');
    expect(laneOfTask(task('08:00', 'pos_op'))).toBe('retorno');
    expect(laneOfTask(task('08:00', 'exames'))).toBe('exames');
    expect(laneOfTask({ task_type: 'cirurgia' })).toBe('cirurgia');
    expect(laneOfForm('consultas', 'pos_op')).toBe('retorno');
    expect(laneOfForm('consultas', '')).toBe('avaliacao');
  });

  it('ocupação: retorno não ocupa avaliação, nem o contrário', () => {
    const r = scan([task('08:00'), task('08:00', 'retorno'), task('08:10', 'pos_op')]);
    expect(r.byLane.avaliacao).toMatchObject({ filled: 1, total: 4, pct: 25 });
    expect(r.byLane.retorno).toMatchObject({ filled: 2, total: 6, pct: 33 });
    expect(r.total).toBe(10);
    expect(r.filled).toBe(3);
  });

  it('avaliação antiga fora da grade (08:10) ocupa o horário das 08:00', () => {
    expect(scan([task('08:10')]).byLane.avaliacao.filled).toBe(1);
  });

  it('cadeado antigo fecha as duas grades; cadeado com agenda, só a dele', () => {
    const ev = laneWindow(win, 'avaliacao', steps);
    const fu = laneWindow(win, 'retorno', steps);
    const old = { date: '2030-01-02', time: '08:10', unit: 'tatuape' };
    const evOnly = { ...old, time: '08:15', lane: 'avaliacao' };
    const at = (w, slot) => ({ date: '2030-01-02', unit: 'tatuape', slot, win: w });
    expect(lockCovers(old, at(ev, '08:00'))).toBe(true);
    expect(lockCovers(old, at(fu, '08:10'))).toBe(true);
    expect(lockCovers(evOnly, at(ev, '08:15'))).toBe(true);
    expect(lockCovers(evOnly, at(fu, '08:10'))).toBe(false);
    const r = scan([], { blockedList: [old] });
    expect(r.byLane.avaliacao.total).toBe(3);
    expect(r.byLane.retorno.total).toBe(5);
  });

  it('horários livres oferecidos são só os da agenda de avaliação', () => {
    const r = scan([], { freeLimit: 20 });
    expect(r.freeSlots.every(s => s.win.lane === 'avaliacao')).toBe(true);
  });

  it('sem os minutos das agendas, a conta antiga segue igual', () => {
    const r = scanAgenda({
      windows: [win],
      tasks: [task('08:00'), task('08:10', 'retorno')],
      blockedSet: new Set(),
      from: day,
      days: 1,
      freeLimit: 0,
    });
    expect(r.total).toBe(6);
    expect(r.filled).toBe(2);
    expect(r.byLane).toEqual({});
  });
});
