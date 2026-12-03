<script setup>
// 📊 ITEM 459 (03/12): PESQUISA DE SATISFAÇÃO enviada à mão. Pedido dele:
// "um ambiente em que ela vai lá, aperta o botão envio de NPS, o próprio
// sistema já puxa as informações, ela só dá o OK, e a pessoa recebe a mensagem
// e o agente de IA já está pronto… bem simplificada".
// Molde: Indicações cirúrgicas (itens 402/410). Quem operou aparece sozinho
// (Agenda + colunas de pós-operatório); o dia certo vem das regras do NPS
// (LASIK 1 dia, PRK 29, catarata 15). O envio deixa a resposta com o
// Atendente de Pós-operatório por 10 dias (regra no servidor: Crm::NpsManual).
import { ref, computed, watch, onMounted } from 'vue';
import { useAlert } from 'dashboard/composables';
import CrmAPI from 'dashboard/api/crm';
import { useCevicoPalette } from 'dashboard/composables/useCevicoPalette';
import { useCevicoAccess } from 'dashboard/composables/useCevicoAccess';
import { openPatientChat } from 'dashboard/composables/useCevicoPatientChat';
import CevicoHero from 'dashboard/components-next/cevico/CevicoHero.vue';
import CevicoViewOnlyPill from 'dashboard/components-next/cevico/CevicoViewOnlyPill.vue';
import PeriodRuler from 'dashboard/components-next/cevico/PeriodRuler.vue';
import SkeletonScreen from 'dashboard/components-next/cevico/SkeletonScreen.vue';
import SatisfactionSendModal from './SatisfactionSendModal.vue';

const { canEdit } = useCevicoAccess();
const editable = computed(() => canEdit('agenda.pesquisa'));

const pal = useCevicoPalette({
  scope: 'crm:pesquisa',
  blocks: [{ id: 'fila', label: 'Fila', icon: 'i-lucide-list-checks' }],
});
const pageStyle = computed(() => pal.cvVars.value);

const TABS = [
  { key: 'para_enviar', label: 'Para enviar', icon: 'i-lucide-send' },
  { key: 'enviada', label: 'Esperando a nota', icon: 'i-lucide-hourglass' },
  { key: 'respondeu', label: 'Responderam', icon: 'i-lucide-smile' },
];
const EMPTY = {
  para_enviar: 'Ninguém operado neste período sem a pesquisa.',
  enviada: 'Nenhuma pesquisa esperando a nota.',
  respondeu: 'Ninguém respondeu neste período ainda.',
};
// as faixas da nota com a cor do botão da mensagem (🟢 🟢 🟡 🟠 🔴)
const BANDS = {
  '9-10': { label: '9 a 10', tone: 'cv-green', dot: '🟢' },
  '7-8': { label: '7 a 8', tone: 'cv-green', dot: '🟢' },
  '5-6': { label: '5 a 6', tone: 'cv-amber', dot: '🟡' },
  '3-4': { label: '3 a 4', tone: 'cv-amber', dot: '🟠' },
  '1-2': { label: '1 a 2', tone: 'cv-red', dot: '🔴' },
};
const MODEL_STATUS = {
  approved: { label: 'aprovado', tone: 'cv-green' },
  pending: { label: 'em análise', tone: 'cv-amber' },
  rejected: { label: 'recusado', tone: 'cv-red' },
  missing: { label: 'não pedido', tone: 'cv-slate' },
};

const period = ref({ preset: 'last90', from: '', to: '' });
const tab = ref('para_enviar');
const rows = ref([]);
const numbers = ref([]);
const template = ref('');
const isLoading = ref(false);
const loadError = ref('');
const composer = ref(null);
const showNumbers = ref(false);

const load = async () => {
  isLoading.value = true;
  loadError.value = '';
  try {
    const { data } = await CrmAPI.satisfactionSurveys({
      preset: period.value.preset,
      from: period.value.from,
      to: period.value.to,
    });
    rows.value = data.rows || [];
    numbers.value = data.numbers || [];
    template.value = data.template || '';
  } catch {
    loadError.value = 'Não deu para carregar a lista agora.';
  } finally {
    isLoading.value = false;
  }
};
onMounted(load);
watch(period, load, { deep: true });

