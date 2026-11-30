<script setup>
// 📡 ITEM 434 — RADAR DO AGENDAMENTO: o cartão de configuração (só
// administrador mexe). Passadas em horário fixo nas colunas do Atendente de
// Agendamento; em cada conversa a IA lê tudo e decide: agendar, retomar,
// encerrar, anotar o adiamento, chamar a equipe ou nada.
//   1. modo: desligado · sombra (só registra o que faria) · ativo
//   2. horários das passadas e fim de semana
//   3. colunas, motor da leitura e limites
//   4. mensagem modelo de quem já saiu das 24 h do WhatsApp (por caixa)
//   5. placar das últimas passadas + "Passar agora"
// Config da conta em ai_config.scheduling_radar (Crm::SchedulingRadar.config).
import { ref, computed, onMounted } from 'vue';
import { useAlert } from 'dashboard/composables';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import CrmAPI from 'dashboard/api/crm';

const data = ref(null);
const saving = ref(false);
const passing = ref(false);
const moreOpen = ref(false);

const radar = computed(() => data.value?.radar || {});
const cfg = computed(() => radar.value.config || {});
const canEdit = computed(() => data.value?.can_configure === true);
const locked = computed(() => !canEdit.value || saving.value);
const state = computed(() => {
  if (!cfg.value.enabled) return 'desligado';
  return cfg.value.mode === 'ativo' ? 'ativo' : 'sombra';
});

const load = async () => {
  try {
    const { data: body } = await CrmAPI.getSchedulingWatch();
    data.value = body;
  } catch {
    useAlert('Não consegui carregar o radar do agendamento');
  }
};
onMounted(load);

const save = async (patch, message) => {
  if (locked.value) return;
  saving.value = true;
  try {
    const { data: body } = await CrmAPI.updateSchedulingRadar(patch);
    data.value = body;
    if (message) useAlert(message);
  } catch {
    useAlert('Erro ao salvar o radar do agendamento');
  } finally {
    saving.value = false;
  }
};

const MODES = [
  {
    key: 'desligado',
    label: 'Desligado',
    sub: 'Não passa. O vigia e os lembretes automáticos seguem como estão hoje.',
    patch: { enabled: false },
  },
  {
    key: 'sombra',
    label: 'Sombra',
    sub: 'Lê, decide e registra o que FARIA em cada conversa. Não envia mensagem, não grava consulta e não abre tarefa.',
    patch: { enabled: true, mode: 'sombra' },
  },
  {
    key: 'ativo',
    label: 'Ativo',
    sub: 'Age: devolve ao Atendente para agendar ou retomar, manda o modelo fora das 24 h, encerra, anota a chamada de volta e abre tarefa.',
    patch: { enabled: true, mode: 'ativo' },
  },
];
const setMode = mode => save(mode.patch, `Radar do agendamento: ${mode.label}`);

// ── horários ──
const timesText = ref('');
const startTimes = () => {
  timesText.value = (cfg.value.times || []).join(', ');
};
const saveTimes = () => {
  const times = timesText.value
    .split(/[,;\s]+/)
    .map(t => t.trim())
    .filter(Boolean);
  save({ times }, 'Horários das passadas gravados').then(startTimes);
};

// ── colunas ──
const stages = computed(() => radar.value.stages || []);
const NO_CARD = 'sem_card';
const toggleStage = stage => {
  if (stage.slot === NO_CARD) {
    save(
      { no_card: !stage.on },
      `Contato sem card: ${stage.on ? 'fora do' : 'no'} radar`
    );
    return;
  }
  const chosen = stages.value
    .filter(s => s.slot !== NO_CARD && (s.slot === stage.slot ? !s.on : s.on))
    .map(s => Number(s.slot));
  save(
    { stage_ids: chosen },
    `Coluna ${stage.name}: ${stage.on ? 'fora do' : 'no'} radar`
  );
};

