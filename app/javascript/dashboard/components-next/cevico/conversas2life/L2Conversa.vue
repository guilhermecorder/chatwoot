<script setup>
// ☀️🚦 CONVERSAS 2.0 da LIFE (01/12/2026) — a conversa INTEIRA ao lado da
// lista (o C2Conversa do item 439 da CEVICO). É o mesmo ConversationBox das
// Conversas (mensagens, caixa de resposta com modelos do WhatsApp, nota
// interna, anexos, áudio, chave da IA): a conversa vira a "escolhida" da
// store (setActiveChat) e o ConversationBox mostra a escolhida. Ao sair, a
// escolha é limpa (clearSelectedState).
// Em cima, uma barra fina: temperatura, nome, etapa da venda, "Marcar visto",
// "Abrir em Conversas", como responder e a resposta sugerida com "Usar esta
// mensagem". Quando ESTA pessoa envia uma mensagem aqui, avisa a tela.
import {
  ref,
  shallowRef,
  computed,
  watch,
  onMounted,
  onBeforeUnmount,
} from 'vue';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import { emitter } from 'shared/helpers/mitt';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import { INBOX_TYPES } from 'dashboard/helper/inbox';
import types from 'dashboard/store/mutation-types';
import ConversationApi from 'dashboard/api/inbox/conversation';
import ConversationBox from 'dashboard/components/widgets/conversation/ConversationBox.vue';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import {
  BG_THEME_KEY,
  BUBBLE_THEME_KEY,
  DEFAULT_THEME,
  themeVars,
  themeClasses,
} from 'dashboard/helper/cevicoBubbleThemes';
import CrmAPI from 'dashboard/api/crm';
import PatientSpaceIcon from 'dashboard/routes/dashboard/patient/PatientSpaceIcon.vue';
import { useProposalReady } from 'dashboard/composables/useCevicoProposal';
import { TEMP_INFO } from 'dashboard/helper/lifePainel3';
import {
  crmDaLinha,
  dicaDaLinha,
  etapaDaLinha,
  respostaDela,
} from 'dashboard/helper/lifeConversas2';

const props = defineProps({
  row: { type: Object, required: true },
  // fila de trabalho (Sem atendimento / Para você): tem visto e sugestão
  trabalho: { type: Boolean, default: false },
  sugestao: { type: String, default: '' },
  ocupado: { type: Boolean, default: false },
  // o bonequinho (Central do cliente) só para quem tem esse acesso
  podePessoa: { type: Boolean, default: false },
  nomeDoEspaco: { type: String, default: 'Central do cliente' },
});

const emit = defineEmits(['visto', 'aberto', 'abrir', 'enviou', 'pessoa']);

// 🧭 01/12 (Guilherme: "eu também preciso do bonequinho, das informações, do
// ambiente do CRM que a pessoa tá, o estágio"): a mesma faixa do balão da
// conversa (27/11) — coluna do CRM, etapa da venda, CPF, o bonequinho e o
// "Gerar orçamento". A etapa da venda e o CPF vêm de crm/patients/:id/sale_steps;
// sem acesso a esse endereço, a faixa mostra só o CRM.
const venda = ref(null);
let vendaSeq = 0;
const carregarVenda = async contactId => {
  vendaSeq += 1;
  const meu = vendaSeq;
  venda.value = null;
  if (!contactId) return;
  try {
    const { data } = await CrmAPI.getSaleSteps(contactId);
    if (meu === vendaSeq) venda.value = data;
  } catch {
    if (meu === vendaSeq) venda.value = null;
  }
};
const passoIndice = computed(() =>
  (venda.value?.steps || []).findIndex(s => s.current)
);
const passoDaVenda = computed(
  () => venda.value?.steps?.[passoIndice.value] || null
);
// o CPF entra na conversa a partir da forma de pagamento
const PASSO_DO_PAGAMENTO = 5;
const cpf = computed(() => {
  if (!venda.value) return null;
  if (venda.value.cpf) return { ok: true, texto: 'CPF recebido' };
  return passoIndice.value >= PASSO_DO_PAGAMENTO
    ? { ok: false, texto: 'Falta o CPF' }
    : null;
});
const {
  canMakeProposal,
  proposalReady,
  proposalHint,
  proposalLabel,
  openWhenReady,
} = useProposalReady(() => props.row?.contact_id);

const store = useStore();
const conversaPorId = useMapGetter('getConversationById');
const escolhida = useMapGetter('getSelectedChat');
const eu = useMapGetter('getCurrentUser');

