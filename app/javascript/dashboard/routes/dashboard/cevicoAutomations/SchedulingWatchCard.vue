<script setup>
// 🔎 ITEM 433 — VIGIA DO AGENDAMENTO: o cartão de configuração (só
// administrador mexe). Dois blocos:
//   1. O vigia — liga/desliga, modo lista × ativo, alcance em horas e teto
//      diário de retomadas pela IA;
//   2. O aviso por WhatsApp para a responsável (11h e 14h) — caixa, mensagem
//      modelo, horários e uma linha por fase (nome, telefone, ligado).
// Config da conta em ai_config.scheduling_watch (Crm::SchedulingWatch.config).
import { ref, computed, onMounted } from 'vue';
import { useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import TemplatesPicker from 'dashboard/components/widgets/conversation/WhatsappTemplates/TemplatesPicker.vue';
import CrmAPI from 'dashboard/api/crm';

const inboxes = useMapGetter('inboxes/getInboxes');
const whatsappInboxes = computed(() =>
  (inboxes.value || []).filter(i => i.channel_type === 'Channel::Whatsapp')
);

const data = ref(null);
const saving = ref(false);
const pickingTemplate = ref(false);

const cfg = computed(() => data.value?.config || {});
const notify = computed(() => cfg.value.notify || {});
const canEdit = computed(() => data.value?.can_configure === true);
const locked = computed(() => !canEdit.value || saving.value);

// rascunho de nome e telefone de cada fase (preenchido com o que está gravado)
const drafts = ref({});
const syncDrafts = () => {
  const saved = data.value?.config?.notify?.phases || {};
  drafts.value = Object.fromEntries(
    Object.keys(data.value?.phases || {}).map(key => [
      key,
      { name: saved[key]?.name || '', phone: saved[key]?.phone || '' },
    ])
  );
};

const load = async () => {
  try {
    const { data: body } = await CrmAPI.getSchedulingWatch();
    data.value = body;
    syncDrafts();
  } catch {
    useAlert('Não consegui carregar o vigia do agendamento');
  }
};
onMounted(load);

const save = async (patch, message) => {
  if (locked.value) return;
  saving.value = true;
  try {
    const { data: body } = await CrmAPI.updateSchedulingWatch(patch);
    data.value = body;
    syncDrafts();
    if (message) useAlert(message);
  } catch {
    useAlert('Erro ao salvar o vigia do agendamento');
  } finally {
    saving.value = false;
  }
};
const saveNotify = (patch, message) => save({ notify: patch }, message);

const MODES = [
  {
    key: 'lista',
    label: 'Só lista',
    sub: 'Registra e mostra em Agendamentos → Quase agendou. Não manda nada e não abre tarefa.',
  },
  {
    key: 'ativo',
    label: 'Ativo',
    sub: 'A IA retoma sozinha o que é dela (uma vez por caso, entre 8h e 21h, dentro das 24 h do WhatsApp) e o resto vira tarefa no Meu Painel.',
  },
];
const HOURS = [24, 48, 72, 96, 168];
const CAPS = [5, 10, 15, 30, 50];
const hoursLabel = h => (h >= 48 ? `${h / 24} dias` : `${h} h`);

// ── aviso: caixa e modelo ──
const inboxName = computed(
  () => whatsappInboxes.value.find(i => i.id === notify.value.inbox_id)?.name
);
const setInbox = event => {
  const id = Number(event.target.value) || null;
  // trocar de caixa solta o modelo: cada número tem os seus modelos aprovados
  saveNotify(
    { inbox_id: id, template_params: {}, message_preview: '' },
    id ? 'Caixa do aviso escolhida' : 'Aviso sem caixa: não envia'
  );
};
const bodyOf = template =>
  (template.components || []).find(c => c.type === 'BODY')?.text || '';
// nome comprido quebra DEPOIS do "_" (espaço invisível), sem passar por baixo do botão
const breakable = name => String(name || '').replaceAll('_', '_​');
const useTemplate = template => {
  pickingTemplate.value = false;
  saveNotify(
    {
      template_params: {
        name: template.name,
        language: template.language,
        category: template.category,
      },
      message_preview: bodyOf(template),
    },
    `Modelo do aviso: ${template.name}`
  );
};
// modelo sugerido (texto aprovado pelo dono): um toque grava o nome e o corpo;
// só entrega depois de a Meta aprovar, na caixa em que o modelo foi criado
const suggested = computed(() => data.value?.suggested_template || null);
const useSuggested = () =>
  saveNotify(
    {
      template_params: {
        name: suggested.value.name,
        language: suggested.value.language,
        category: suggested.value.category,
      },
      message_preview: suggested.value.body,
    },
    `Modelo do aviso: ${suggested.value.name}`
  );
const removeTemplate = () =>
  saveNotify(
    { template_params: {}, message_preview: '' },
    'Modelo removido: o aviso não envia'
  );

// ── aviso: horários ──
const timesText = ref('');
const startTimes = () => {
  timesText.value = (notify.value.times || []).join(', ');
};
const saveTimes = () => {
  const times = timesText.value
    .split(/[,;\s]+/)
    .map(t => t.trim())
    .filter(Boolean);
  saveNotify({ times }, 'Horários do aviso gravados').then(startTimes);
};

// ── aviso: uma linha por fase (as mesmas fases dos painéis) ──
const phases = computed(() =>
  Object.entries(data.value?.phases || {}).map(([key, label]) => ({
    key,
    label,
    owner: data.value?.phase_owners?.[key] || '',
    ...(notify.value.phases?.[key] || {}),
  }))
);
const savePhase = phase => {
  const draft = drafts.value[phase.key];
  saveNotify(
    { phases: { [phase.key]: { name: draft.name, phone: draft.phone } } },
    `Responsável gravada: ${draft.name || phase.label}`
  );
};
const togglePhase = phase =>
  saveNotify(
    { phases: { [phase.key]: { enabled: !phase.enabled } } },
    `Aviso para ${phase.name || phase.label}: ${phase.enabled ? 'desligado' : 'ligado'}`
  );

const NOTICE_STATUS = { enviado: 'enviado', pulou: 'não saiu' };
</script>

<template>
  <div class="cv-ag-block p-5 sm:p-6">
    <div class="flex items-center gap-2 flex-wrap">
      <span class="i-lucide-radar text-lg text-amber-600" />
      <p class="cv-ag-block-title !mb-0 flex-1">Vigia do agendamento</p>
      <Spinner v-if="saving" :size="14" class="text-n-brand" />
      <button
        v-if="data"
        class="cv-switch cv-switch-lg vigia-enabled"
        :class="cfg.enabled ? 'cv-switch-on' : ''"
        :disabled="locked"
        aria-label="Ligar o vigia do agendamento"
        @click="
          save(
            { enabled: !cfg.enabled },
            cfg.enabled ? 'Vigia desligado' : 'Vigia ligado'
          )
        "
      />
    </div>
    <span class="cv-ag-block-sub block mt-1">
      A cada 15 minutos procura, nas caixas do Atendente de Agendamento, quem
      quis marcar a avaliação e ficou sem consulta: horário recusado pelo
      sistema, "reservado" que não foi gravado, parou a um passo, ficou sem
      resposta ou teve o dia negado. Parceiro (Oftalmofácil), simulador e
      paciente com a IA desligada de vez nunca entram.
    </span>

    <div v-if="!data" class="py-6 flex justify-center">
      <Spinner :size="20" class="text-n-brand" />
    </div>

    <template v-else>
      <p v-if="!canEdit" class="text-[11px] text-n-slate-10 mt-3">
        Só administrador muda esta configuração.
      </p>

      <!-- ══ 1. modo, alcance e teto ══ -->
      <div class="grid grid-cols-1 sm:grid-cols-2 gap-2 mt-4">
        <button
          v-for="m in MODES"
          :key="m.key"
          class="cv-sub p-3 text-left vigia-mode"
          :class="cfg.mode === m.key ? 'cv-sub-on' : ''"
          :disabled="locked"
          @click="save({ mode: m.key }, `Modo do vigia: ${m.label}`)"
        >
          <p class="text-sm font-semibold text-n-slate-12 m-0">
            {{ m.label }}
            <span v-if="cfg.mode === m.key" class="i-lucide-check text-xs" />
          </p>
          <p class="text-[11px] text-n-slate-10 leading-relaxed mt-0.5 mb-0">
            {{ m.sub }}
          </p>
        </button>
      </div>

      <div class="mt-4 flex items-center gap-1.5 flex-wrap">
        <span class="text-[11px] text-n-slate-10 mr-1">
          Olha conversas com fala do paciente nos últimos
        </span>
        <button
          v-for="h in HOURS"
          :key="`h-${h}`"
          class="cv-chip vigia-hours"
          :class="Number(cfg.hours) === h ? 'cv-chip-on' : ''"
          :disabled="locked"
          @click="save({ hours: h }, `Alcance do vigia: ${hoursLabel(h)}`)"
        >
          {{ hoursLabel(h) }}
        </button>
      </div>
      <div class="mt-2 flex items-center gap-1.5 flex-wrap">
        <span class="text-[11px] text-n-slate-10 mr-1">
          Teto de retomadas pela IA por dia
        </span>
        <button
          v-for="cap in CAPS"
          :key="`c-${cap}`"
          class="cv-chip vigia-cap"
          :class="Number(cfg.daily_cap) === cap ? 'cv-chip-on' : ''"
          :disabled="locked"
          @click="save({ daily_cap: cap }, `Até ${cap} retomadas por dia`)"
        >
          {{ cap }}
        </button>
      </div>

      <!-- ══ 2. aviso por WhatsApp para a responsável ══ -->
      <div class="mt-6 pt-5 border-t border-n-weak">
        <div class="flex items-center gap-2 flex-wrap">
          <span class="i-lucide-bell-ring text-base text-emerald-600" />
          <p class="text-sm font-semibold text-n-slate-12 m-0 flex-1">
            Aviso por WhatsApp para a responsável
          </p>
          <button
            class="cv-switch vigia-notify"
            :class="notify.enabled ? 'cv-switch-on' : ''"
            :disabled="locked"
            aria-label="Ligar o aviso por WhatsApp"
            @click="
              saveNotify(
                { enabled: !notify.enabled },
                notify.enabled ? 'Aviso desligado' : 'Aviso ligado'
              )
            "
          />
        </div>
        <p class="text-[11px] text-n-slate-10 leading-relaxed mt-1 mb-0">
          Em dia útil, nos horários abaixo, manda <b>uma</b> mensagem modelo
          para a responsável que tiver pelo menos 1 paciente em aberto. O
          sistema preenche as variáveis: <b v-pre>{{ 1 }}</b> o nome dela,
          <b v-pre>{{ 2 }}</b> quantos pacientes, <b v-pre>{{ 3 }}</b> o resumo
          (ex.: "3 com horário recusado, 2 sem resposta"). Só sai com o vigia
          ligado, com caixa e modelo escolhidos.
        </p>

        <div class="grid grid-cols-1 sm:grid-cols-2 gap-3 mt-3">
          <label class="block">
            <span class="text-[11px] text-n-slate-10">Caixa que envia</span>
            <select
              class="cv-input w-full text-sm vigia-inbox"
              :value="notify.inbox_id || ''"
              :disabled="locked"
              @change="setInbox"
            >
              <option value="">Nenhuma (não envia)</option>
              <option v-for="i in whatsappInboxes" :key="i.id" :value="i.id">
                {{ i.name }}
              </option>
            </select>
          </label>
          <label class="block">
            <span class="text-[11px] text-n-slate-10">
              Horários (São Paulo, separados por vírgula)
            </span>
            <div class="flex gap-1.5">
              <input
                v-model="timesText"
                class="cv-input w-full text-sm vigia-times"
                :placeholder="(notify.times || []).join(', ')"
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
          </label>
        </div>

        <!-- modelo -->
        <div class="cv-sub p-3 mt-3">
          <div class="flex items-start gap-2 flex-wrap">
            <div class="flex-1 min-w-[180px]">
              <p class="text-[11px] text-n-slate-10 m-0">Mensagem modelo</p>
              <p
                v-if="notify.template_params?.name"
                class="text-sm font-semibold text-n-slate-12 m-0 break-words [overflow-wrap:anywhere] vigia-template"
              >
                {{ breakable(notify.template_params.name) }}
              </p>
              <p v-else class="text-xs text-amber-600 m-0">
                Sem modelo: o aviso não envia.
              </p>
              <p
                v-if="notify.message_preview"
                class="text-[11px] text-n-slate-11 leading-relaxed mt-1 mb-0 break-words"
              >
                {{ notify.message_preview }}
              </p>
            </div>
            <template v-if="canEdit">
              <button
                class="cv-btn cv-btn-sm"
                :disabled="locked || !notify.inbox_id"
                :title="notify.inbox_id ? '' : 'Escolha a caixa primeiro'"
                @click="pickingTemplate = !pickingTemplate"
              >
                {{ notify.template_params?.name ? 'Trocar' : 'Escolher' }}
              </button>
              <button
                v-if="notify.template_params?.name"
                class="cv-btn cv-btn-sm cv-btn-ghost"
                :disabled="locked"
                @click="removeTemplate"
              >
                Remover
              </button>
            </template>
          </div>
          <div
            v-if="
              canEdit &&
              suggested &&
              notify.template_params?.name !== suggested.name
            "
            class="mt-2 flex items-center gap-2 flex-wrap"
          >
            <p class="text-[11px] text-n-slate-10 m-0 flex-1 min-w-[180px]">
              Sugerido: <b>{{ suggested.name }}</b> (só entrega depois de a Meta
              aprovar, na caixa em que o modelo foi criado).
            </p>
            <button
              class="cv-btn cv-btn-sm vigia-suggested"
              :disabled="locked || !notify.inbox_id"
              :title="notify.inbox_id ? '' : 'Escolha a caixa primeiro'"
              @click="useSuggested"
            >
              Usar o sugerido
            </button>
          </div>
          <div v-if="pickingTemplate && notify.inbox_id" class="mt-3">
            <p class="text-[11px] text-n-slate-10 mb-2">
              Modelos aprovados de {{ inboxName }}. As variáveis não precisam
              ser preenchidas aqui: o sistema preenche na hora do envio.
            </p>
            <TemplatesPicker
              :inbox-id="notify.inbox_id"
              @on-select="useTemplate"
            />
          </div>
        </div>

        <!-- responsáveis por fase -->
        <p class="text-[11px] text-n-slate-10 mt-4 mb-1.5">
          Responsável de cada fase. Nesta versão o vigia só gera casos da
          primeira fase; as outras duas ficam prontas para depois.
        </p>
        <div class="space-y-2">
          <div
            v-for="phase in phases"
            :key="phase.key"
            class="cv-row cv-slate p-3 vigia-phase"
          >
            <div class="flex items-center gap-2 flex-wrap">
              <p
                class="text-xs font-semibold text-n-slate-12 m-0 flex-1 min-w-[160px]"
              >
                {{ phase.label }}
                <span v-if="phase.owner" class="font-normal text-n-slate-10">
                  · painel de {{ phase.owner }}
                </span>
              </p>
              <button
                class="cv-switch flex-shrink-0"
                :class="phase.enabled ? 'cv-switch-on' : ''"
                :disabled="locked"
                :aria-label="`Aviso da fase ${phase.label}`"
                @click="togglePhase(phase)"
              />
            </div>
            <div
              v-if="canEdit && drafts[phase.key]"
              class="grid grid-cols-1 sm:grid-cols-[1fr_1fr_auto] gap-1.5 mt-2"
            >
              <input
                v-model="drafts[phase.key].name"
                class="cv-input w-full text-sm vigia-phase-name"
                :placeholder="phase.owner || 'Nome'"
                :disabled="locked"
              />
              <input
                v-model="drafts[phase.key].phone"
                class="cv-input w-full text-sm vigia-phase-phone"
                placeholder="+55 11 9XXXX-XXXX"
                inputmode="tel"
                :disabled="locked"
              />
              <button
                class="cv-btn cv-btn-sm"
                :disabled="locked"
                @click="savePhase(phase)"
              >
                Gravar
              </button>
            </div>
            <p v-else class="text-[11px] text-n-slate-10 mt-1 mb-0">
              {{ phase.name || 'sem responsável' }}
            </p>
          </div>
        </div>

        <!-- últimos avisos -->
        <div v-if="data.notices?.length" class="mt-4">
          <p class="text-[11px] text-n-slate-10 mb-1">Últimos avisos</p>
          <p
            v-for="n in data.notices"
            :key="n.key"
            class="text-[11px] text-n-slate-11 m-0"
          >
            {{ n.key.replace('|', ' · ') }} —
            <b>{{ NOTICE_STATUS[n.status] || n.status }}</b>
            <span v-if="n.count"> ({{ n.count }} em aberto)</span>
            <span v-if="n.reason">: {{ n.reason }}</span>
          </p>
        </div>
      </div>
    </template>
  </div>
</template>