// ── limites (chips) ──
const LIMITS = [
  {
    key: 'days',
    label: 'Olha conversas com fala do paciente nos últimos',
    values: [3, 7, 14, 30],
    unit: v => `${v} dias`,
  },
  {
    key: 'resumes_per_day',
    label: 'Retomadas por conversa por dia',
    values: [1, 2, 3],
    unit: v => `${v}`,
  },
  {
    key: 'messages_per_inbox',
    label: 'Teto de mensagens do radar por caixa por dia',
    values: [10, 20, 30, 50, 100],
    unit: v => `${v}`,
  },
  {
    key: 'bookings_per_day',
    label: 'Teto de conversas devolvidas para AGENDAR por dia',
    values: [5, 10, 15, 30],
    unit: v => `${v}`,
  },
];
const MORE_LIMITS = [
  {
    key: 'quiet_minutes',
    label: 'Conversa com mensagem há menos de (não mexe: está andando)',
    values: [30, 45, 60, 120],
    unit: v => `${v} min`,
  },
  {
    key: 'team_hours',
    label: 'Pessoa da equipe falou há menos de (não mexe: equipe conduzindo)',
    values: [1, 3, 6, 12, 24],
    unit: v => `${v} h`,
  },
  {
    key: 'templates_per_pass',
    label: 'Mensagens modelo por caixa em cada passada',
    values: [3, 5, 10, 20],
    unit: v => `${v}`,
  },
  {
    key: 'template_days',
    label: 'No máximo um modelo por conversa a cada',
    values: [3, 7, 14, 30],
    unit: v => `${v} dias`,
  },
  {
    key: 'reads_per_pass',
    label: 'Leituras da IA por passada (o resto fica para a seguinte)',
    values: [100, 200, 400, 600],
    unit: v => `${v}`,
  },
];
const setLimit = (limit, value) =>
  save({ [limit.key]: value }, `${limit.label}: ${limit.unit(value)}`);

// ── motor e modelo ──
const models = computed(() => radar.value.models || []);
const setModel = event =>
  save({ model: event.target.value }, 'Motor da leitura trocado');
const templateText = ref('');
const startTemplate = () => {
  templateText.value = cfg.value.template || '';
};
const saveTemplate = () =>
  save({ template: templateText.value.trim() }, 'Mensagem modelo gravada').then(
    startTemplate
  );
const inboxes = computed(() => radar.value.inboxes || []);
// nome comprido quebra DEPOIS do "_" (espaço invisível)
const breakable = name => String(name || '').replaceAll('_', '_​');

// ── passadas ──
const passes = computed(() => radar.value.passes || []);
const slotLabel = pass => {
  const [date, time, manual] = String(pass.slot || '').split(' ');
  const [, month, day] = (date || '').split('-');
  return `${day}/${month} ${time}${manual ? ' (pedida na hora)' : ''}`;
};
const PASS_STATUS = { ok: 'terminou', rodando: 'rodando', erro: 'com erro' };
const money = value => `US$ ${Number(value || 0).toFixed(3)}`;
const SCORE = [
  ['lidas', 'lidas'],
  ['agendar', 'para agendar'],
  ['retomadas', 'retomadas'],
  ['modelos', 'modelos'],
  ['encerradas', 'encerradas'],
  ['adiadas', 'adiadas'],
  ['equipe', 'para a equipe'],
  ['sem_acao', 'sem ação'],
];
const skipped = pass =>
  Object.values(pass.puladas || {}).reduce((sum, n) => sum + Number(n), 0);

const runNow = async () => {
  if (passing.value || locked.value) return;
  passing.value = true;
  try {
    await CrmAPI.runSchedulingRadarPass();
    useAlert('Passada pedida. O placar atualiza em instantes.');
    setTimeout(load, 10000);
  } catch {
    useAlert('Não consegui pedir a passada.');
  } finally {
    passing.value = false;
  }
};
</script>