// 🎨 a cor de cada pessoa nas Conversas (fundo + balões), igual às Conversas
const { uiSettings } = useUISettings();
const temaClasse = computed(() =>
  themeClasses(
    uiSettings.value?.[BG_THEME_KEY] || DEFAULT_THEME,
    uiSettings.value?.[BUBBLE_THEME_KEY] || DEFAULT_THEME
  )
);
const temaEstilo = computed(() =>
  themeVars(
    uiSettings.value?.[BG_THEME_KEY] || DEFAULT_THEME,
    uiSettings.value?.[BUBBLE_THEME_KEY] || DEFAULT_THEME
  )
);

// ── abrir a conversa N na store ──
const carregando = ref(true);
const falhou = ref(false);
let seq = 0;
// o que já existia quando a conversa abriu (para achar a resposta NOVA dela)
const vigia = shallowRef(null);

const acharOuBuscar = async id => {
  const naStore = conversaPorId.value(id);
  if (naStore) return naStore;
  await store.dispatch('getConversation', id);
  const buscada = conversaPorId.value(id);
  if (buscada) return buscada;
  // As Conversas clássicas podem estar no filtro "Menções"/"Participando",
  // e aí a store não guarda conversa de fora. Aqui a conversa é pedida de
  // propósito, então entra na lista do mesmo jeito que o websocket põe.
  const { data } = await ConversationApi.show(id);
  store.commit(types.ADD_CONVERSATION, data);
  if (data?.meta?.sender) {
    store.commit(`contacts/${types.SET_CONTACT_ITEM}`, data.meta.sender);
  }
  return conversaPorId.value(id);
};

const abrir = async id => {
  seq += 1;
  const meu = seq;
  carregando.value = true;
  falhou.value = false;
  vigia.value = null;
  store.dispatch('clearSelectedState');
  try {
    const chat = await acharOuBuscar(id);
    if (meu !== seq) return;
    if (!chat) throw new Error('sem conversa');
    await store.dispatch('setActiveChat', { data: chat });
    if (meu !== seq) return;
    emitter.emit(BUS_EVENTS.SCROLL_TO_MESSAGE);
    // folga de 2 min no relógio; o que é mais antigo e chega depois
    // (rolar para cima carrega o histórico) não conta
    vigia.value = {
      id: chat.id,
      desde: Math.floor(Date.now() / 1000) - 120,
      conhecidas: new Set((chat.messages || []).map(m => m.id)),
      avisou: false,
    };
  } catch {
    if (meu === seq) falhou.value = true;
  } finally {
    if (meu === seq) carregando.value = false;
  }
};

watch(
  () => props.row.conversation_id,
  id => abrir(id),
  { immediate: true }
);
watch(
  () => props.row.contact_id,
  id => carregarVenda(id),
  { immediate: true }
);

onMounted(() => {
  store.dispatch('agents/get');
  if (!(store.getters['inboxes/getInboxes'] || []).length) {
    store.dispatch('inboxes/get');
  }
});
// sair (trocar de tela, ou a tela estreitou e virou balão): limpa a escolha
onBeforeUnmount(() => {
  seq += 1;
  store.dispatch('clearSelectedState');
});

// ── ela respondeu? (só mensagem pública de saída escrita por ESTA pessoa) ──
const idsDaConversa = computed(() => {
  const chat = escolhida.value;
  if (!vigia.value || chat?.id !== vigia.value.id) return '';
  return (chat.messages || [])
    .map(m => `${m.id}:${m.sender?.id ?? m.sender_id ?? ''}`)
    .join(',');
});
watch(idsDaConversa, () => {
  const atual = vigia.value;
  if (!atual || atual.avisou) return;
  const achou = respostaDela(escolhida.value?.messages, {
    eu: eu.value?.id,
    desde: atual.desde,
    conhecidas: atual.conhecidas,
  });
  if (!achou) return;
  atual.avisou = true;
  emit('enviou');
});

// ── a barra de cima ──
const temp = computed(() => TEMP_INFO[props.row.temperatura] || null);
const emAberto = computed(() => props.row.status !== 'visto');

