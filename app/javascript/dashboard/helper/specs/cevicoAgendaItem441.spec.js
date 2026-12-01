import {
  dayWindows,
  ownsSlot,
  slotDoctors,
  scanAgenda,
  isReplaceOpening,
  isPacedWindow,
  resolveLaneSteps,
} from '../cevicoAgenda';

// 🧩 item 441 (30/11): UM BLOCO POR MÉDICO NO DIA + agendas independentes
// quando dois médicos atendem no mesmo horário e unidade
const GUSTAVO = 'Dr. Gustavo Bittar';
const HENRIQUE = 'Dr. Henrique Gemelli';
const thursday = new Date(2026, 11, 10, 12); // quinta, 10/12/2026
const monday = new Date(2026, 11, 7, 12); // segunda, 07/12/2026

const week = (extra = {}) => ({
  dow: 4,
  unit: 'paulista',
  doctor: GUSTAVO,
  turno: 'Manhã',
  start: '08:30',
  end: '11:00',
  block: 15,
  ...extra,
});
// abertura como chega da resolveOpenWindows (date + dow + open)
const opening = (extra = {}) => ({
  date: '2026-12-10',
  dow: 4,
  unit: 'paulista',
  doctor: GUSTAVO,
  start: '09:00',
  end: '15:00',
  block: 10,
  open: true,
  ...extra,
});

describe('dayWindows (um bloco por médico no dia)', () => {
  it('abertura que sobrepõe a rotina vira um bloco só, no ritmo da abertura', () => {
    const out = dayWindows([week(), opening()], thursday);
    expect(out).toHaveLength(1);
    expect(out[0]).toMatchObject({
      doctor: GUSTAVO,
      unit: 'paulista',
      start: '08:30',
      end: '15:00',
      block: 10,
      date: '2026-12-10',
      open: true,
    });
    expect(out[0].pieces).toHaveLength(2);
    expect(isPacedWindow(out[0])).toBe(true);
  });

  it('abertura que só ENCOSTA na rotina também une', () => {
    const out = dayWindows(
      [week(), opening({ start: '11:00', end: '13:00' })],
      thursday
    );
    expect(out.map(w => `${w.start}-${w.end}`)).toEqual(['08:30-13:00']);
  });

  it('mais de uma abertura: vale o ritmo da que cobre mais minutos', () => {
    const out = dayWindows(
      [
        week(),
        opening({ start: '09:00', end: '10:00', block: 10 }),
        opening({ start: '10:00', end: '14:00', block: 20 }),
      ],
      thursday
    );
    expect(out).toHaveLength(1);
    expect(out[0]).toMatchObject({ start: '08:30', end: '14:00', block: 20 });
  });

  it('manhã e tarde com intervalo vazio continuam dois blocos', () => {
    const out = dayWindows(
      [week(), opening({ start: '13:00', end: '15:00' })],
      thursday
    );
    expect(out.map(w => `${w.start}-${w.end}`)).toEqual([
      '08:30-11:00',
      '13:00-15:00',
    ]);
  });

  it('"sem encaixe" ou reserva diferentes não unem', () => {
    const solo = dayWindows([week({ solo: true }), opening()], thursday);
    expect(solo).toHaveLength(2);
    const reserved = dayWindows(
      [week({ only: ['pos_op'] }), opening()],
      thursday
    );
    expect(reserved).toHaveLength(2);
    // reservas iguais unem
    expect(
      dayWindows(
        [week({ only: ['pos_op'] }), opening({ only: ['pos_op'] })],
        thursday
      )
    ).toHaveLength(1);
  });

  it('duas faixas da semana nunca se unem e o dia sem abertura fica igual', () => {
    const a = week();
    const b = week({ start: '11:00', end: '12:00' });
    const out = dayWindows([a, b], thursday);
    expect(out).toHaveLength(2);
    expect(out[0]).toBe(a);
    expect(out[1]).toBe(b);
  });

  it('abertura dentro de uma faixa não puxa a faixa vizinha da semana', () => {
    const out = dayWindows(
      [
        week(),
        week({ start: '11:00', end: '12:00' }),
        opening({ start: '09:00', end: '10:00' }),
      ],
      thursday
    );
    expect(out.map(w => `${w.start}-${w.end}`)).toEqual([
      '08:30-11:00',
      '11:00-12:00',
    ]);
  });

  it('abertura com replace: a rotina da semana do médico nesta unidade não entra', () => {
    const other = week({ doctor: HENRIQUE, start: '13:00', end: '17:00' });
    const out = dayWindows(
      [
        week(),
        other,
        opening({ start: '13:00', end: '15:00', replace: true }),
        opening({ start: '16:00', end: '18:00', replace: 'true' }),
      ],
      thursday
    );
    const mine = out.filter(w => w.doctor === GUSTAVO);
    expect(mine.map(w => `${w.start}-${w.end}`)).toEqual([
      '13:00-15:00',
      '16:00-18:00',
    ]);
    expect(out).toContain(other);
    expect(isReplaceOpening(mine[0])).toBe(true);
    expect(isReplaceOpening(week())).toBe(false);
  });

  it('replace de outra unidade não apaga a rotina desta', () => {
    const out = dayWindows(
      [week(), opening({ unit: 'tatuape', replace: true })],
      thursday
    );
    expect(out.map(w => w.unit)).toEqual(['paulista', 'tatuape']);
  });

  it('faixa sem médico (exames) passa intacta; abertura de outro dia não entra', () => {
    const exams = {
      dow: 4,
      unit: 'paulista',
      start: '08:00',
      end: '17:00',
      block: 30,
      exam: true,
    };
    const out = dayWindows(
      [exams, week(), opening({ date: '2026-12-11', dow: 5 })],
      thursday
    );
    expect(out).toEqual([exams, week()]);
  });
});

