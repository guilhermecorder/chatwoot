<script setup>
// 🎛️ item 441 (30/11, ele: "em vez de estender, adicionar mais horários à agenda
// dele atual… a gente só precisa que ele ajuste esse bloco"): EDITOR DO DIA.
// Mostra os turnos que valem hoje para o médico naquela unidade (rotina da semana
// + aberturas, já unidas) e deixa incluir, tirar e mudar horários SÓ nesta data.
// Salvar grava aberturas com `replace` (neste dia valem só estes turnos; a rotina
// da semana deste médico nesta unidade não entra). "Voltar à rotina da semana"
// apaga o ajuste. As consultas marcadas nunca são mexidas: quem ficar fora do
// horário novo aparece num aviso antes de salvar.
import { ref, computed, watch } from 'vue';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import CrmAPI from 'dashboard/api/crm';
import {
  DOCTORS,
  TYPE_BY_KEY,
  resolveWindows,
  resolveOpenWindows,
  dayWindows,
  isPacedWindow,
  isReplaceOpening,
  isSoloWindow,
  reservedFor,
  resolveLaneSteps,
  isAppointmentTask,
  kindOf,
  patientNameOf,
  hexToRgbSpaced,
  dateKey,
} from 'dashboard/helper/cevicoAgenda';

const props = defineProps({
  doctor: { type: String, required: true },
  unit: { type: String, required: true },
  date: { type: String, required: true }, // AAAA-MM-DD
  dateEditable: { type: Boolean, default: false },
  units: { type: Object, default: () => ({}) },
});
const emit = defineEmits(['close', 'closeDoctorDay']);

const store = useStore();
const settings = useMapGetter('crm/getSettings');
const allTasks = useMapGetter('tasks/getTasks');

const PACES = [10, 15, 20, 30];
const WEEKDAY = [
  'domingo',
  'segunda',
  'terça',
  'quarta',
  'quinta',
  'sexta',
  'sábado',
];
const parseKey = key => new Date(`${key}T12:00:00`);
const hmToMin = hm => {
  const [h, m] = String(hm || '0:0')
    .split(':')
    .map(Number);
  return h * 60 + (m || 0);
};
const shortDate = key => key.split('-').reverse().slice(0, 2).join('/');
const doctorColor = computed(
  () => DOCTORS.find(d => d.name === props.doctor)?.color || '#64748B'
);
const unitLabel = computed(() => props.units[props.unit]?.label || props.unit);

const day = ref(props.date);
const turnos = ref([]);
const pace = ref(15);
const saving = ref(false);
const outsideAsk = ref(null); // pacientes que ficam fora (pede confirmação)
let uid = 0;
const nextUid = () => {
  uid += 1;
  return uid;
};

const titleText = computed(() => {
  if (!day.value) return `Agenda de ${props.doctor}`;
  const d = parseKey(day.value);
  return `Agenda de ${props.doctor} · ${WEEKDAY[d.getDay()]}, ${shortDate(day.value)} · ${unitLabel.value}`;
});

// aberturas gravadas (formato do servidor) — a lista que o Salvar regrava
const rawOpenings = computed(() =>
  Array.isArray(settings.value?.agenda_open_days)
    ? settings.value.agenda_open_days.filter(o => o && o.date)
    : []
);
const isMine = o =>
  o.date === day.value && o.doctor === props.doctor && o.unit === props.unit;
const hasAdjust = computed(() => rawOpenings.value.some(isMine));

// os blocos que valem no dia para este médico nesta unidade
const effectiveToday = key =>
  dayWindows(
    [...resolveWindows(settings.value), ...resolveOpenWindows(settings.value)],
    parseKey(key)
  )
    .filter(w => w.doctor === props.doctor && w.unit === props.unit)
    .sort((a, b) => hmToMin(a.start) - hmToMin(b.start));

const load = key => {
  outsideAsk.value = null;
  if (!key) return;
  const wins = effectiveToday(key);
  turnos.value = wins.length
    ? wins.map(w => ({
        uid: nextUid(),
        start: w.start,
        end: w.end,
        // reserva da faixa (ex.: só pós-operatório) segue com o turno
        only: reservedFor(w),
        // faixa SEM ENCAIXE (item 415) continua sem encaixe e com a grade dela
        solo: isSoloWindow(w),
        ownBlock: Number(w.block) || 15,
      }))
    : [{ uid: nextUid(), start: '08:00', end: '12:00', only: [] }];
  const paced = wins.find(isPacedWindow);
  pace.value = paced
    ? Number(paced.block) || 15
    : Number(resolveLaneSteps(settings.value).avaliacao) || 15;
  if (!PACES.includes(pace.value)) pace.value = 15;
};
watch(day, load, { immediate: true });

const addTurno = () => {
  const last = turnos.value[turnos.value.length - 1];
  const from = last ? hmToMin(last.end) + 60 : 8 * 60;
  const hm = m =>
    `${String(Math.floor(m / 60) % 24).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`;
  turnos.value.push({
    uid: nextUid(),
    start: hm(Math.min(from, 20 * 60)),
    end: hm(Math.min(from + 120, 22 * 60)),
    only: [],
  });
};
const removeTurno = i => turnos.value.splice(i, 1);
const onlyLabel = t => t.only.map(k => TYPE_BY_KEY[k]?.label || k).join(' + ');

