// Dados e helpers da agenda da CEVICO — usados pela Agenda, pelo painel de
// Agendamentos e pelos indicadores do Meu Painel.

// ♿ item 423 (26/11, Dr. Henrique é daltônico — vermelho × verde): cores
// conferidas no simulador de daltonismo e com letra branca legível (contraste
// 4,5 ou mais). Henrique = ouro mais escuro; Roberta = roxo que não some no azul.
export const DOCTORS = [
  { name: 'Dr. Gustavo Bittar', short: 'Gustavo', color: '#0F5FA6' },
  { name: 'Dr. Henrique Gemelli', short: 'Henrique', color: '#8A6A00' },
  { name: 'Dra. Roberta Negri', short: 'Roberta', color: '#7E22CE' },
];

// ── 📅 item 210 (23/09): os 4 TIPOS da agenda — cada um com a sua cor ──
// Consultas (avaliação/retorno), Teleconsultas (online), Exames e Cirurgias.
// No banco: cirurgia = task_type 'cirurgia'; os outros três são task_type
// 'consulta' e se separam pela modality ('teleconsulta' | 'exames' | resto).
// Assim o Atendente de Agendamento, o Secretário, a conferência do dia e o
// CRM continuam enxergando tudo como consulta — só a Agenda e os
// Agendamentos mostram cada tipo no seu trilho e na sua cor.
export const ONLINE_UNIT = 'online';
export const KINDS = [
  {
    key: 'consultas',
    label: 'Consultas',
    noun: 'consulta',
    plural: 'consultas',
    article: 'a',
    icon: 'i-lucide-stethoscope',
    color: '#1D4ED8',
    deep: '#1E3A8A',
    grad: 'linear-gradient(135deg, #1E3A8A, #1D4ED8)',
    grad2: 'linear-gradient(135deg, #1D4ED8, #60A5FA)',
    grad3: 'linear-gradient(135deg, #60A5FA, #BFDBFE)',
    hero: 'linear-gradient(135deg, #172554 0%, #1E3A8A 55%, #60A5FA 100%)',
    hint: 'avaliação e retorno nas unidades',
  },
  {
    key: 'teleconsultas',
    label: 'Teleconsultas',
    noun: 'teleconsulta',
    plural: 'teleconsultas',
    article: 'a',
    icon: 'i-lucide-video',
    color: '#4C1D95',
    deep: '#3B0F7A',
    grad: 'linear-gradient(135deg, #3B0F7A, #4C1D95)',
    grad2: 'linear-gradient(135deg, #4C1D95, #7C4DD6)',
    grad3: 'linear-gradient(135deg, #7C4DD6, #DDD6FE)',
    hero: 'linear-gradient(135deg, #2E1065 0%, #3B0F7A 55%, #7C4DD6 100%)',
    hint: 'consulta por vídeo, sem unidade',
  },
  {
    key: 'exames',
    label: 'Exames',
    noun: 'exame',
    plural: 'exames',
    article: 'o',
    icon: 'i-lucide-scan-eye',
    color: '#0E7F6A',
    deep: '#0B5E4F',
    grad: 'linear-gradient(135deg, #0B5E4F, #0E7F6A)',
    grad2: 'linear-gradient(135deg, #0E7F6A, #2FB89C)',
    grad3: 'linear-gradient(135deg, #2FB89C, #A7EBDD)',
    hero: 'linear-gradient(135deg, #063B32 0%, #0B5E4F 55%, #2FB89C 100%)',
    hint: 'pentacam, OCT, topografia… nas unidades',
  },
  {
    key: 'cirurgias',
    label: 'Cirurgias',
    noun: 'cirurgia',
    plural: 'cirurgias',
    article: 'a',
    icon: 'i-lucide-slice',
    color: '#C2410C',
    deep: '#8A2C06',
    grad: 'linear-gradient(135deg, #8A2C06, #C2410C)',
    grad2: 'linear-gradient(135deg, #C2410C, #F08A4B)',
    grad3: 'linear-gradient(135deg, #F08A4B, #FED7AA)',
    hero: 'linear-gradient(135deg, #431407 0%, #8A2C06 55%, #F08A4B 100%)',
    hint: 'sala cirúrgica das clínicas parceiras',
  },
];
export const KIND_BY_KEY = Object.fromEntries(KINDS.map(k => [k.key, k]));
export const kindFor = key => KIND_BY_KEY[key] || KINDS[0];

// 📅 item 305 (01/10): AGENDAMENTO (consulta, retorno, exame, teleconsulta,
// cirurgia) é da Agenda — nunca cartão do quadro de Tarefas nem do selo do
// menu. A regra é uma só, usada pela Agenda, por Tarefas e pela store.
export const isAppointmentTask = task =>
  !!task &&
  (task.task_type === 'consulta' ||
    task.task_type === 'cirurgia' ||
    !!task.unit);

// 🚪 item 420 (26/11): CONSULTA EXTERNA = particular de um médico, marcada pelo
// portal de terceiros (a secretária dele). Tem tipo próprio no banco — é o
// que a deixa fora de toda contagem da clínica — mas a Agenda desenha como
// consulta (tem unidade, médico e horário). Ao salvar pela Agenda o tipo
// NUNCA muda (o servidor também garante).
export const EXTERNAL_TASK_TYPE = 'consulta_externa';
export const isExternalTask = task =>
  !!task && task.task_type === EXTERNAL_TASK_TYPE;
export const taskTypeForSave = (kind, editing) => {
  if (isExternalTask(editing)) return EXTERNAL_TASK_TYPE;
  return kind === 'cirurgias' ? 'cirurgia' : 'consulta';
};

// a que tipo uma task pertence
export const kindOf = task => {
  if (!task) return 'consultas';
  if (task.task_type === 'cirurgia') return 'cirurgias';
  if (task.modality === 'teleconsulta') return 'teleconsultas';
  if (task.modality === 'exames') return 'exames';
  return 'consultas';
};

// variáveis --cv* do kit "iMac G3 + vidro" para um tipo (a Agenda inteira
// veste a cor do trilho ativo)
export const hexToRgbSpaced = hex => {
  const h = String(hex || '').replace('#', '');
  if (h.length !== 6) return '37 99 235';
  return [0, 2, 4].map(i => parseInt(h.slice(i, i + 2), 16)).join(' ');
};
export const kindVars = kind => {
  const k = typeof kind === 'string' ? kindFor(kind) : kind || KINDS[0];
  // ♿ item 423: a cor "forte" (letra e botão) quando a cor do tipo é clara
  // demais para texto (retorno amarelo, pós-op rosa)
  const tone = k.strong || k.color;
  return {
    '--cv': tone,
    '--cv-rgb': hexToRgbSpaced(tone),
    '--cv-deep': k.deep,
    '--cv-deep-rgb': hexToRgbSpaced(k.deep),
    '--cv-grad': k.grad,
    '--cv-grad-2': k.grad2,
    '--cv-grad-3': k.grad3,
    '--cv-hero': k.hero,
    '--cv-alt': tone,
    '--cv-alt-rgb': hexToRgbSpaced(tone),
    '--cv-alt-grad': k.grad,
    '--cv-alt-ink': '#ffffff',
  };
};