<template>
  <div class="cv-ag-block p-5 sm:p-6">
    <div class="flex items-center gap-2 flex-wrap">
      <span class="i-lucide-satellite-dish text-lg text-amber-600" />
      <p class="cv-ag-block-title !mb-0 flex-1">Radar do agendamento</p>
      <Spinner v-if="saving" :size="14" class="text-n-brand" />
      <span
        v-if="data"
        class="cv-chip radar-state"
        :class="{
          'cv-green': state === 'ativo',
          'cv-amber': state === 'sombra',
          'cv-slate': state === 'desligado',
        }"
      >
        {{ state }}
      </span>
    </div>
    <span class="cv-ag-block-sub block mt-1">
      Em horário fixo, a IA passa pelas conversas das colunas do Atendente de
      Agendamento em que o paciente falou e ainda não tem consulta. Ela lê a
      conversa inteira e decide: agendar (o paciente já escolheu o horário),
      retomar de onde parou, encerrar, anotar a chamada de volta de quem adiou,
      passar para a equipe ou não fazer nada. Parceiro (Oftalmofácil),
      simulador, IA desligada de vez e etiqueta de parada nunca entram.
    </span>

    <div v-if="!data" class="py-6 flex justify-center">
      <Spinner :size="20" class="text-n-brand" />
    </div>

    <template v-else>
      <p v-if="!canEdit" class="text-[11px] text-n-slate-10 mt-3">
        Só administrador muda esta configuração.
      </p>

      <!-- ══ 1. modo ══ -->
      <div class="grid grid-cols-1 sm:grid-cols-3 gap-2 mt-4">
        <button
          v-for="m in MODES"
          :key="m.key"
          class="cv-sub p-3 text-left radar-mode"
          :class="state === m.key ? 'cv-sub-on' : ''"
          :disabled="locked"
          @click="setMode(m)"
        >
          <p class="text-sm font-semibold text-n-slate-12 m-0">
            {{ m.label }}
            <span v-if="state === m.key" class="i-lucide-check text-xs" />
          </p>
          <p class="text-[11px] text-n-slate-10 leading-relaxed mt-0.5 mb-0">
            {{ m.sub }}
          </p>
        </button>
      </div>
      <p
        v-if="state === 'ativo' && !radar.agent_live"
        class="cv-sub cv-amber p-3 mt-2 text-[11px] text-n-slate-11 radar-agent-off"
      >
        O Atendente de Agendamento não está ao vivo agora: dentro das 24 h o
        radar espera por ele (não manda nada no lugar).
      </p>

      <!-- ══ 2. horários ══ -->
      <div class="grid grid-cols-1 sm:grid-cols-2 gap-3 mt-4">
        <label class="block">
          <span class="text-[11px] text-n-slate-10">
            Horários das passadas (São Paulo, entre 8h e 20h, separados por
            vírgula)
          </span>
          <div class="flex gap-1.5">
            <input
              v-model="timesText"
              class="cv-input w-full text-sm radar-times"
              :placeholder="(cfg.times || []).join(', ')"
              :disabled="locked"
              @focus="timesText || startTimes()"
            />
            <button
              class="cv-btn cv-btn-sm"
              :disabled="locked || !timesText"
              @click="saveTimes"
            >
              Gravar
            </button>
          </div>
          <span class="text-[11px] text-n-slate-10 radar-times-now">
            Hoje: {{ (cfg.times || []).join(' · ') }}
          </span>
        </label>
        <div class="flex items-center gap-2 flex-wrap">
          <button
            class="cv-switch flex-shrink-0 radar-weekend"
            :class="cfg.weekend ? 'cv-switch-on' : ''"
            :disabled="locked"
            aria-label="Passar também no sábado e no domingo"
            @click="
              save(
                { weekend: !cfg.weekend },
                cfg.weekend
                  ? 'Radar só em dia útil'
                  : 'Radar também no fim de semana'
              )
            "
          />
          <span class="text-xs text-n-slate-11 flex-1 min-w-[160px]">
            Passar também no sábado e no domingo
          </span>
        </div>
      </div>

      <!-- ══ 3. colunas ══ -->
      <div class="mt-4 flex items-center gap-1.5 flex-wrap">
        <span class="text-[11px] text-n-slate-10 mr-1">Colunas do radar</span>
        <button
          v-for="stage in stages"
          :key="stage.slot"
          class="cv-chip radar-stage"
          :class="stage.on ? 'cv-chip-on' : ''"
          :disabled="locked"
          @click="toggleStage(stage)"
        >
          {{ stage.name }}
        </button>
        <span v-if="!stages.length" class="text-[11px] text-amber-600">
          O Atendente de Agendamento ainda não tem coluna marcada.
        </span>
      </div>

      <!-- ══ limites principais ══ -->
      <div
        v-for="limit in LIMITS"
        :key="limit.key"
        class="mt-2 flex items-center gap-1.5 flex-wrap"
      >
        <span class="text-[11px] text-n-slate-10 mr-1">{{ limit.label }}</span>
        <button
          v-for="value in limit.values"
          :key="`${limit.key}-${value}`"
          class="cv-chip radar-limit"
          :class="Number(cfg[limit.key]) === value ? 'cv-chip-on' : ''"
          :disabled="locked"
          @click="setLimit(limit, value)"
        >
          {{ limit.unit(value) }}
        </button>
      </div>

      <button
        class="cv-btn cv-btn-sm cv-btn-ghost mt-3 radar-more"
        @click="moreOpen = !moreOpen"
      >
        <span
          :class="moreOpen ? 'i-lucide-chevron-up' : 'i-lucide-chevron-down'"
          class="text-xs"
        />
        {{ moreOpen ? 'Menos ajustes' : 'Mais ajustes' }}
      </button>
      <div v-if="moreOpen" class="cv-sub p-3 mt-2">
        <div
          v-for="limit in MORE_LIMITS"
          :key="limit.key"
          class="mb-2 flex items-center gap-1.5 flex-wrap"
        >
          <span class="text-[11px] text-n-slate-10 mr-1">
            {{ limit.label }}
          </span>
          <button
            v-for="value in limit.values"
            :key="`${limit.key}-${value}`"
            class="cv-chip radar-limit"
            :class="Number(cfg[limit.key]) === value ? 'cv-chip-on' : ''"
            :disabled="locked"
            @click="setLimit(limit, value)"
          >
            {{ limit.unit(value) }}
          </button>
        </div>
        <label v-if="models.length" class="block mt-3">
          <span class="text-[11px] text-n-slate-10">
            Motor que lê as conversas (o padrão é o mais barato)
          </span>
          <select
            class="cv-input w-full text-sm radar-model"
            :value="cfg.model"
            :disabled="locked"
            @change="setModel"
          >
            <option
              v-if="!models.some(m => m.value === cfg.model)"
              :value="cfg.model"
            >
              {{ cfg.model }} (sem chave deste fornecedor: usa o plano B)
            </option>
            <option v-for="m in models" :key="m.value" :value="m.value">
              {{ m.label }}{{ m.hint ? ` · ${m.hint}` : '' }}
            </option>
          </select>
        </label>
      </div>

      <!-- ══ 4. mensagem modelo fora das 24 h ══ -->
      <div class="mt-6 pt-5 border-t border-n-weak">
        <p class="text-sm font-semibold text-n-slate-12 m-0">
          <span class="i-lucide-message-square-dashed text-base align-middle" />
          Quem já saiu das 24 h do WhatsApp
        </p>
        <p class="text-[11px] text-n-slate-10 leading-relaxed mt-1 mb-0">
          Fora das 24 h só mensagem modelo chega. O radar manda o modelo abaixo
          pela caixa da própria conversa (preenche só o nome do paciente), no
          máximo uma vez por conversa a cada
          {{ cfg.template_days }} dias. Caixa sem o modelo aprovado não envia: o
          caso fica na lista para a equipe.
        </p>
        <div class="flex gap-1.5 mt-2">
          <input
            v-model="templateText"
            class="cv-input w-full text-sm radar-template"
            :placeholder="cfg.template || 'sem modelo: não envia'"
            :disabled="locked"
            @focus="templateText || startTemplate()"
          />
          <button
            class="cv-btn cv-btn-sm"
            :disabled="locked"
            @click="saveTemplate"
          >
            Gravar
          </button>
        </div>
        <div class="space-y-1.5 mt-2">
          <div
            v-for="inbox in inboxes"
            :key="inbox.id"
            class="cv-row p-2.5 radar-inbox"
            :class="inbox.template_ok ? 'cv-green' : 'cv-amber'"
          >
            <p class="text-xs font-semibold text-n-slate-12 m-0 break-words">
              {{ inbox.name }}
              <span class="font-normal text-n-slate-10">
                ·
                {{
                  inbox.template_ok
                    ? `${breakable(cfg.template)} aprovado`
                    : inbox.template_note
                }}
              </span>
            </p>
            <p
              v-if="inbox.template_body"
              class="text-[11px] text-n-slate-11 leading-relaxed mt-1 mb-0 break-words"
            >
              {{ inbox.template_body }}
            </p>
          </div>
        </div>
      </div>

      <!-- ══ convivência ══ -->
      <div class="cv-sub cv-slate p-3 mt-4 text-[11px] text-n-slate-11">
        <p class="m-0 font-semibold text-n-slate-12">Com o radar ATIVO</p>
        <ul class="m-0 mt-1 pl-4 space-y-0.5">
          <li>
            O "Follow-up 24h" destas colunas manda só o primeiro toque (15 min);
            as cutucadas de 3 h, 13 h e 20 h deixam de sair. As etapas de 7 e 30
            dias continuam.
          </li>
          <li>
            O vigia para de usar as regras de texto: quem abre os casos da lista
            "Quase agendou" é a leitura da IA.
          </li>
          <li>
            O aviso por WhatsApp às responsáveis sai logo depois da passada do
            mesmo horário, só com o que sobrou para gente.
          </li>
          <li>
            Se uma passada falhar, as cutucadas voltam sozinhas até a seguinte.
          </li>
        </ul>
      </div>

      <!-- ══ 5. passadas ══ -->
      <div class="mt-6 pt-5 border-t border-n-weak">
        <div class="flex items-center gap-2 flex-wrap">
          <p class="text-sm font-semibold text-n-slate-12 m-0 flex-1">
            Últimas passadas
          </p>
          <button
            v-if="canEdit"
            class="cv-btn cv-btn-sm radar-run"
            :disabled="locked || passing || !cfg.enabled"
            :title="cfg.enabled ? '' : 'Ligue o radar (sombra ou ativo) antes'"
            @click="runNow"
          >
            <span class="i-lucide-play text-xs" />
            Passar agora
          </button>
        </div>
        <p v-if="!passes.length" class="text-[11px] text-n-slate-10 mt-2 mb-0">
          Nenhuma passada ainda.
        </p>
        <div class="space-y-1.5 mt-2">
          <div
            v-for="pass in passes"
            :key="pass.slot"
            class="cv-row p-2.5 radar-pass"
            :class="pass.status === 'erro' ? 'cv-red' : 'cv-slate'"
          >
            <p class="text-xs font-semibold text-n-slate-12 m-0">
              {{ slotLabel(pass) }}
              <span class="font-normal text-n-slate-10">
                · {{ pass.mode === 'ativo' ? 'ativo' : 'sombra' }} ·
                {{ PASS_STATUS[pass.status] || pass.status }} ·
                {{ money(pass.custo) }}
              </span>
            </p>
            <p
              class="text-[11px] text-n-slate-11 mt-1 mb-0 flex flex-wrap gap-x-3 gap-y-0.5"
            >
              <span v-for="[key, label] in SCORE" :key="key">
                <b>{{ pass[key] || 0 }}</b> {{ label }}
              </span>
              <span>
                <b>{{ skipped(pass) }}</b> fora da leitura (andando, equipe
                conduzindo, já tratadas…)
              </span>
              <span v-if="pass.erros" class="text-red-600">
                <b>{{ pass.erros }}</b> com erro
              </span>
            </p>
          </div>
        </div>
        <p class="text-[11px] text-n-slate-10 mt-2 mb-0">
          O que a IA leu e decidiu em cada conversa fica em Agendamentos → Quase
          agendou → Leituras da IA.
        </p>
      </div>
    </template>
  </div>
</template>