// ── conferência antes de salvar ──
const problem = computed(() => {
  if (!day.value) return 'Escolha a data.';
  if (!turnos.value.length)
    return `Deixe pelo menos um turno. Para ${props.doctor} não atender neste dia, use "Fechar neste dia" abaixo.`;
  const bad = turnos.value.find(
    t => !t.start || !t.end || hmToMin(t.end) <= hmToMin(t.start)
  );
  if (bad) return 'Em cada turno, o "até" precisa ser depois do "das".';
  const sorted = [...turnos.value].sort(
    (a, b) => hmToMin(a.start) - hmToMin(b.start)
  );
  for (let i = 1; i < sorted.length; i += 1) {
    if (hmToMin(sorted[i].start) < hmToMin(sorted[i - 1].end))
      return `Os turnos ${sorted[i - 1].start}–${sorted[i - 1].end} e ${sorted[i].start}–${sorted[i].end} se sobrepõem: junte num turno só ou ajuste os horários.`;
  }
  return '';
});

// pacientes deste médico no dia que ficariam fora dos turnos novos
const outsidePatients = () => {
  const inside = m =>
    turnos.value.some(t => m >= hmToMin(t.start) && m < hmToMin(t.end));
  return (allTasks.value || [])
    .filter(
      t =>
        t.due_at &&
        !t.canceled_at &&
        isAppointmentTask(t) &&
        !['cirurgias', 'exames', 'teleconsultas'].includes(kindOf(t)) &&
        t.doctor === props.doctor &&
        t.unit === props.unit
    )
    .map(t => ({ t, at: new Date(t.due_at) }))
    .filter(({ at }) => dateKey(at) === day.value)
    .filter(({ at }) => !inside(at.getHours() * 60 + at.getMinutes()))
    .sort((a, b) => a.at - b.at)
    .map(({ t, at }) => ({
      id: t.id,
      hm: `${String(at.getHours()).padStart(2, '0')}:${String(at.getMinutes()).padStart(2, '0')}`,
      name: patientNameOf(t),
    }));
};
const outsideText = computed(() => {
  const list = outsideAsk.value || [];
  const names = list
    .slice(0, 4)
    .map(p => `${p.hm} ${p.name}`)
    .join(', ');
  const more = list.length > 4 ? ` e mais ${list.length - 4}` : '';
  return `${list.length === 1 ? '1 paciente fica' : `${list.length} pacientes ficam`} fora do horário novo: ${names}${more}. As consultas não mudam; a equipe remarca se precisar.`;
});

// formato do servidor (mesmo do stripOpening da aba Abrir e fechar)
const strip = o => {
  const base = {
    date: o.date,
    doctor: o.doctor,
    unit: o.unit,
    start: o.start,
    end: o.end,
    block: Number(o.block) || 15,
  };
  if (isReplaceOpening(o)) base.replace = true;
  if (reservedFor(o).length) base.only = reservedFor(o);
  if (isSoloWindow(o)) base.solo = true;
  return base;
};
const persist = async (list, message) => {
  saving.value = true;
  try {
    await CrmAPI.updateAgendaOpenDays(list.map(strip));
    await store.dispatch('crm/fetchSettings');
    useAlert(message);
    emit('close');
  } catch {
    useAlert('Não consegui salvar a agenda do dia.');
  } finally {
    saving.value = false;
  }
};

const save = async (force = false) => {
  if (saving.value || problem.value) return;
  if (!force) {
    const out = outsidePatients();
    if (out.length) {
      outsideAsk.value = out;
      return;
    }
  }
  outsideAsk.value = null;
  const sorted = [...turnos.value].sort(
    (a, b) => hmToMin(a.start) - hmToMin(b.start)
  );
  const mine = sorted.map(t => ({
    date: day.value,
    doctor: props.doctor,
    unit: props.unit,
    start: t.start,
    end: t.end,
    block: t.solo ? t.ownBlock : pace.value,
    replace: true,
    ...(t.only.length ? { only: t.only } : {}),
    ...(t.solo ? { solo: true } : {}),
  }));
  await persist(
    [...rawOpenings.value.filter(o => !isMine(o)), ...mine],
    `Agenda de ${props.doctor} em ${shortDate(day.value)}: ${sorted.map(t => `${t.start}–${t.end}`).join(' e ')} ✓`
  );
};

const backToRoutine = () =>
  persist(
    rawOpenings.value.filter(o => !isMine(o)),
    `Agenda de ${props.doctor} em ${shortDate(day.value)} voltou à rotina da semana ✓`
  );

const closeDoctorDay = () =>
  emit('closeDoctorDay', { date: day.value, doctor: props.doctor });

const vars = computed(() => ({
  '--cv': doctorColor.value,
  '--cv-deep': doctorColor.value,
  '--cv-rgb': hexToRgbSpaced(doctorColor.value),
  '--cv-deep-rgb': hexToRgbSpaced(doctorColor.value),
}));
</script>