// dow: 0=Dom … 6=Sáb; end é exclusivo (último bloco = end - block).
// Mapa padrão — editável em Agenda → "Janelas dos médicos".
export const DEFAULT_WINDOWS = [
  {
    dow: 1,
    unit: 'paulista',
    doctor: 'Dr. Gustavo Bittar',
    turno: 'Manhã',
    start: '08:30',
    end: '10:00',
    block: 15,
  },
  {
    dow: 2,
    unit: 'paulista',
    doctor: 'Dr. Henrique Gemelli',
    turno: 'Manhã',
    start: '08:00',
    end: '11:30',
    block: 15,
  },
  {
    dow: 2,
    unit: 'paulista',
    doctor: 'Dra. Roberta Negri',
    turno: 'Tarde',
    start: '14:30',
    end: '16:30',
    block: 15,
  },
  // item 307 (01/10): quarta 13h–14h do Dr. Henrique = só pós-operatório; consulta a partir das 14h
  {
    dow: 3,
    unit: 'paulista',
    doctor: 'Dr. Henrique Gemelli',
    turno: 'Tarde',
    start: '13:00',
    end: '14:00',
    block: 15,
    only: ['pos_op'],
  },
  {
    dow: 3,
    unit: 'paulista',
    doctor: 'Dr. Henrique Gemelli',
    turno: 'Tarde',
    start: '14:00',
    end: '17:00',
    block: 15,
  },
  {
    dow: 3,
    unit: 'tatuape',
    doctor: 'Dr. Gustavo Bittar',
    turno: 'Manhã',
    start: '08:30',
    end: '11:00',
    block: 10,
  },
  {
    dow: 4,
    unit: 'paulista',
    doctor: 'Dr. Gustavo Bittar',
    turno: 'Manhã',
    start: '08:30',
    end: '11:00',
    block: 15,
  },
  {
    dow: 5,
    unit: 'tatuape',
    doctor: 'Dra. Roberta Negri',
    turno: 'Manhã',
    start: '10:30',
    end: '13:00',
    block: 10,
  },
];

// médicos com a agenda FECHADA (item 76) — as janelas deles somem em
// TODO consumidor (agenda, ocupação, saúde do Meu Painel)
export const resolveClosedDoctors = settings =>
  Array.isArray(settings?.agenda_closed_doctors)
    ? settings.agenda_closed_doctors
    : [];

// TODAS as janelas salvas (ou o padrão), inclusive as de médico com a agenda
// fechada — é o que a tela de Configurações da Agenda edita (item 307)
export const resolveAllWindows = settings => {
  const saved = settings?.agenda_windows;
  return Array.isArray(saved) && saved.length
    ? saved.map(w => ({ ...w, dow: Number(w.dow), block: Number(w.block) }))
    : DEFAULT_WINDOWS;
};

// janelas em vigor — sem os médicos fechados
export const resolveWindows = settings => {
  const list = resolveAllWindows(settings);
  const closed = resolveClosedDoctors(settings);
  return closed.length ? list.filter(w => !closed.includes(w.doctor)) : list;
};

// 📅 ABERTURA PONTUAL (item 375, 28/10 — "a Dra. Roberta pediu para abrir a
// agenda em alguns dias específicos"): um dia (ou um turno a mais) numa DATA
// só, sem mexer na rotina da semana. Mesmo formato da faixa, com `date` no
// lugar do `dow` (o `dow` vem da data, para quem só olha o dia da semana).
// Espelho de Crm::AgendaSlots.open_days — a grade, a ocupação e os robôs leem
// a mesma lista. Cadeados (dia, unidade, médico, horário) valem em cima dela.
const dowOfKey = key => new Date(`${key}T12:00:00`).getDay();
export const resolveOpenDays = settings =>
  Array.isArray(settings?.agenda_open_days)
    ? settings.agenda_open_days
        .filter(
          o =>
            o &&
            /^\d{4}-\d{2}-\d{2}$/.test(o.date) &&
            o.doctor &&
            o.start &&
            o.end
        )
        .map(o => ({
          ...o,
          dow: dowOfKey(o.date),
          block: Number(o.block) || 15,
          open: true,
        }))
    : [];
// aberturas em vigor — sem os médicos com a agenda fechada
export const resolveOpenWindows = settings => {
  const closed = resolveClosedDoctors(settings);
  const list = resolveOpenDays(settings);
  return closed.length ? list.filter(w => !closed.includes(w.doctor)) : list;
};

// 🗂️ item 307 (01/10, "todas as quartas, das 13h às 14h, só retornos de
// pós-operatório"): FAIXA RESERVADA. Cada janela pode aceitar só alguns tipos
// de atendimento (`only`); sem `only` aceita tudo. A IA marca consulta nova
// (avaliação): faixa que não aceita avaliação ela não oferece. Espelho de
// Crm::AgendaSlots (RESERVABLE / accepts?).
export const RESERVABLE = ['avaliacao', 'retorno', 'pos_op'];
export const AI_MODALITY = 'avaliacao';
export const reservedFor = win =>
  Array.isArray(win?.only) ? win.only.filter(k => RESERVABLE.includes(k)) : [];
export const windowAccepts = (win, modality) => {
  const only = reservedFor(win);
  return !only.length || only.includes(modality);
};
const hmToMin = hm => {
  const [h, m] = String(hm || '0:0')
    .split(':')
    .map(Number);
  return h * 60 + (m || 0);
};
// 🗓️ item 415 (24/11, a Dra. Roberta atrasava e 3 pacientes desistiram):
// VIGÊNCIA da faixa — `from`/`until` (AAAA-MM-DD, inclusivos, opcionais).
// A grade nova entra numa data certa sem mexer nas semanas já marcadas.
// Espelho de Crm::AgendaSlots.in_force?
export const windowInForce = (win, key) =>
  (!win.from || key >= win.from) && (!win.until || key <= win.until);
// item 415: faixa SEM ENCAIXE — um paciente por horário, de qualquer tipo
export const isSoloWindow = win => win?.solo === true || win?.solo === 'true';

// a faixa do médico que cobre aquele horário (mesmo dia da semana e unidade;
// item 375: abertura pontual só na data dela — quem passa `date` enxerga as duas)
export const windowAt = (windows, { dow, unit, minutes, doctor, date }) =>
  windows.find(
    w =>
      w.doctor &&
      (w.date
        ? w.date === date
        : w.dow === dow && (!date || windowInForce(w, date))) &&
      w.unit === unit &&
      (!doctor || w.doctor === doctor) &&
      minutes >= hmToMin(w.start) &&
      minutes < hmToMin(w.end)
  );

// 🗂️ AGENDAS INDEPENDENTES (28/11, ele: "a agenda de avaliações é uma página em
// branco… 4 horários por hora, a cada 15 minutos… pós-operatório e retorno têm a
// própria agenda, de 10 em 10 minutos… não deve haver choque de agenda"): cada
// faixa do médico vira DUAS grades que se sobrepõem na tela, mas não disputam
// horário — avaliação (consulta nova e consulta sem tipo) e retorno + pós-op.
// Exame e cirurgia já tinham agenda própria. Espelho de Crm::AgendaSlots (lanes).
export const EVALUATION_LANE = 'avaliacao';
export const FOLLOWUP_LANE = 'retorno';
export const LANE_STEP_DEFAULTS = { avaliacao: 15, retorno: 10 };
export const LANE_LABELS = {
  avaliacao: 'Avaliações',
  retorno: 'Retorno e pós-operatório',
};
export const resolveLaneSteps = settings => ({
  ...LANE_STEP_DEFAULTS,
  ...(settings?.agenda_lane_steps || {}),
});
const FOLLOWUP_MODALITIES = ['retorno', 'pos_op'];
export const laneOfModality = modality =>
  FOLLOWUP_MODALITIES.includes(modality) ? FOLLOWUP_LANE : EVALUATION_LANE;