const counts = computed(() =>
  TABS.reduce(
    (acc, t) => ({
      ...acc,
      [t.key]: rows.value.filter(r => r.status === t.key).length,
    }),
    {}
  )
);
const readyCount = computed(
  () =>
    rows.value.filter(r => r.status === 'para_enviar' && r.ready && !r.blocked)
      .length
);

// Para enviar: quem já está no dia (ou passou) primeiro, depois quem ainda é cedo;
// nas outras abas, o envio mais recente primeiro
// 0 no dia certo · 1 ainda cedo · 2 sem a cirurgia na Agenda · 3 bloqueado
const rank = r => {
  if (r.blocked) return 3;
  if (r.ready === null || r.ready === undefined) return 2;
  return r.ready ? 0 : 1;
};
const visible = computed(() => {
  const list = rows.value.filter(r => r.status === tab.value);
  if (tab.value !== 'para_enviar')
    return [...list].sort(
      (a, b) => new Date(b.sent_at || 0) - new Date(a.sent_at || 0)
    );
  return [...list].sort(
    (a, b) =>
      rank(a) - rank(b) ||
      String(a.ideal_on || '').localeCompare(String(b.ideal_on || ''))
  );
});
const groups = computed(() => {
  if (tab.value !== 'para_enviar') return [{ key: 'all', rows: visible.value }];
  const g = [
    { key: 'ready', label: 'No dia certo (ou já passou)', rows: [] },
    { key: 'early', label: 'Ainda cedo', rows: [] },
    {
      key: 'nodate',
      label: 'Sem a cirurgia na Agenda (confira antes de enviar)',
      rows: [],
    },
    { key: 'blocked', label: 'Não dá para enviar por aqui', rows: [] },
  ];
  visible.value.forEach(r => {
    g[rank(r)].rows.push(r);
  });
  return g.filter(x => x.rows.length);
});

const day = iso =>
  iso
    ? new Date(iso).toLocaleDateString('pt-BR', {
        day: '2-digit',
        month: '2-digit',
        timeZone: 'America/Sao_Paulo',
      })
    : '';
const ideal = iso => {
  if (!iso) return '';
  const [, m, d] = iso.split('-');
  return `${d}/${m}`;
};
const since = n => {
  if (n === null || n === undefined) return '';
  if (n <= 0) return 'hoje';
  return n === 1 ? 'há 1 dia' : `há ${n} dias`;
};

const openChat = row =>
  openPatientChat({ contactId: row.contact_id, phone: row.phone });