// "Usar esta mensagem": vai direto para a caixa de resposta (o mesmo aviso
// que o "usar resposta" do Copiloto usa). Sem caixa de resposta na tela,
// copia o texto.
const usarSugestao = async () => {
  const chat = escolhida.value;
  const caixa = store.getters['inboxes/getInbox'](chat?.inbox_id);
  const rica = [INBOX_TYPES.WEB, INBOX_TYPES.EMAIL].includes(
    props.row.channel_type || caixa?.channel_type
  );
  const evento = rica
    ? BUS_EVENTS.INSERT_INTO_RICH_EDITOR
    : BUS_EVENTS.INSERT_INTO_NORMAL_EDITOR;
  const temCaixa = (emitter.all.get(evento) || []).length > 0;
  if (chat?.id && chat.id === vigia.value?.id && temCaixa) {
    emitter.emit(evento, props.sugestao);
    return;
  }
  try {
    await copyTextToClipboard(props.sugestao);
    useAlert('Mensagem copiada');
  } catch {
    useAlert('Não consegui copiar.');
  }
};
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <section
    class="p3-vidro l2-quadro"
    :aria-label="`Conversa com ${row.name || 'o cliente'}`"
  >
    <header class="l2-barra-topo">
      <div class="flex items-start gap-3 min-w-0">
        <span
          v-if="temp"
          class="p3-conta p3-conta-p"
          :class="temp.classe"
          role="img"
          :title="temp.rotulo"
          :aria-label="temp.rotulo"
        >
          <span :class="temp.icone" aria-hidden="true" />
        </span>
        <div class="flex flex-col gap-1.5 min-w-0">
          <h3 class="p3-cartao-nome m-0">{{ row.name }}</h3>
        </div>
        <div class="flex flex-wrap items-center justify-end gap-2 ml-auto">
          <button
            v-if="podePessoa && row.contact_id"
            type="button"
            class="p3-botao l2-pessoa"
            :title="nomeDoEspaco"
            :aria-label="nomeDoEspaco"
            @click="emit('pessoa')"
          >
            <PatientSpaceIcon :size="22" />
          </button>
          <button
            v-if="canMakeProposal && row.contact_id"
            type="button"
            class="p3-botao"
            :class="proposalReady ? 'l2-orcamento' : ''"
            :title="proposalHint"
            :aria-disabled="!proposalReady"
            @click="openWhenReady"
          >
            <span
              :class="proposalReady ? 'i-lucide-file-text' : 'i-lucide-lock'"
              aria-hidden="true"
            />
            {{ proposalLabel }}
          </button>
          <button
            v-if="trabalho && emAberto"
            type="button"
            class="p3-botao"
            :disabled="ocupado"
            @click="emit('visto', $event)"
          >
            <span class="i-lucide-check" aria-hidden="true" />
            Marcar visto
          </button>
          <button
            v-else-if="trabalho"
            type="button"
            class="p3-botao"
            :disabled="ocupado"
            @click="emit('aberto')"
          >
            <span class="i-lucide-undo-2" aria-hidden="true" />
            Voltar para aberto
          </button>
          <button type="button" class="p3-botao" @click="emit('abrir')">
            <span class="i-lucide-external-link" aria-hidden="true" />
            Abrir em Conversas
          </button>
        </div>
      </div>

      <div class="l2-chips">
        <span class="l2-chip" :title="`Coluna do CRM: ${crmDaLinha(row)}`">
          <span
            class="l2-ponto"
            :style="{ backgroundColor: row.etapa_cor || '#6B7280' }"
            aria-hidden="true"
          />
          <span class="l2-chip-rotulo">CRM</span>
          <template v-if="row.funil">{{ row.funil }} ·</template>
          <b>{{ etapaDaLinha(row) }}</b>
        </span>
        <span
          v-if="passoDaVenda"
          class="l2-chip l2-chip-venda"
          :title="passoDaVenda.hint || 'Etapa da venda'"
        >
          <span class="i-lucide-route" aria-hidden="true" />
          {{ passoDaVenda.label }}
          <template v-if="venda.payment">· {{ venda.payment }}</template>
        </span>
        <span
          v-if="cpf"
          class="l2-chip"
          :class="cpf.ok ? 'l2-chip-ok' : 'l2-chip-falta'"
        >
          <span
            :class="cpf.ok ? 'i-lucide-badge-check' : 'i-lucide-id-card'"
            aria-hidden="true"
          />
          {{ cpf.texto }}
        </span>
      </div>
      <p v-if="trabalho" class="l2-dica m-0">
        <span class="i-lucide-lightbulb flex-none" aria-hidden="true" />
        {{ dicaDaLinha(row) }}
      </p>
      <div v-if="trabalho && sugestao" class="l2-sugestao">
        <span class="i-lucide-sparkles flex-none" aria-hidden="true" />
        <p class="l2-sugestao-texto m-0" :title="sugestao">{{ sugestao }}</p>
        <button
          type="button"
          class="p3-botao p3-botao-principal flex-none"
          @click="usarSugestao"
        >
          Usar esta mensagem
        </button>
      </div>
    </header>

    <div
      class="cv-chat l2-fio"
      :class="temaClasse"
      :style="temaEstilo"
      :aria-busy="carregando"
    >
      <div v-if="carregando" class="flex flex-col gap-3 p-5 w-full">
        <SkeletonPiece
          v-for="i in 5"
          :key="i"
          variant="block"
          class="h-14"
          :order="i"
        />
      </div>
      <div v-else-if="falhou" class="l2-fio-vazio">
        <p class="m-0">Não consegui abrir esta conversa.</p>
        <button
          type="button"
          class="p3-botao"
          @click="abrir(row.conversation_id)"
        >
          <span class="i-lucide-refresh-cw" aria-hidden="true" />
          Tentar de novo
        </button>
      </div>
      <ConversationBox
        v-else
        class="h-full flex-1 [&.conversation-details-wrap]:!border-0"
        :is-on-expanded-layout="false"
      />
    </div>
  </section>