// de qual agenda é o agendamento: 'avaliacao' | 'retorno' | 'exames' | 'cirurgia' | 'tele'
export const laneOfTask = task => {
  const kind = kindOf(task);
  if (kind === 'cirurgias') return 'cirurgia';
  if (kind === 'exames') return 'exames';
  if (kind === 'teleconsultas' || task?.unit === ONLINE_UNIT) return 'tele';
  return laneOfModality(task?.modality);
};
// a agenda do formulário (tipo + modalidade escolhidos)
export const laneOfForm = (kind, modality) => {
  if (kind === 'cirurgias') return 'cirurgia';
  if (kind === 'exames') return 'exames';
  if (kind === 'teleconsultas') return 'tele';
  return laneOfModality(modality || 'avaliacao');
};
// grades da faixa do médico (faixa reservada "só pós-op" = só a de retorno).
// Faixa SEM ENCAIXE (item 415) segue agenda única: [] = grade da própria faixa
export const windowLanes = win => {
  if (!win?.doctor || win.exam || isSoloWindow(win)) return [];
  const only = reservedFor(win);
  if (!only.length) return [EVALUATION_LANE, FOLLOWUP_LANE];
  return [EVALUATION_LANE, FOLLOWUP_LANE].filter(lane =>
    only.some(k => laneOfModality(k) === lane)
  );
};
// a faixa na grade de uma agenda: mesmo médico/horário, blocos da agenda
// ⏱️ item 431 (29/11, "tem médicos muito ágeis, eu poderia fazer consulta de 10
// minutos… organizar o tempo e o bloco por aqui e o prompt acompanhe"): RITMO
// PRÓPRIO. O bloco do DIA ABERTO (e da faixa da semana marcada com "os robôs seguem
// este bloco") é o ritmo da AVALIAÇÃO naquele período: uma por bloco, até 60 ÷ bloco
// por hora. Espelho de Crm::AgendaSlots (paced? / pace_cap).
export const isPacedWindow = win =>
  Boolean(win) &&
  !isSoloWindow(win) &&
  (Boolean(win.date) || win.own_pace === true || win.own_pace === 'true');
export const paceCap = win => Math.ceil(60 / (Number(win?.block) || 15));
export const laneWindow = (win, lane, steps = LANE_STEP_DEFAULTS) => {
  const paced = lane === EVALUATION_LANE && isPacedWindow(win);
  return {
    ...win,
    block: paced
      ? Number(win.block) || LANE_STEP_DEFAULTS[lane]
      : Number(steps[lane]) || LANE_STEP_DEFAULTS[lane],
    lane,
    paced,
  };
};
// o cadeado fecha este horário da grade? Faixa com agenda (lane): o cadeado cai
// dentro do bloco e é desta agenda (cadeado antigo, sem lane, fecha as duas).
// Exame e sala cirúrgica: horário exato, como sempre.
export const lockCovers = (lock, { date, unit, slot, win }) => {
  if (!lock || lock.date !== date || (lock.unit || '') !== (unit || ''))
    return false;
  if (!win?.lane) return lock.time === slot;
  if (lock.lane && lock.lane !== win.lane) return false;
  const start = hmToMin(slot);
  const at = hmToMin(lock.time);
  return at >= start && at < start + (Number(win.block) || 15);
};

export const resolveBlocked = settings =>
  Array.isArray(settings?.agenda_blocked) ? settings.agenda_blocked : [];

// janelas da SALA CIRÚRGICA (trilho de cirurgias) — unit recebe a key do
// local para reusar slotsFor/scanAgenda/blockKey sem mudança
// 🔬 AGENDA DE EXAMES (23/09, pedido dele): os exames têm janela PRÓPRIA,
// separada dos médicos — padrão: segunda a sexta, 08h–17h, no IOP da Av.
// Paulista, blocos de 30 min. Editável em Agenda → trilho Exames → "Janela
// de exames" (agenda_config.exam_windows).
export const DEFAULT_EXAM_WINDOWS = [1, 2, 3, 4, 5].map(dow => ({
  dow,
  unit: 'paulista',
  start: '08:00',
  end: '17:00',
  block: 30,
}));
export const resolveExamWindows = settings =>
  Array.isArray(settings?.exam_windows) && settings.exam_windows.length
    ? settings.exam_windows.map(w => ({
        ...w,
        dow: Number(w.dow),
        block: Number(w.block) || 30,
        unit: w.unit || 'paulista',
        exam: true,
      }))
    : DEFAULT_EXAM_WINDOWS.map(w => ({ ...w, exam: true }));

export const resolveSurgeryWindows = settings =>
  Array.isArray(settings?.surgery_windows)
    ? settings.surgery_windows.map(w => ({
        ...w,
        dow: Number(w.dow),
        block: Number(w.block) || 60,
        unit: w.location,
      }))
    : [];

export const resolveBlockedDays = settings =>
  Array.isArray(settings?.agenda_blocked_days)
    ? settings.agenda_blocked_days
    : [];
// item 267: a lista mistura dias INTEIROS ('2026-10-12') e PARTES do dia
// ({ date, unit } ou { date, doctor })
export const wholeBlockedDays = list =>
  new Set(list.filter(b => typeof b === 'string'));
export const partialBlocksOn = (list, key) =>
  list.filter(b => b && typeof b === 'object' && b.date === key);
export const isWindowBlocked = (list, key, win) =>
  partialBlocksOn(list, key).some(
    b =>
      (!b.unit || b.unit === win.unit) && (!b.doctor || b.doctor === win.doctor)
  );
export const sameBlock = (a, b) => {
  if (typeof a === 'string' || typeof b === 'string') return a === b;
  return (
    a.date === b.date &&
    (a.unit || '') === (b.unit || '') &&
    (a.doctor || '') === (b.doctor || '')
  );
};

// blocos ('08:30', '08:45'…) de uma janela
export const slotsFor = win => {
  const [sh, sm] = win.start.split(':').map(Number);
  const [eh, em] = win.end.split(':').map(Number);
  const slots = [];
  for (let t = sh * 60 + sm; t < eh * 60 + em; t += win.block) {
    slots.push(
      `${String(Math.floor(t / 60)).padStart(2, '0')}:${String(t % 60).padStart(2, '0')}`
    );
  }
  return slots;
};

export const dateKey = d => {
  const pad = n => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
};

// item 375: a faixa vale neste dia? abertura pontual = só na data dela;
// faixa da semana = no dia da semana dela (e dentro da vigência — item 415)
export const windowOnDay = (win, day) =>
  win.date
    ? win.date === dateKey(day)
    : win.dow === day.getDay() && windowInForce(win, dateKey(day));

// 🧩 item 441 (30/11, ele: "em vez de estender, adicionar mais horários à agenda
// dele atual… a gente só precisa que ele ajuste esse bloco"): UM BLOCO POR MÉDICO
// NO DIA. Recebe TODAS as faixas (semana + aberturas) e devolve as que valem no dia:
//  • abertura com `replace` (gravada pelo "Ajustar agenda"): neste dia valem só as
//    aberturas daquele médico+unidade; a rotina da semana dele ali não entra;
//  • abertura antiga que SOBREPÕE ou ENCOSTA na faixa da semana (ou noutra abertura)
//    do mesmo médico+unidade vira UM bloco com o intervalo unido. O ritmo (`block`)
//    é o da abertura; `pieces` guarda os pedaços para a tela explicar.
// Só une com "sem encaixe" e reserva iguais; duas faixas da SEMANA entre si nunca
// se unem; manhã e tarde com intervalo vazio continuam dois blocos. Faixa sem
// médico (exames, sala cirúrgica) passa intacta. Espelho de Crm::AgendaSlots.
export const isReplaceOpening = o =>
  Boolean(o?.date) && (o.replace === true || o.replace === 'true');