const onSent = updated => {
  rows.value = rows.value.map(r => (r.key === updated.key ? updated : r));
  composer.value = null;
  useAlert('📊 Pesquisa enviada. A nota aparece aqui quando o paciente tocar.');
};
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text, vue/no-static-inline-styles -->
  <div
    class="cv-page flex flex-col h-full w-full overflow-y-auto bg-n-surface-1"
    :style="pageStyle"
  >
    <div class="max-w-6xl mx-auto w-full p-4 sm:p-8">
      <CevicoHero
        :pal="pal"
        title="Pesquisa de satisfação"
        subtitle="Quem já operou aparece aqui. Um toque envia a pesquisa e o atendente de pós-operatório responde a nota."
        icon="i-lucide-smile-plus"
        :palette="false"
      >
        <template #chips>
          <span class="cv-glass-chip">
            <span class="i-lucide-send text-xs" />
            {{ readyCount }} no dia de enviar
          </span>
          <span v-if="counts.enviada" class="cv-glass-chip">
            <span class="i-lucide-hourglass text-xs" />
            {{ counts.enviada }} esperando a nota
          </span>
          <CevicoViewOnlyPill v-if="!editable" />
        </template>
        <PeriodRuler v-model="period" glass />
      </CevicoHero>

      <SkeletonScreen v-if="isLoading && !rows.length" variant="list" />

      <template v-else>
        <div
          v-if="loadError"
          class="cv-block cv-strip cv-red px-4 py-3.5 mb-8 flex items-center gap-3"
        >
          <p class="text-xs text-n-slate-11 flex-1">{{ loadError }}</p>
          <button class="cv-btn cv-btn-sm" @click="load">Tentar de novo</button>
        </div>

        <section class="cv-ag-block p-4 sm:p-7 mb-8">
          <div class="flex flex-wrap items-center gap-3 mb-5">
            <h2 class="cv-ag-block-title !mb-0">Pacientes do período</h2>
            <div class="cv-seg cv-seg-sm sm:ml-auto flex-wrap">
              <button
                v-for="t in TABS"
                :key="t.key"
                class="cv-seg-item"
                :class="tab === t.key ? 'cv-seg-on' : ''"
                @click="tab = t.key"
              >
                <span :class="t.icon" class="text-xs" />
                {{ t.label }}
                <span class="opacity-70">{{ counts[t.key] }}</span>
              </button>
            </div>
          </div>

          <div
            v-if="!visible.length"
            class="cv-sub p-8 text-center text-n-slate-10"
          >
            <span class="i-lucide-badge-check text-3xl block mx-auto mb-2" />
            <p class="text-sm">{{ EMPTY[tab] }}</p>
          </div>

          <div v-else class="space-y-6">
            <div v-for="g in groups" :key="g.key">
              <div v-if="g.label" class="flex items-center gap-2 mb-2.5">
                <h3 class="text-xs font-bold text-n-slate-12 m-0">
                  {{ g.label }}
                </h3>
                <span class="text-[11px] text-n-slate-10">
                  · {{ g.rows.length }}
                  {{ g.rows.length === 1 ? 'paciente' : 'pacientes' }}
                </span>
                <span class="flex-1 border-t border-n-weak" />
              </div>
              <ul class="space-y-2.5 list-none m-0 p-0">
                <li
                  v-for="row in g.rows"
                  :key="row.key"
                  class="cv-sub p-3.5 sm:p-4"
                >
                  <div class="flex flex-wrap items-start gap-x-4 gap-y-3">
                    <div class="min-w-0 flex-1 basis-56">
                      <div class="flex items-center gap-2 flex-wrap">
                        <span
                          class="text-sm font-semibold text-n-slate-12 truncate"
                          >{{ row.name }}</span
                        >
                        <span
                          v-if="row.status === 'respondeu' && BANDS[row.band]"
                          class="cv-chip cv-chip-on"
                          :class="BANDS[row.band].tone"
                        >
                          {{ BANDS[row.band].dot }} Nota
                          {{ BANDS[row.band].label }}
                        </span>
                      </div>
                      <p class="text-xs text-n-slate-11 mt-1">
                        <template v-if="row.surgery_at">
                          Cirurgia {{ day(row.surgery_at) }} ·
                          {{ since(row.days_since) }}
                          <template v-if="row.procedure">
                            · {{ row.procedure }}
                          </template>
                          <template v-if="row.doctor">
                            · {{ row.doctor }}
                          </template>
                        </template>
                        <template v-else>
                          Cirurgia não encontrada na Agenda
                        </template>
                      </p>
                      <p class="text-[11px] text-n-slate-10 mt-0.5">
                        <template v-if="row.phone">{{ row.phone }}</template>
                        <template v-if="row.stage">
                          · no CRM: {{ row.stage }}
                        </template>
                        <template
                          v-if="row.status === 'para_enviar' && row.ideal_on"
                        >
                          · dia de enviar: {{ ideal(row.ideal_on) }} ({{
                            row.rule
                          }}, {{ row.days_after }}
                          {{ row.days_after === 1 ? 'dia' : 'dias' }} depois)
                        </template>
                      </p>
                      <p
                        v-if="row.sent_at"
                        class="text-[11px] mt-1 flex items-center gap-1"
                        :class="
                          row.refused ? 'text-red-600' : 'text-n-slate-11'
                        "
                      >
                        <span
                          :class="
                            row.refused
                              ? 'i-lucide-triangle-alert'
                              : 'i-lucide-check-check'
                          "
                          class="text-xs"
                        />
                        <template v-if="row.refused">
                          A Meta recusou: {{ row.refused }}
                        </template>
                        <template v-else>
                          Enviada {{ day(row.sent_at) }}
                          <template v-if="row.sent_by">
                            · {{ row.sent_by }}
                          </template>
                          <template v-if="row.answered_at">
                            · respondeu {{ day(row.answered_at) }}
                          </template>
                        </template>
                      </p>
                      <p
                        v-else-if="row.blocked || row.refused"
                        class="text-[11px] mt-1 text-amber-600 dark:text-amber-400"
                      >
                        {{ row.blocked || row.refused }}
                      </p>
                    </div>

                    <div class="flex items-center gap-1.5 flex-wrap">
                      <button
                        class="flex items-center justify-center w-8 h-8 rounded-lg transition-transform hover:scale-110"
                        style="
                          color: #2563eb;
                          background: rgba(37, 99, 235, 0.1);
                        "
                        title="Abrir conversa"
                        @click.stop="openChat(row)"
                      >
                        <span class="i-lucide-message-circle-more text-lg" />
                      </button>
                      <button
                        v-if="
                          editable &&
                          row.status === 'para_enviar' &&
                          !row.blocked
                        "
                        class="cv-ag-act"
                        style="--a: #16a34a"
                        :class="row.ready ? 'cv-ag-act-on' : ''"
                        @click="composer = row"
                      >
                        <span class="i-lucide-send text-xs" />
                        Enviar pesquisa
                      </button>
                    </div>
                  </div>
                </li>
              </ul>
            </div>
          </div>
        </section>

        <!-- o modelo da pesquisa e o atendente de pós-operatório em cada número -->
        <section class="cv-ag-block p-4 sm:p-7 mb-8">
          <button
            class="w-full flex items-center gap-3 text-left"
            :aria-expanded="showNumbers"
            @click="showNumbers = !showNumbers"
          >
            <span class="cv-icon cv-icon-sm">
              <span class="i-lucide-messages-square text-xs" />
            </span>
            <span class="flex-1 min-w-0">
              <span class="block text-sm font-bold text-n-slate-12">
                A pesquisa em cada número
              </span>
              <span class="block text-[11px] text-n-slate-10">
                modelo {{ template }} na Meta e o atendente de pós-operatório
              </span>
            </span>
            <span
              class="text-base text-n-slate-10"
              :class="
                showNumbers ? 'i-lucide-chevron-up' : 'i-lucide-chevron-down'
              "
            />
          </button>
          <template v-if="showNumbers">
            <p class="text-[11px] text-n-slate-10 mt-4 mb-4">
              A pesquisa sai pelo número em que o paciente já conversa. Para
              sair, o modelo precisa estar aprovado pela Meta naquele número.
              Quando o paciente toca na nota, o sistema grava a nota e, por 10
              dias, quem responde é o atendente de pós-operatório (link do
              Google para 9 e 10, o que faltou para 7 e 8, formulário e equipe
              para as notas baixas). Pacientes do Oftalmofácil ficam fora.
            </p>
            <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3">
              <div
                v-for="n in numbers"
                :key="n.inbox_id"
                class="cv-sub p-4 flex flex-col gap-2"
              >
                <p class="text-sm font-semibold text-n-slate-12 truncate">
                  {{ n.inbox }}
                </p>
                <div class="flex flex-wrap gap-1.5">
                  <span class="cv-chip" :class="MODEL_STATUS[n.status].tone">
                    Modelo {{ MODEL_STATUS[n.status].label }}
                  </span>
                  <span
                    class="cv-chip"
                    :class="n.pos_op ? 'cv-green' : 'cv-slate'"
                  >
                    {{
                      n.pos_op
                        ? 'Pós-operatório ligado'
                        : 'Pós-operatório desligado'
                    }}
                  </span>
                </div>
              </div>
            </div>
          </template>
        </section>
      </template>
    </div>

    <SatisfactionSendModal
      v-if="composer"
      :row="composer"
      :page-style="pageStyle"
      @close="composer = null"
      @sent="onSent"
    />
  </div>
</template>