</template>

<style scoped>
/* ocupa a altura toda da coluna (a página dá a altura da janela à área
   lista + conversa, retorno de 30/11): os dois lados terminam juntos, sem
   vão embaixo; quem rola é a conversa, não a página */
.l2-quadro {
  display: flex;
  flex-direction: column;
  height: 100%;
  min-height: 0;
  overflow: hidden;
}
.l2-barra-topo {
  display: flex;
  flex-direction: column;
  gap: 12px;
  padding: 16px 18px;
  border-bottom: 1px solid rgb(var(--p3-azul-rgb) / 0.12);
}
:global(.dark .l2-barra-topo) {
  border-bottom-color: rgba(255, 255, 255, 0.1);
}
.l2-chips {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
}
.l2-chip {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  max-width: 100%;
  padding: 4px 10px;
  border-radius: 10px;
  font-size: 0.74rem;
  line-height: 1.25;
  color: var(--p3-tinta);
  background: rgb(var(--p3-azul-rgb) / 0.08);
  border: 1px solid rgb(var(--p3-azul-rgb) / 0.16);
  overflow-wrap: break-word;
}
:global(.dark .l2-chip) {
  background: rgba(255, 255, 255, 0.06);
  border-color: rgba(255, 255, 255, 0.14);
}
.l2-chip-rotulo {
  flex: none;
  white-space: nowrap;
  font-weight: 500;
  color: var(--p3-tinta-2);
}
.l2-ponto {
  flex: none;
  width: 8px;
  height: 8px;
  border-radius: 9999px;
}
.l2-chip-venda {
  font-weight: 700;
  color: #7a5200;
  background: #fff4d6;
  border-color: #f2d98a;
}
:global(.dark .l2-chip-venda) {
  color: #ffd666;
  background: #3a2c00;
  border-color: #5c4700;
}
.l2-chip-ok {
  font-weight: 700;
  color: #15803d;
  background: rgb(34 197 94 / 0.14);
  border-color: rgb(34 197 94 / 0.35);
}
.l2-chip-falta {
  font-weight: 700;
  color: #b91c1c;
  background: rgb(239 68 68 / 0.1);
  border-color: rgb(239 68 68 / 0.3);
}
:global(.dark .l2-chip-ok) {
  color: #86efac;
}
:global(.dark .l2-chip-falta) {
  color: #fca5a5;
}
.cv-page.p3 .p3-botao.l2-pessoa {
  padding: 0 8px;
}
.cv-page.p3 .p3-botao.l2-orcamento {
  color: #3a2a00;
  background: #ffcc00;
  border-color: #e6b800;
}
.l2-dica {
  display: flex;
  align-items: flex-start;
  gap: 8px;
  font-size: 0.84rem;
  font-weight: 600;
  line-height: 1.35;
  color: var(--p3-tinta-2);
}
.l2-sugestao {
  display: flex;
  align-items: center;
  gap: 10px;
  padding: 8px 8px 8px 12px;
  border-radius: 16px;
  font-size: 0.84rem;
  color: var(--p3-tinta-2);
  background: rgb(var(--p3-azul-rgb) / 0.07);
  border: 1px solid rgb(var(--p3-azul-rgb) / 0.16);
}
:global(.dark .l2-sugestao) {
  background: rgba(255, 255, 255, 0.05);
  border-color: rgba(255, 255, 255, 0.12);
}
/* a prévia é uma linha só; o texto inteiro aparece ao parar o mouse e vai
   inteiro para a caixa de resposta */
.l2-sugestao-texto {
  flex: 1;
  min-width: 0;
  overflow: hidden;
  white-space: nowrap;
  text-overflow: ellipsis;
}
.l2-fio {
  display: flex;
  flex: 1;
  min-height: 0;
  border-radius: 0 0 28px 28px;
  overflow: hidden;
}
.l2-fio-vazio {
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  gap: 12px;
  width: 100%;
  padding: 32px 16px;
  font-weight: 600;
  color: var(--p3-tinta-2);
}
</style>