const minToHm = m =>
  `${String(Math.floor(m / 60)).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`;
const reserveSig = w => [...reservedFor(w)].sort().join(',');
const mergeable = (a, b) =>
  isSoloWindow(a) === isSoloWindow(b) && reserveSig(a) === reserveSig(b);
const spanOf = w => hmToMin(w.end) - hmToMin(w.start);
const fuseCluster = (pieces, day) => {
  if (pieces.length === 1) return pieces[0];
  const openings = pieces.filter(p => p.date);
  const lead = openings.reduce((best, p) => {
    if (spanOf(p) !== spanOf(best)) return spanOf(p) > spanOf(best) ? p : best;
    return hmToMin(p.start) < hmToMin(best.start) ? p : best;
  });
  return {
    ...lead,
    start: minToHm(Math.min(...pieces.map(p => hmToMin(p.start)))),
    end: minToHm(Math.max(...pieces.map(p => hmToMin(p.end)))),
    block: Number(lead.block) || 15,
    date: dateKey(day),
    dow: day.getDay(),
    open: true,
    pieces: pieces.map(p => ({ ...p })),
  };
};
export const dayWindows = (windows, day) => {
  const today = (windows || []).filter(w => windowOnDay(w, day));
  const groupOf = w => `${w.doctor}|${w.unit}`;
  const replaced = new Set(
    today.filter(w => w.doctor && isReplaceOpening(w)).map(groupOf)
  );
  const kept = today.filter(
    w => !(w.doctor && !w.date && replaced.has(groupOf(w)))
  );
  // grupos (médico+unidade) com alguma abertura no dia — só eles podem unir
  const withOpening = new Set(
    kept.filter(w => w.doctor && w.date && !w.exam).map(groupOf)
  );
  if (!withOpening.size) return kept;
  const fused = new Map(); // grupo → blocos já unidos
  withOpening.forEach(g => {
    const pieces = kept
      .filter(w => w.doctor && !w.exam && groupOf(w) === g)
      .sort((a, b) => hmToMin(a.start) - hmToMin(b.start));
    // liga dois pedaços que se tocam quando ao menos um é abertura (semana com
    // semana nunca); os grupos ligados viram um bloco só
    const root = pieces.map((_, i) => i);
    const find = i => (root[i] === i ? i : find(root[i]));
    pieces.forEach((a, i) =>
      pieces.forEach((b, j) => {
        if (j <= i || !(a.date || b.date) || !mergeable(a, b)) return;
        const touch =
          hmToMin(a.start) <= hmToMin(b.end) &&
          hmToMin(b.start) <= hmToMin(a.end);
        if (touch) root[find(j)] = find(i);
      })
    );
    const clusters = [];
    const byRoot = new Map();
    pieces.forEach((p, i) => {
      const r = find(i);
      if (!byRoot.has(r)) {
        byRoot.set(r, { items: [] });
        clusters.push(byRoot.get(r));
      }
      byRoot.get(r).items.push(p);
    });
    fused.set(
      g,
      clusters.map(c => ({ items: c.items, win: fuseCluster(c.items, day) }))
    );
  });
  // saída na ordem original: o bloco unido entra no lugar do primeiro pedaço
  const out = [];
  const emitted = new Set();
  kept.forEach(w => {
    const list = w.doctor && !w.exam ? fused.get(groupOf(w)) : null;
    const c = list && list.find(x => x.items.includes(w));
    if (!c) {
      out.push(w);
      return;
    }
    if (emitted.has(c)) return;
    emitted.add(c);
    out.push(c.win);
  });
  return out;
};

// 🩺 item 441 (30/11, "são agendas independentes"): DONO DO HORÁRIO. Só muda algo
// quando DOIS médicos cobrem o mesmo minuto na mesma unidade: a consulta fica na
// agenda do médico gravado nela (ou, sem médico gravado / outro nome, na do
// primeiro). Com um médico só (ou nenhum), vale como sempre: qualquer faixa.
// `dayWins` = faixas de médico do dia (dayWindows, já sem as fechadas).
const taskMinutes = t => {
  if (typeof t?.min === 'number') return t.min;
  const d = new Date(t?.due_at);
  return d.getHours() * 60 + d.getMinutes();
};
export const slotDoctors = (dayWins, unit, minutes) => {
  const docs = [];
  (dayWins || []).forEach(w => {
    if (
      w.doctor &&
      !w.exam &&
      w.unit === unit &&
      minutes >= hmToMin(w.start) &&
      minutes < hmToMin(w.end) &&
      !docs.includes(w.doctor)
    )
      docs.push(w.doctor);
  });
  return docs;
};
export const ownsSlot = (task, win, dayWins) => {
  if (!win?.doctor || !task?.unit) return true;
  const docs = slotDoctors(dayWins, task.unit, taskMinutes(task));
  // fora de qualquer faixa: pesa na unidade inteira, como sempre — MENOS quando o
  // médico gravado tem faixa nesta unidade no dia (item 442: o paciente das 10:30
  // do Dr. Gustavo, com a faixa dele até 10:30, é dele, não do médico da tarde)
  if (!docs.length) {
    const dayDocs = (dayWins || [])
      .filter(w => w.doctor && !w.exam && w.unit === task.unit)
      .map(w => w.doctor);
    if (task.doctor && dayDocs.includes(task.doctor))
      return win.doctor === task.doctor;
    return true;
  }
  // um médico só naquele minuto: é dele, seja qual for o nome gravado, e NÃO entra
  // na conta da hora de outro médico da unidade que ainda não começou a atender
  if (docs.length === 1) return win.doctor === docs[0];
  const owner = docs.includes(task.doctor) ? task.doctor : docs[0];
  return win.doctor === owner;
};

export const blockKey = (dateStr, time, unit) => `${dateStr}|${time}|${unit}`;

// 🩺 item 297 (30/09, equipe: "este bloco da janela dos médicos está aparecendo
// diversos pacientes duplicados ocupando agendamentos disponíveis… quando
// apagamos um duplicado todos somem"): na janela do MÉDICO cada agendamento
// ocupa SÓ o bloco em que começa. Antes valia a sobreposição pela duração
// presumida (consulta 15 min, exame 30 min): numa janela de blocos de 10 min a
// mesma consulta aparecia em 2 ou 3 horários e roubava vaga livre.
// Sala cirúrgica e agenda de exames continuam por sobreposição (lá o
// procedimento pode mesmo durar mais que um bloco).
export const occupiesSlot = ({
  taskStart,
  duration,
  slotStart,
  block,
  win,
}) => {
  const slotEnd = slotStart + (Number(block) || 15);
  if (win && win.doctor) return taskStart >= slotStart && taskStart < slotEnd;
  return taskStart < slotEnd && taskStart + duration > slotStart;
};

// modalidades de consulta — alimentam a ocupação por tipo e o formulário.
// item 210: entra 'teleconsulta' (trilho próprio na Agenda, cor violeta).
export const MODALITIES = [
  { key: 'avaliacao', label: 'Avaliação', color: '#1D4ED8' },
  { key: 'retorno', label: 'Retorno', color: '#E8BE16' },
  { key: 'pos_op', label: 'Pós-operatório', color: '#E879F9' }, // item 234
  { key: 'exames', label: 'Exames', color: '#0E7F6A' },
  { key: 'teleconsulta', label: 'Teleconsulta', color: '#4C1D95' },
];

