<script setup>
// 📊 ITEM 459 (03/12): a janela "Enviar pesquisa". O sistema já escolhe o
// número (onde o paciente conversa) e mostra a mensagem como o paciente vai
// receber; a pessoa só confere e dá o OK. Molde: IndicationMessageModal (410).
import { ref, computed, onMounted } from 'vue';
import { useAlert } from 'dashboard/composables';
import CrmAPI from 'dashboard/api/crm';
import { openPatientChat } from 'dashboard/composables/useCevicoPatientChat';

const props = defineProps({
  row: { type: Object, required: true },
  pageStyle: { type: Object, default: () => ({}) },
});
const emit = defineEmits(['close', 'sent']);

const data = ref(null);
const isLoading = ref(true);
const loadError = ref('');
const isSending = ref(false);
const inboxId = ref(0);

const STATUS = {
  approved: 'aprovado pela Meta',
  pending: 'em análise na Meta',
  rejected: 'recusado pela Meta',
  missing: 'ainda não pedido à Meta',
};
const INBOX_REASON = {
  conversa:
    'Escolhido pelo sistema: é o número em que o paciente já conversa com a clínica.',
  ultimo_contato:
    'Escolhido pelo sistema: o paciente nunca respondeu, este é o número do último contato com ele.',
  sem_conversa:
    'O paciente ainda não tem conversa com a clínica: o sistema escolheu um número com o modelo aprovado.',
};

onMounted(async () => {
  try {
    const { data: d } = await CrmAPI.satisfactionSurveyPreview(props.row.key);
    data.value = d;
    inboxId.value = d.inbox_id || d.inboxes?.[0]?.id || 0;
  } catch (e) {
    loadError.value =
      e?.response?.data?.error || 'Não deu para montar a mensagem agora.';
  } finally {
    isLoading.value = false;
  }
});

const inbox = computed(() =>
  (data.value?.inboxes || []).find(i => i.id === inboxId.value)
);
const chosen = computed(() =>
  (data.value?.inboxes || []).find(i => i.id === data.value?.inbox_id)
);
const switched = computed(
  () => data.value?.inbox_id && inboxId.value !== data.value.inbox_id
);
const approved = computed(() => inbox.value?.status === 'approved');
const canSend = computed(
  () =>
    !!data.value &&
    !data.value.blocked &&
    approved.value &&
    !isSending.value &&
    !!data.value.body
);

// *negrito* do WhatsApp aparece em negrito na prévia, como no celular
const bodyParts = computed(() =>
  String(data.value?.body || '')
    .split(/(\*[^*\n]+\*)/)
    .filter(Boolean)
    .map(t =>
      /^\*[^*\n]+\*$/.test(t)
        ? { text: t.slice(1, -1), bold: true }
        : { text: t, bold: false }
    )
);

const openChat = () =>
  openPatientChat({ contactId: props.row.contact_id, phone: props.row.phone });