describe('ownsSlot (dono do horário)', () => {
  const g = week({ dow: 1, start: '13:00', end: '15:00' });
  const h = week({ dow: 1, doctor: HENRIQUE, start: '13:15', end: '16:30' });
  const dayWins = dayWindows([g, h], monday);
  const task = (hm, doctor, unit = 'paulista') => ({
    due_at: new Date(`2026-12-07T${hm}:00`).toISOString(),
    unit,
    doctor,
  });

  it('dois médicos no mesmo minuto: só o médico gravado ocupa', () => {
    expect(slotDoctors(dayWins, 'paulista', 13 * 60 + 30)).toEqual([
      GUSTAVO,
      HENRIQUE,
    ]);
    const t = task('13:30', GUSTAVO);
    expect(ownsSlot(t, g, dayWins)).toBe(true);
    expect(ownsSlot(t, h, dayWins)).toBe(false);
    const u = task('13:45', HENRIQUE);
    expect(ownsSlot(u, g, dayWins)).toBe(false);
    expect(ownsSlot(u, h, dayWins)).toBe(true);
  });

  it('sem médico gravado (ou outro nome): fica com o primeiro', () => {
    expect(ownsSlot(task('14:00', ''), g, dayWins)).toBe(true);
    expect(ownsSlot(task('14:00', ''), h, dayWins)).toBe(false);
    const other = task('14:00', 'Dra. Roberta Negri');
    expect(ownsSlot(other, g, dayWins)).toBe(true);
  });

  it('um médico só no minuto: qualquer nome ocupa, como sempre', () => {
    expect(ownsSlot(task('13:00', HENRIQUE), g, dayWins)).toBe(true);
    expect(ownsSlot(task('16:00', GUSTAVO), h, dayWins)).toBe(true);
    // e não entra na conta do outro médico, que ainda não começou a atender
    expect(ownsSlot(task('13:00', GUSTAVO), h, dayWins)).toBe(false);
    // outra unidade e faixa sem médico: não muda nada
    const elsewhere = task('13:30', HENRIQUE, 'tatuape');
    expect(ownsSlot(elsewhere, g, dayWins)).toBe(true);
    const room = { unit: 'paulista' };
    expect(ownsSlot(task('13:30', HENRIQUE), room, dayWins)).toBe(true);
  });

  // 🔒 item 442: o paciente marcado FORA da faixa do médico dele (ex.: 15:30 do Dr.
  // Gustavo, que atende até 15:00) fica com ele, não vai para o bloco do outro
  it('fora de qualquer faixa: fica com o médico gravado quando ele atende no dia', () => {
    const late = task('16:45', GUSTAVO);
    expect(ownsSlot(late, g, dayWins)).toBe(true);
    expect(ownsSlot(late, h, dayWins)).toBe(false);
    // sem médico gravado (ou de quem não atende no dia): pesa na unidade, como sempre
    expect(ownsSlot(task('16:45', ''), h, dayWins)).toBe(true);
    expect(ownsSlot(task('16:45', 'Dra. Roberta Negri'), h, dayWins)).toBe(
      true
    );
  });
});

describe('scanAgenda com o item 441', () => {
  const base = {
    blockedSet: new Set(),
    freeLimit: 0,
    days: 1,
  };

  it('não conta em dobro o trecho em que a abertura sobrepõe a rotina', () => {
    const tasks = [
      {
        due_at: new Date('2026-12-10T09:00:00').toISOString(),
        unit: 'paulista',
        doctor: GUSTAVO,
      },
    ];
    const r = scanAgenda({
      ...base,
      windows: [week(), opening()],
      tasks,
      from: new Date(2026, 11, 10),
    });
    // um bloco 08:30–15:00 de 10 em 10 = 39 horários (antes: 10 + 36)
    expect(r.total).toBe(39);
    expect(r.filled).toBe(1);
  });

  it('dois médicos na mesma unidade e horário: cada um conta só as suas consultas', () => {
    const g = week({ dow: 1, start: '13:00', end: '15:00' });
    const h = week({ dow: 1, doctor: HENRIQUE, start: '13:15', end: '16:30' });
    const at = (hm, doctor) => ({
      due_at: new Date(`2026-12-07T${hm}:00`).toISOString(),
      unit: 'paulista',
      doctor,
    });
    const tasks = [
      at('13:30', GUSTAVO),
      at('13:45', HENRIQUE),
      at('14:00', ''),
    ];
    const plain = scanAgenda({
      ...base,
      windows: [g, h],
      tasks,
      from: new Date(2026, 11, 7),
      countStacked: true,
    });
    expect(plain.total).toBe(8 + 13);
    expect(plain.filled).toBe(3); // antes: 6 (cada consulta nos dois cartões)

    const lanes = scanAgenda({
      ...base,
      windows: [g, h],
      tasks,
      from: new Date(2026, 11, 7),
      laneSteps: resolveLaneSteps({}),
      blockedList: [],
    });
    expect(lanes.byLane.avaliacao.filled).toBe(3);
  });
});