// 🎨 item 234 (25/09, pedido dele: "cada coisa precisa ter a sua própria cor"
// + "agenda geral" com CAMADAS): os 6 TIPOS de agendamento. Cada tipo tem cor
// própria e vira uma camada que liga/desliga na Agenda; o balão veste a cor
// do TIPO (a unidade virou uma etiqueta pequena). `kind` = trilho antigo que
// o backend e o painel de Agendamentos ainda usam; `resource` = o que o tipo
// ocupa (janela do médico, janela de exames, sala cirúrgica ou nada/online).
// ♿ item 423 (26/11, Dr. Henrique é daltônico): as 6 cores foram escolhidas
// no simulador (normal, deuteranopia, protanopia e tritanopia) para nenhum par
// se confundir — hoje Avaliação × Teleconsulta ficavam IGUAIS para ele. Cor
// clara (retorno, pós-op) leva `strong` = o tom escuro para letra e botão.
const mkType = t => ({
  ...t,
  grad: `linear-gradient(135deg, ${t.deep}, ${t.strong || t.color})`,
  grad2: `linear-gradient(135deg, ${t.color}, ${t.light})`,
  grad3: `linear-gradient(135deg, ${t.light}, ${t.pale})`,
  hero: `linear-gradient(135deg, ${t.dark} 0%, ${t.deep} 55%, ${t.light} 100%)`,
});
export const TYPES = [
  mkType({
    key: 'avaliacao',
    label: 'Avaliação',
    noun: 'avaliação',
    plural: 'avaliações',
    article: 'a',
    icon: 'i-lucide-stethoscope',
    color: '#1D4ED8',
    deep: '#1E3A8A',
    light: '#60A5FA',
    pale: '#BFDBFE',
    dark: '#172554',
    kind: 'consultas',
    modality: 'avaliacao',
    resource: 'doctor',
    hint: 'primeira consulta com o médico, nas unidades',
  }),
  mkType({
    key: 'retorno',
    label: 'Retorno',
    noun: 'retorno',
    plural: 'retornos',
    article: 'o',
    icon: 'i-lucide-rotate-ccw',
    color: '#E8BE16',
    strong: '#8A6A00',
    deep: '#8A6A00',
    light: '#F5D74A',
    pale: '#FDF0B0',
    dark: '#4A3A00',
    kind: 'consultas',
    modality: 'retorno',
    resource: 'doctor',
    hint: 'volta ao médico depois de exames ou tratamento',
  }),
  mkType({
    key: 'pos_op',
    label: 'Pós-operatório',
    noun: 'pós-operatório',
    plural: 'pós-operatórios',
    article: 'o',
    icon: 'i-lucide-heart-pulse',
    color: '#E879F9',
    strong: '#A21CAF',
    deep: '#86198F',
    light: '#F0ABFC',
    pale: '#FAE8FF',
    dark: '#4A044E',
    kind: 'consultas',
    modality: 'pos_op',
    resource: 'doctor',
    hint: 'revisão depois da cirurgia',
  }),
  mkType({
    key: 'exames',
    label: 'Exame',
    noun: 'exame',
    plural: 'exames',
    article: 'o',
    icon: 'i-lucide-scan-eye',
    color: '#0E7F6A',
    deep: '#0B5E4F',
    light: '#2FB89C',
    pale: '#A7EBDD',
    dark: '#063B32',
    kind: 'exames',
    modality: 'exames',
    resource: 'exam',
    hint: 'pentacam, OCT, topografia… na janela de exames',
  }),
  mkType({
    key: 'teleconsulta',
    label: 'Teleconsulta',
    noun: 'teleconsulta',
    plural: 'teleconsultas',
    article: 'a',
    icon: 'i-lucide-video',
    color: '#4C1D95',
    deep: '#3B0F7A',
    light: '#7C4DD6',
    pale: '#DDD6FE',
    dark: '#2E1065',
    kind: 'teleconsultas',
    modality: 'teleconsulta',
    resource: 'online',
    hint: 'consulta por vídeo, sem unidade',
  }),
  mkType({
    key: 'cirurgia',
    label: 'Cirurgia',
    noun: 'cirurgia',
    plural: 'cirurgias',
    article: 'a',
    icon: 'i-lucide-slice',
    color: '#C2410C',
    deep: '#8A2C06',
    light: '#F08A4B',
    pale: '#FED7AA',
    dark: '#431407',
    kind: 'cirurgias',
    modality: null,
    resource: 'surgery',
    hint: 'sala cirúrgica das clínicas parceiras',
  }),
];
export const TYPE_BY_KEY = Object.fromEntries(TYPES.map(t => [t.key, t]));

// 🎨 item 290 (29/09, pedido dele: "parecido com o Google Agenda, mudar as
// cores"): as 12 cores que a equipe pode dar a UM agendamento para se
// organizar. Vale para todos; sem cor = cor padrão do tipo. A lista é a
// MESMA do servidor (Task::COLORS) — cor fora dela o servidor recusa.
export const TASK_COLORS = [
  { value: '#DC2626', label: 'Tomate' },
  { value: '#DB2777', label: 'Pitaya' },
  { value: '#EA580C', label: 'Tangerina' },
  { value: '#EAB308', label: 'Banana' },
  { value: '#84CC16', label: 'Limão' },
  { value: '#16A34A', label: 'Kiwi' },
  { value: '#0D9488', label: 'Hortelã' },
  { value: '#0891B2', label: 'Piscina' },
  { value: '#2563EB', label: 'Mirtilo' },
  { value: '#7C3AED', label: 'Uva' },
  { value: '#86198F', label: 'Ameixa' },
  { value: '#475569', label: 'Grafite' },
];
const TASK_COLOR_SET = new Set(TASK_COLORS.map(c => c.value));
// cor escolhida pela equipe (só se for da lista) ou null
// sinal de presença no balão da grade: ✓ verde (foi) · ✕ vermelho (faltou)
// · ! âmbar (cirurgia: veio e não fez). Só LÊ o dado oficial `attendance`.
export const attendanceMarkOf = task => {
  const surgery = task?.task_type === 'cirurgia';
  if (task?.attendance === 'attended') {
    return {
      sign: '✓',
      cls: 'cv-ag-ev-mark-ok',
      title: surgery ? 'Realizada' : 'Compareceu',
    };
  }
  if (task?.attendance === 'missed') {
    return {
      sign: '✕',
      cls: 'cv-ag-ev-mark-no',
      title: surgery ? 'Não veio' : 'Faltou',
    };
  }
  if (task?.attendance === 'attended_not_done') {
    return { sign: '!', cls: 'cv-ag-ev-mark-warn', title: 'Veio e não fez' };
  }
  return null;
};
// ✅ item 300 (30/09): CONFIRMOU a consulta. O dado oficial é `confirmed_at`
// (SIM ao lembrete, card na coluna "Consulta Confirmada" ou a equipe marcou na
// Agenda). O ✅ que a equipe digitava no nome também vale — e sai do nome, para
// o selo ser um só. `declined_at` = respondeu NÃO ao lembrete.
const TYPE_PREFIX =
  /^(Consulta|Teleconsulta|Exame|Cirurgia|P[oó]s-operat[oó]rio):\s*/i;
const HAND_CHECK = /^\s*✅\s*/;
const bareTitle = task => String(task?.title || '').replace(TYPE_PREFIX, '');
export const patientNameOf = task => bareTitle(task).replace(HAND_CHECK, '');
export const handConfirmed = task => HAND_CHECK.test(bareTitle(task));
export const isConfirmed = task =>
  !task?.canceled_at && (Boolean(task?.confirmed_at) || handConfirmed(task));
export const isDeclined = task =>
  !task?.canceled_at && !isConfirmed(task) && Boolean(task?.declined_at);