<template>
  <Teleport to="body">
    <div class="cv-page cv-overlay">
      <div
        class="ag3-veu fixed inset-0 z-[60] flex items-center justify-center p-3 sm:p-4"
        @click.self="emit('close')"
      >
        <div
          class="cv-modal cv-ag-pop w-full max-w-md flex flex-col max-h-[calc(100dvh-1.5rem)]"
          :style="vars"
          role="dialog"
          aria-modal="true"
        >
          <div class="cv-modal-head flex items-center gap-3">
            <span class="i-lucide-sliders-horizontal text-xl shrink-0" />
            <h2 class="text-base font-bold flex-1 min-w-0">{{ titleText }}</h2>
            <button
              class="cv-glass-btn cv-iconbtn shrink-0"
              title="Fechar"
              @click="emit('close')"
            >
              <span class="i-lucide-x" />
            </button>
          </div>

          <div class="p-5 space-y-4 overflow-y-auto flex-1 min-h-0">
            <p class="text-xs text-n-slate-10">
              Vale só para esta data. A rotina da semana não muda; nos outros
              dias tudo continua como está.
            </p>

            <label v-if="dateEditable" class="block">
              <span class="text-xs font-semibold text-n-slate-11">Data</span>
              <input v-model="day" type="date" class="cv-input w-full mt-1" />
            </label>

            <div class="space-y-2">
              <p class="text-xs font-semibold text-n-slate-11">
                Turnos deste dia
              </p>
              <div
                v-for="(t, i) in turnos"
                :key="t.uid"
                class="flex items-center gap-2 flex-wrap"
              >
                <span class="text-xs text-n-slate-10 w-8">Das</span>
                <input
                  v-model="t.start"
                  type="time"
                  step="300"
                  class="cv-input ag3-hora"
                />
                <span class="text-xs text-n-slate-10">até</span>
                <input
                  v-model="t.end"
                  type="time"
                  step="300"
                  class="cv-input ag3-hora"
                />
                <button
                  class="cv-btn cv-btn-ghost cv-btn-sm"
                  title="Tirar este turno"
                  @click="removeTurno(i)"
                >
                  <span class="i-lucide-trash-2 text-xs" />
                  <span class="sr-only">Tirar turno</span>
                </button>
                <span
                  v-if="t.only.length"
                  class="cv-chip cv-amber"
                  title="Turno reservado: segue reservado depois de salvar"
                  >só {{ onlyLabel(t) }}</span>
              </div>
              <button class="cv-btn cv-btn-ghost cv-btn-sm" @click="addTurno">
                <span class="i-lucide-plus text-xs" /> Adicionar turno
              </button>
            </div>

            <div class="space-y-1.5">
              <p class="text-xs font-semibold text-n-slate-11">
                Avaliações a cada
              </p>
              <div class="flex flex-wrap gap-1.5">
                <button
                  v-for="p in PACES"
                  :key="p"
                  class="cv-btn cv-btn-sm"
                  :class="pace === p ? '' : 'cv-btn-ghost'"
                  :aria-pressed="pace === p"
                  @click="pace = p"
                >
                  {{ p }} min
                </button>
              </div>
              <p class="text-[11px] text-n-slate-10">
                Os robôs marcam uma avaliação a cada {{ pace }} minutos nestes
                turnos.
              </p>
            </div>

            <p
              v-if="problem"
              class="text-xs text-n-ruby-11 bg-n-ruby-2 rounded-lg px-3 py-2"
            >
              {{ problem }}
            </p>
            <button
              v-if="!turnos.length"
              class="cv-btn cv-btn-ghost cv-btn-sm cv-btn-danger"
              :disabled="saving"
              @click="closeDoctorDay"
            >
              <span class="i-lucide-lock text-xs" /> Fechar neste dia
            </button>

            <div
              v-if="outsideAsk"
              class="rounded-lg px-3 py-2 bg-n-amber-2 text-n-amber-12 text-xs space-y-2"
            >
              <p>{{ outsideText }}</p>
              <div class="flex flex-wrap gap-2">
                <button
                  class="cv-btn cv-btn-sm"
                  :disabled="saving"
                  @click="save(true)"
                >
                  Salvar mesmo assim
                </button>
                <button
                  class="cv-btn cv-btn-ghost cv-btn-sm"
                  @click="outsideAsk = null"
                >
                  Voltar
                </button>
              </div>
            </div>
          </div>

          <div class="cv-modal-foot flex flex-wrap gap-2">
            <button
              class="cv-btn flex-1"
              :disabled="saving || Boolean(problem) || Boolean(outsideAsk)"
              @click="save(false)"
            >
              {{ saving ? 'Salvando…' : 'Salvar' }}
            </button>
            <button
              v-if="hasAdjust"
              class="cv-btn cv-btn-ghost"
              :disabled="saving"
              title="Apaga o ajuste desta data: volta a valer a rotina da semana"
              @click="backToRoutine"
            >
              Voltar à rotina da semana
            </button>
          </div>
        </div>
      </div>
    </div>
  </Teleport>
</template>