const send = async () => {
  if (!canSend.value) return;
  isSending.value = true;
  try {
    const { data: d } = await CrmAPI.sendSatisfactionSurvey({
      key: props.row.key,
      inbox_id: inboxId.value,
    });
    emit('sent', d.row);
  } catch (e) {
    useAlert(e?.response?.data?.error || 'Não deu para enviar agora.');
  } finally {
    isSending.value = false;
  }
};
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text, vue/no-static-inline-styles -->
  <Teleport to="body">
    <div
      class="cv-page cv-overlay fixed inset-0 z-[80] flex items-end sm:items-center justify-center bg-black/50 p-0 sm:p-4"
      :style="pageStyle"
      @click.self="emit('close')"
    >
      <div
        class="cv-modal w-full sm:max-w-xl max-h-[92vh] flex flex-col !rounded-b-none sm:!rounded-b-3xl"
      >
        <div class="cv-modal-head !p-5">
          <div class="flex items-center gap-2 text-white/90">
            <span class="i-lucide-smile-plus text-base" />
            <p class="text-sm font-bold flex-1 truncate">
              Pesquisa para {{ row.name }}
            </p>
            <button
              class="cv-glass-btn cv-iconbtn"
              aria-label="Fechar"
              @click="emit('close')"
            >
              <span class="i-lucide-x text-sm" />
            </button>
          </div>
          <p class="text-xs text-white/85 mt-1">
            <template v-if="row.surgery_at">
              {{ row.procedure || 'Cirurgia' }} ·
              {{
                new Date(row.surgery_at).toLocaleDateString('pt-BR', {
                  timeZone: 'America/Sao_Paulo',
                })
              }}
            </template>
            <template v-else>Cirurgia não encontrada na Agenda</template>
          </p>
        </div>

        <div class="p-4 sm:p-5 overflow-y-auto flex flex-col gap-4">
          <p v-if="isLoading" class="text-xs text-n-slate-10 py-6 text-center">
            Montando a mensagem…
          </p>

          <div
            v-else-if="loadError"
            class="cv-block cv-strip cv-red px-4 py-3 text-xs text-n-slate-11"
          >
            {{ loadError }}
          </div>

          <template v-else-if="data">
            <div
              v-if="data.blocked"
              class="cv-block cv-strip cv-amber px-4 py-3 flex items-center gap-3"
            >
              <p class="text-xs text-n-slate-11 flex-1">{{ data.blocked }}</p>
              <button class="cv-btn cv-btn-sm" @click="openChat">
                Abrir conversa
              </button>
            </div>

            <div
              v-if="!row.ready && row.ideal_on"
              class="cv-block cv-strip cv-amber px-4 py-2.5 text-xs text-n-slate-11"
            >
              Ainda é cedo: o dia indicado para {{ row.rule }} é
              {{ row.ideal_on.split('-').reverse().slice(0, 2).join('/') }}. Dá
              para enviar antes, se fizer sentido.
            </div>

            <!-- 1 · por onde sai -->
            <section v-if="data.inboxes.length" class="cv-sub cv-nps-step">
              <header class="cv-nps-step-head">
                <span class="cv-nps-step-n">1</span>
                <span class="cv-nps-step-t">Por onde sai</span>
              </header>
              <select v-model="inboxId" class="cv-input w-full">
                <option v-for="i in data.inboxes" :key="i.id" :value="i.id">
                  {{ i.name }}
                  {{ i.talks ? '· conversa do paciente' : '' }}
                  · modelo {{ STATUS[i.status] }}
                </option>
              </select>
              <p
                v-if="switched"
                class="text-[11px] mt-2 text-amber-600 dark:text-amber-400"
              >
                Você trocou o número: o paciente pode estranhar uma mensagem
                vinda de outro WhatsApp.
                <button
                  class="underline font-semibold"
                  @click="inboxId = data.inbox_id"
                >
                  Voltar para {{ chosen?.name }}
                </button>
              </p>
              <p v-else class="text-[11px] text-n-slate-10 mt-2">
                {{ INBOX_REASON[data.inbox_reason] }}
              </p>
              <div
                v-if="inbox && !approved"
                class="cv-block cv-strip cv-red px-4 py-2.5 mt-3 text-xs text-n-slate-11"
              >
                Neste número o modelo da pesquisa está
                {{ STATUS[inbox.status] }}. Sem ele aprovado o WhatsApp não
                deixa enviar.
              </div>
              <p
                v-else-if="inbox && !inbox.pos_op"
                class="text-[11px] mt-2 text-amber-600 dark:text-amber-400"
              >
                O atendente de pós-operatório está desligado neste número: a
                nota fica gravada, mas quem responde o paciente é a equipe.
              </p>
            </section>

            <!-- 2 · a mensagem, como o paciente recebe -->
            <section class="cv-sub cv-nps-step">
              <header class="cv-nps-step-head">
                <span class="cv-nps-step-n">2</span>
                <span class="cv-nps-step-t">A mensagem</span>
              </header>
              <div v-if="data.body" class="cv-nps-bubble">
                <p
                  v-if="data.header"
                  class="text-sm font-bold text-n-slate-12 mb-2"
                >
                  {{ data.header }}
                </p>
                <p
                  class="whitespace-pre-wrap text-sm leading-relaxed text-n-slate-12"
                >
                  <span
                    v-for="(part, i) in bodyParts"
                    :key="i"
                    :class="part.bold ? 'font-bold' : ''"
                    >{{ part.text }}</span
                  >
                </p>
                <div
                  v-if="data.buttons?.length"
                  class="flex flex-wrap gap-1.5 mt-3 pt-3 border-t border-black/10 dark:border-white/10"
                >
                  <span v-for="b in data.buttons" :key="b" class="cv-nps-reply">
                    {{ b }}
                  </span>
                </div>
              </div>
              <p v-else class="text-xs text-n-slate-10">
                O modelo {{ data.template }} ainda não existe em nenhum número.
              </p>
              <p class="text-[11px] text-n-slate-10 mt-3">
                Quando o paciente tocar na nota, ela fica gravada na ficha e,
                por {{ data.reply_days }} dias, o atendente de pós-operatório
                conduz a conversa.
              </p>
            </section>
          </template>
        </div>

        <div
          class="cv-modal-foot flex flex-wrap items-center gap-2 !px-4 sm:!px-5 !py-3.5"
        >
          <button class="cv-btn cv-btn-sm cv-btn-ghost" @click="openChat">
            <span class="i-lucide-message-circle-more text-xs" /> Abrir conversa
          </button>
          <div class="flex items-center gap-2 ml-auto">
            <button
              class="cv-btn cv-btn-sm cv-btn-ghost"
              @click="emit('close')"
            >
              Agora não
            </button>
            <button
              class="cv-btn cv-btn-sm"
              :disabled="!canSend"
              :class="!canSend ? 'opacity-50 cursor-not-allowed' : ''"
              @click="send"
            >
              <span class="i-ri-whatsapp-line text-sm" />
              {{ isSending ? 'Enviando…' : 'Enviar pesquisa' }}
            </button>
          </div>
        </div>
      </div>
    </div>
  </Teleport>
</template>

<style scoped>
.cv-nps-bubble {
  border-radius: 6px 18px 18px 18px;
  padding: 14px 16px;
  background: rgba(37, 211, 102, 0.1);
  border: 1px solid rgba(37, 211, 102, 0.28);
}
.cv-nps-step {
  padding: 14px 16px 16px;
}
.cv-nps-step-head {
  display: flex;
  align-items: center;
  gap: 8px;
  margin-bottom: 12px;
}
.cv-nps-step-n {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 22px;
  height: 22px;
  border-radius: 999px;
  font-size: 11px;
  font-weight: 800;
  color: #fff;
  background: var(--cv-grad);
}
.cv-nps-step-t {
  font-size: 13px;
  font-weight: 700;
}
.cv-nps-reply {
  font-size: 11px;
  font-weight: 600;
  padding: 4px 10px;
  border-radius: 999px;
  background: rgba(37, 99, 235, 0.1);
  color: #2563eb;
}
</style>