export const confirmationTitle = task => {
  if (!isConfirmed(task)) return '';
  if (!task.confirmed_at) return 'Paciente confirmou (marcado pela equipe)';
  const at = new Date(task.confirmed_at);
  const when = `${at.toLocaleDateString('pt-BR', { day: '2-digit', month: '2-digit' })} às ${at.toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' })}`;
  return `Paciente confirmou a consulta em ${when}`;
};
// 🏥 item 300: de quem é o paciente (escolha obrigatória no formulário)
export const ORIGINS = [
  {
    key: 'cevico',
    label: 'CEVICO',
    icon: 'i-lucide-eye',
    color: '#152C61',
    hint: 'Paciente nosso: etiqueta cevico, card no CRM da CEVICO e lembrete pela caixa da CEVICO.',
  },
  {
    key: 'oftalmofacil',
    label: 'Oftalmofácil',
    icon: 'i-lucide-hospital',
    color: '#0D9488',
    hint: 'Paciente do Oftalmofácil: etiqueta of_agenda, card no CRM do Oftalmofácil e lembrete só pela caixa do Oftalmofácil — sem IA.',
  },
];
export const ORIGIN_BY_KEY = Object.fromEntries(ORIGINS.map(o => [o.key, o]));
// 🧭 item 362: COMO O PACIENTE CHEGOU (informado pela equipe; espelho de Crm::LeadChannel)
export const LEAD_CHANNELS = [
  {
    key: 'google_anuncio',
    label: 'Google anúncio',
    title: 'Google · anúncio',
    icon: 'i-lucide-search',
    color: '#0a84ff',
  },
  {
    key: 'google_busca',
    label: 'Google busca/site',
    title: 'Google · busca ou site',
    icon: 'i-lucide-globe',
    color: '#0891b2',
  },
  {
    key: 'meta_anuncio',
    label: 'Insta/Face anúncio',
    title: 'Instagram / Facebook · anúncio',
    icon: 'i-lucide-megaphone',
    color: '#bf5af2',
  },
  {
    key: 'instagram_perfil',
    label: 'Insta perfil/bio',
    title: 'Instagram · perfil ou bio',
    icon: 'i-lucide-instagram',
    color: '#db2777',
  },
  {
    key: 'whatsapp_direto',
    label: 'WhatsApp direto',
    title: 'WhatsApp direto (salvou o número, veio sozinho)',
    icon: 'i-lucide-message-circle',
    color: '#16a34a',
  },
  {
    key: 'ligacao',
    label: 'Ligação',
    title: 'Ligação telefônica',
    icon: 'i-lucide-phone',
    color: '#d97706',
  },
  {
    key: 'indicacao',
    label: 'Indicação',
    title: 'Indicação de paciente',
    icon: 'i-lucide-heart-handshake',
    color: '#dc2626',
  },
  {
    key: 'parceiro',
    label: 'Médico/parceiro',
    title: 'Médico ou parceiro',
    icon: 'i-lucide-stethoscope',
    color: '#0d9488',
  },
  {
    key: 'balcao',
    label: 'Passou aqui',
    title: 'Passou na clínica (balcão)',
    icon: 'i-lucide-building-2',
    color: '#152C61',
  },
  {
    key: 'outro',
    label: 'Outro',
    title: 'Outro',
    icon: 'i-lucide-circle-help',
    color: '#6b7280',
  },
];
export const LEAD_CHANNEL_BY_KEY = Object.fromEntries(
  LEAD_CHANNELS.map(o => [o.key, o])
);
// origem para MOSTRAR: a escolhida no formulário ou, no que veio do hub, o parceiro
export const originOf = task => {
  if (task?.origin && ORIGIN_BY_KEY[task.origin])
    return ORIGIN_BY_KEY[task.origin];
  if (task?.source === 'oftalmofacil' && task.source_detail)
    return ORIGIN_BY_KEY.oftalmofacil;
  return null;
};
export const taskColorOf = task => {
  const hex = String(task?.color || '').toUpperCase();
  return TASK_COLOR_SET.has(hex) ? hex : null;
};
// a "Agenda geral" (todas as camadas ligadas) veste um tom neutro
export const GENERAL_TYPE = mkType({
  key: 'geral',
  label: 'Agenda geral',
  noun: 'agendamento',
  plural: 'agendamentos',
  article: 'o',
  icon: 'i-lucide-layers',
  color: '#475569',
  deep: '#1E293B',
  light: '#94A3B8',
  pale: '#CBD5E1',
  dark: '#0F172A',
  kind: null,
  modality: null,
  resource: null,
  hint: 'todos os tipos juntos — ligue e desligue as camadas',
});
// 🔁 item 368 (23/10, ele: "quando o agente reagenda… fica a mesma cor de retorno; as
// meninas se confundem — precisa ter uma outra corzinha"): REAGENDADA tem cor própria,
// azul-piscina, em toda tela. O âmbar do "Remarcada" era quase o dourado do Retorno.
// Na Agenda a consulta continua com a cor do TIPO (avaliação × retorno muda valor e
// lembrete) e ganha o contorno + o ↻ azul-piscina.
// ♿ item 423: na Agenda o contorno virou TRACEJADO escuro (o azul-piscina sumia
// nos balões azuis para quem é daltônico); a cor fica para os selos de texto
export const RESCHEDULED_COLOR = '#0891B2';
export const isRescheduled = task =>
  Number(task?.rescheduled_count) > 0 && !task?.canceled_at;
export const rescheduledTitle = task => {
  const n = Number(task?.rescheduled_count) || 0;
  return n > 1 ? `Reagendada ${n} vezes` : 'Reagendada';
};
export const typeOf = task => {
  if (!task) return 'avaliacao';
  if (task.task_type === 'cirurgia') return 'cirurgia';
  return TYPE_BY_KEY[task.modality] ? task.modality : 'avaliacao';
};
// ?kind=consultas (links antigos) → camadas
export const LEGACY_KIND_TO_TYPES = {
  consultas: ['avaliacao', 'retorno', 'pos_op'],
  teleconsultas: ['teleconsulta'],
  exames: ['exames'],
  cirurgias: ['cirurgia'],
};
export const modalityFor = key =>
  MODALITIES.find(m => m.key === (key || 'avaliacao')) || MODALITIES[0];

// varre um intervalo de dias e devolve estatísticas + primeiras vagas livres:
// tasks = consultas (com due_at); blockedSet = Set de blockKey.
// byModality: blocos ocupados POR TIPO de consulta (avaliação/retorno/exames)
// 23/09: igual ao servidor (Crm::AgendaSlots) — uma consulta COM unidade só
// ocupa o bloco daquela unidade; sem unidade ocupa em todas. Teleconsultas
// (unidade 'online') não ocupam bloco físico nenhum.
export const scanAgenda = ({
  windows,
  tasks,
  blockedSet,
  blockedDays = new Set(),
  from,
  days,
  freeLimit = 3,
  futureOnly = false,
  pastOnly = false,
  // ⚖️ item 422: com a régua de carga ligada o encaixe conta (2 no mesmo
  // horário = 2) — a mesma conta dos robôs (Crm::AgendaSlots.window_load)
  countStacked = false,
  // 🗂️ agendas independentes (28/11): com os minutos de cada agenda, a faixa do
  // médico vira duas grades (avaliação e retorno/pós-op) e cada uma conta só os
  // seus; `blockedList` deixa o cadeado valer por agenda (lockCovers)
  laneSteps = null,
  blockedList = null,
}) => {
  const occupied = new Set();
  const stacked = new Map();
  const modalityByKey = new Map();
  const laneTasks = new Map(); // "data|unidade|agenda" → [{ min, mod, unit, doctor }]
  const slotTasks = new Map(); // blockKey → [{ min, mod, unit, doctor }] (item 441)
  tasks.forEach(t => {
    if (!t.due_at) return;
    if (t.unit === ONLINE_UNIT) return;
    const d = new Date(t.due_at);
    const hm = `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`;
    const mod = t.modality || 'avaliacao'; // consulta sem tipo = avaliação
    const key = blockKey(dateKey(d), hm, t.unit || '');
    occupied.add(key);
    stacked.set(key, (stacked.get(key) || 0) + 1);
    if (!modalityByKey.has(key)) modalityByKey.set(key, mod);
    const rec = {
      min: d.getHours() * 60 + d.getMinutes(),
      mod,
      unit: t.unit || '',
      doctor: t.doctor || '',
    };
    slotTasks.set(key, [...(slotTasks.get(key) || []), rec]);
    const laneKey = `${dateKey(d)}|${t.unit || ''}|${laneOfTask(t)}`;
    laneTasks.set(laneKey, [...(laneTasks.get(laneKey) || []), rec]);
  });
  // 🩺 item 441: na faixa do médico, só as consultas de quem é o DONO do horário
  // (dois médicos no mesmo minuto e unidade = agendas independentes)
  const inLaneSlot = (dk, win, start, block, dayWins) =>
    [win.unit, '']
      .filter((u, i, arr) => arr.indexOf(u) === i)
      .flatMap(u => laneTasks.get(`${dk}|${u}|${win.lane}`) || [])
      .filter(x => x.min >= start && x.min < start + block)
      .filter(x => ownsSlot(x, win, dayWins));
  const gridsOf = win =>
    laneSteps && windowLanes(win).length
      ? windowLanes(win).map(lane => laneWindow(win, lane, laneSteps))
      : [win];
  const byLane = {};

  const now = new Date();
  let total = 0;
  let filled = 0;
  const byModality = {};
  const freeSlots = [];

  for (let i = 0; i < days; i += 1) {
    const day = new Date(from);
    day.setDate(day.getDate() + i);
    const dow = day.getDay();
    // fim de semana bloqueado — salvo abertura pontual naquela data (item 375)
    if ((dow === 0 || dow === 6) && !windows.some(w => w.date === dateKey(day)))
      continue;
    if (blockedDays.has(dateKey(day))) continue; // dia fechado inteiro

    // 🧩 item 441: as faixas EFETIVAS do dia (abertura unida à rotina = um bloco
    // só, sem contar em dobro o trecho sobreposto; turnos ajustados no lugar da rotina)
    const dayWins = dayWindows(windows, day);
    dayWins.flatMap(gridsOf).forEach(win => {
      slotsFor(win).forEach(slot => {
        const key = blockKey(dateKey(day), slot, win.unit);
        const locked =
          win.lane && blockedList
            ? blockedList.some(b =>
                lockCovers(b, { date: dateKey(day), unit: win.unit, slot, win })
              )
            : blockedSet.has(key);
        if (locked) return; // fechado com cadeado — fora da conta

        const slotDate = new Date(`${dateKey(day)}T${slot}`);
        if (futureOnly && slotDate <= now) return;
        if (pastOnly && slotDate > now) return;

        total += 1;
        if (win.lane) {
          // 🗂️ grade de uma agenda: só os agendamentos dela, do início do bloco até o próximo
          const here = inLaneSlot(
            dateKey(day),
            win,
            hmToMin(slot),
            Number(win.block) || 15,
            dayWins
          );
          if (!byLane[win.lane]) byLane[win.lane] = { total: 0, filled: 0 };
          const lane = byLane[win.lane];
          lane.total += 1;
          if (here.length) {
            const n = countStacked ? here.length : 1;
            filled += n;
            lane.filled += n;
            byModality[here[0].mod] = (byModality[here[0].mod] || 0) + 1;
          } else if (
            win.lane === EVALUATION_LANE && // horário livre oferecido = de avaliação
            freeSlots.length < freeLimit &&
            slotDate > now
          ) {
            freeSlots.push({ day: new Date(day), slot, win });
          }
          return;
        }
        const noUnitKey = blockKey(dateKey(day), slot, '');
        if (win.doctor) {
          // 🩺 item 441: faixa do médico = só as consultas do dono do horário
          const here = [
            ...(slotTasks.get(key) || []),
            ...(key !== noUnitKey ? slotTasks.get(noUnitKey) || [] : []),
          ].filter(x => ownsSlot(x, win, dayWins));
          if (here.length) {
            filled += countStacked ? here.length : 1;
            byModality[here[0].mod] = (byModality[here[0].mod] || 0) + 1;
          } else if (freeSlots.length < freeLimit && slotDate > now) {
            freeSlots.push({ day: new Date(day), slot, win });
          }
          return;
        }
        const isTaken = occupied.has(key) || occupied.has(noUnitKey);
        if (isTaken) {
          filled += countStacked
            ? Math.max(
                1,
                (stacked.get(key) || 0) + (stacked.get(noUnitKey) || 0)
              )
            : 1;
          const mod =
            modalityByKey.get(key) ||
            modalityByKey.get(noUnitKey) ||
            'avaliacao';
          byModality[mod] = (byModality[mod] || 0) + 1;
        } else if (freeSlots.length < freeLimit && slotDate > now) {
          freeSlots.push({ day: new Date(day), slot, win });
        }
      });
    });
  }

  Object.values(byLane).forEach(l => {
    l.pct = l.total ? Math.round((l.filled / l.total) * 100) : 0;
  });
  return {
    total,
    filled,
    freeSlots,
    byModality,
    byLane,
    pct: total ? Math.round((filled / total) * 100) : 0,
  };
};

// ── 💰 item 324 (05/10): VALOR do agendamento ─────────────────────────
// O servidor (Crm::AppointmentPrice) é quem decide o valor que vai na
// mensagem; aqui é a MESMA regra para o card mostrar antes de salvar:
// lançado à mão → "Valor: X" escrito na observação → "R$ X" escrito no TIPO
// DE CONSULTA (item 340) → pré-configurado do tipo (particular por médico,
// exames, avaliação, retorno, pós-op) → outro "R$ X" na observação → valor
// padrão. 🤖 item 340: o que a IA gravava na observação até a auditoria
// ("Valor da consulta: R$ 150" fixo, bloco "Reagendada pela IA:") não conta.
export const moneyToNumber = text => {
  const t = String(text ?? '')
    .trim()
    .replace(/^R\$\s*/i, '');
  if (/^\d+\.\d{1,2}$/.test(t)) return Number(t);
  if (!/^\d[\d.]*(,\d{1,2})?$/.test(t)) return null;
  return Number(t.replace(/\./g, '').replace(',', '.'));
};
export const formatMoney = n =>
  Number(n).toLocaleString('pt-BR', {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  });
// "150" → "R$ 150,00" · "sem custo" → "sem custo"
export const priceLabel = text => {
  const n = moneyToNumber(text);
  return n === null ? String(text ?? '') : `R$ ${formatMoney(n)}`;
};
const foldText = s =>
  String(s ?? '')
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase()
    .trim();
const sumPrices = values => {
  const numbers = values.map(moneyToNumber).filter(n => n !== null);
  if (!numbers.length) return String(values[0] ?? '');
  return formatMoney(numbers.reduce((a, b) => a + b, 0));
};
const PRICE_TYPES = ['avaliacao', 'retorno', 'pos_op', 'teleconsulta'];
export const PRICE_TYPE_LABELS = {
  avaliacao: 'Avaliação',
  retorno: 'Retorno',
  pos_op: 'Pós-operatório (1º)',
  teleconsulta: 'Teleconsulta',
};
// o pré-configurado do tipo: { text, label } ou null
export const presetAppointmentPrice = (prices, appt) => {
  if (!prices || appt.kind === 'cirurgias') return null;
  if (appt.particular && appt.doctor) {
    const hit = Object.entries(prices.particular || {}).find(
      ([doctor]) => foldText(doctor) === foldText(appt.doctor)
    );
    if (hit && hit[1])
      return { text: hit[1], label: `particular · ${appt.doctor}` };
  }
  if (appt.kind === 'exames' || appt.modality === 'exames') {
    const wanted = foldText(appt.procedure);
    const hits = (prices.exames || []).filter(
      e => e.price && e.name && wanted.includes(foldText(e.name))
    );
    if (!hits.length) return null;
    return {
      text: sumPrices(hits.map(e => e.price)),
      label: hits.map(e => e.name).join(' + '),
    };
  }
  // 🩺 19/10: avaliação com especialista — o problema escrito ("avaliação
  // retina", "glaucoma") puxa o valor do especialista (só na avaliação)
  if (!appt.modality || appt.modality === 'avaliacao') {
    const wanted = foldText(appt.procedure);
    const special = (prices.especiais || []).find(
      e => e.price && e.name && wanted.includes(foldText(e.name))
    );
    if (special)
      return { text: special.price, label: `avaliação de ${special.name}` };
  }
  const type = PRICE_TYPES.includes(appt.modality)
    ? appt.modality
    : 'avaliacao';
  const text = prices[type];
  return text ? { text, label: PRICE_TYPE_LABELS[type].toLowerCase() } : null;
};
// 🤖 item 340: a observação sem as linhas que a IA escrevia nos blocos
// antigos (mesma regra de Crm::AppointmentPrice.human_notes). Num parágrafo
// com o carimbo "— agendado pela IA", tudo até o carimbo é da IA; o bloco
// "Reagendada pela IA:" sem carimbo é dela inteiro; sem carimbo, só o
// "Valor da consulta: R$ 150" fixo que abre a observação é da IA.
const VALUE_PATTERN = /valor\s*:\s*(?:R\$\s*)?([\d.]+(?:,\d{1,2})?)/i;
const REAL_PATTERN = /R\$\s*([\d.]+(?:,\d{1,2})?)/i;
const AI_FIXED_VALUE_LINE = /^\s*Valor da consulta:\s*R\$\s*150(?:,00)?\s*$/i;
const AI_STAMP_LINE = /agendado pela IA\s*$/i;
const AI_RESCHEDULE_LINE = /^\s*Reagendada pela IA:/i;
export const humanNotes = text =>
  String(text ?? '')
    .split(/\n[ \t]*\n/)
    .flatMap((paragraph, index) => {
      const lines = paragraph.split('\n');
      let stamp = -1;
      lines.forEach((line, i) => {
        if (AI_STAMP_LINE.test(line)) stamp = i;
      });
      let aiUntil = -1;
      if (stamp >= 0) aiUntil = stamp;
      else if (AI_RESCHEDULE_LINE.test(lines[0] || ''))
        aiUntil = lines.length - 1;
      else if (index === 0 && AI_FIXED_VALUE_LINE.test(lines[0] || ''))
        aiUntil = 0;
      return lines.filter((_line, i) => i > aiUntil);
    })
    .join('\n');
// só letras e números: "Amor Saúde Tatuapé" → "amorsaudetatuape"
const squashText = s => foldText(s).replace(/[^a-z0-9]/g, '');
// 🤝 item 386: parceiro do hub (task.source_detail) com valor combinado
// (cirurgia fica fora; com mais de um nome casando vale o mais específico)
export const partnerAppointmentPrice = (prices, appt) => {
  if (!prices || appt.kind === 'cirurgias' || appt.source !== 'oftalmofacil')
    return null;
  const provider = squashText(appt.source_detail);
  if (!provider) return null;
  const hit = (prices.parceiros || [])
    .filter(e => {
      const key = squashText(e.name);
      return e.price && key && provider.includes(key);
    })
    .sort((a, b) => squashText(b.name).length - squashText(a.name).length)[0];
  return hit
    ? { text: hit.price, source: 'parceiro', label: `combinado · ${hit.name}` }
    : null;
};
// o valor que VALE para o agendamento: { text, source, label }
export const effectiveAppointmentPrice = (prices, appt) => {
  const manual = (appt.charges || []).filter(c =>
    String(c.amount || '').trim()
  );
  if (manual.length)
    return {
      text: sumPrices(manual.map(c => c.amount)),
      source: 'manual',
      label: 'lançado à mão neste card',
    };
  // 🤝 item 386: consulta que veio de um PARCEIRO do Oftalmofácil com valor
  // combinado (Ajustes → Valores → Parceiros) — mesma regra de Crm::AppointmentPrice
  const partner = partnerAppointmentPrice(prices, appt);
  if (partner) return partner;
  const notes = humanNotes(appt.description);
  const explicit = VALUE_PATTERN.exec(notes);
  if (explicit)
    return {
      text: sumPrices([explicit[1]]),
      source: 'observacao',
      label: 'escrito na observação',
    };
  const written =
    VALUE_PATTERN.exec(appt.procedure || '') ||
    REAL_PATTERN.exec(appt.procedure || '');
  if (written)
    return {
      text: sumPrices([written[1]]),
      source: 'procedimento',
      label: 'escrito no tipo de consulta',
    };
  const surgery = appt.kind === 'cirurgias';
  const preset = surgery ? null : presetAppointmentPrice(prices, appt);
  if (preset)
    return {
      ...preset,
      source: 'preset',
      label: `pré-configurado · ${preset.label}`,
    };
  const loose = REAL_PATTERN.exec(notes);
  if (loose)
    return {
      text: sumPrices([loose[1]]),
      source: 'observacao',
      label: 'escrito na observação',
    };
  if (surgery) return null;
  return {
    text: '',
    source: 'padrao',
    label: 'valor padrão do lembrete de confirmação',
  };
};

// 🩺 AGENDAMENTO EFICIENTE 1.0 (27/11, combinado do Guilherme com o Dr. Henrique):
// a avaliação (consulta nova) é a demorada — no máximo N por hora e uma a cada
// 15 minutos (quarto de hora do relógio: 08:00–08:14, 08:15–08:29…). Retorno,
// pós-op e exame ficam de fora. Mesma conta do servidor (Crm::AgendaSlots).
// `others` = minutos do dia (h*60+m) das OUTRAS avaliações da mesma unidade.
export const evaluationLoad = ({ others = [], at, hourlyCap, quarterCap }) => {
  const hour = others.filter(
    m => Math.floor(m / 60) === Math.floor(at / 60)
  ).length;
  const quarter = others.filter(
    m => Math.floor(m / 15) === Math.floor(at / 15)
  ).length;
  return {
    hour: hour + 1,
    quarter: quarter + 1,
    overHour: hour + 1 > hourlyCap,
    overQuarter: quarter + 1 > quarterCap,
  };
};

// horários (minutos) da faixa onde mais uma avaliação cabe na regra, do mais
// perto ao mais longe de `at` (devolvidos na ordem do relógio)
export const spacedEvaluationSlots = ({
  slots = [],
  others = [],
  at,
  hourlyCap,
  quarterCap,
  limit = 3,
}) =>
  slots
    .filter(m => m !== at && !others.includes(m))
    .filter(m => {
      const load = evaluationLoad({ others, at: m, hourlyCap, quarterCap });
      return !load.overHour && !load.overQuarter;
    })
    .sort((a, b) => Math.abs(a - at) - Math.abs(b - at) || a - b)
    .slice(0, limit)
    .sort((a, b) => a - b);
