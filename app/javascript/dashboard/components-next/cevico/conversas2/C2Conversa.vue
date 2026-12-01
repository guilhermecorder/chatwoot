<script setup>
// ✨ CONVERSAS 2.0 (item 439) — a conversa INTEIRA ao lado da lista.
// É o mesmo ConversationBox das Conversas (cabeçalho, mensagens, caixa de
// resposta com modelos do WhatsApp, nota interna, anexos, áudio, chave da
// IA), montado do jeito do InboxView: a conversa vira a "escolhida" da store
// (setActiveChat) e o ConversationBox mostra a escolhida. Ao sair, a escolha
// é limpa (clearSelectedState), como o ConversationView faz.
// Em cima, uma barra fina: nome, pílula, temperatura, "Marcar visto",
// "Abrir em Conversas" e a mensagem sugerida com "Usar esta mensagem".
// Quando ESTA pessoa envia uma mensagem aqui, avisa a tela (`enviou`).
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
import { TEMP_INFO, quemResolve } from 'dashboard/helper/cevicoPainel3';
import { respostaDela } from 'dashboard/helper/cevicoConversas2';
import C2Crm from 'dashboard/components-next/cevico/conversas2/C2Crm.vue';

const props = defineProps({
  row: { type: Object, required: true },
  // fila de trabalho (Sem atendimento / Para você): tem visto e sugestão
  trabalho: { type: Boolean, default: false },
  pilula: { type: String, default: '' },
  sugestao: { type: String, default: '' },
  ocupado: { type: Boolean, default: false },
});

const emit = defineEmits(['visto', 'aberto', 'abrir', 'enviou']);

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
const daEquipe = computed(() => quemResolve(props.row) === 'gente');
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
    class="p3-vidro c2-quadro"
    :aria-label="`Conversa com ${row.name || 'o paciente'}`"
  >
    <header class="c2-barra-topo">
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
          <span
            v-if="pilula"
            class="p3-pilula self-start"
            :class="daEquipe ? 'p3-gente' : 'p3-ia'"
          >
            <span
              :class="daEquipe ? 'i-lucide-user-round' : 'i-lucide-bot'"
              aria-hidden="true"
            />
            {{ pilula }}
          </span>
          <C2Crm :row="row" />
        </div>
        <div class="flex flex-wrap items-center justify-end gap-2 ml-auto">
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

      <div v-if="trabalho && sugestao" class="c2-sugestao">
        <span class="i-lucide-sparkles flex-none" aria-hidden="true" />
        <p class="c2-sugestao-texto m-0" :title="sugestao">{{ sugestao }}</p>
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
      class="cv-chat c2-fio"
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
      <div v-else-if="falhou" class="c2-fio-vazio">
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
.c2-quadro {
  display: flex;
  flex-direction: column;
  height: 100%;
  min-height: 0;
  overflow: hidden;
}
.c2-barra-topo {
  display: flex;
  flex-direction: column;
  gap: 12px;
  padding: 16px 18px;
  border-bottom: 1px solid rgb(var(--p3-azul-rgb) / 0.12);
}
:global(.dark .c2-barra-topo) {
  border-bottom-color: rgba(255, 255, 255, 0.1);
}
.c2-sugestao {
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
:global(.dark .c2-sugestao) {
  background: rgba(255, 255, 255, 0.05);
  border-color: rgba(255, 255, 255, 0.12);
}
/* a prévia é uma linha só; o texto inteiro aparece ao parar o mouse e vai
   inteiro para a caixa de resposta */
.c2-sugestao-texto {
  flex: 1;
  min-width: 0;
  overflow: hidden;
  white-space: nowrap;
  text-overflow: ellipsis;
}
.c2-fio {
  display: flex;
  flex: 1;
  min-height: 0;
  border-radius: 0 0 28px 28px;
  overflow: hidden;
}
.c2-fio-vazio {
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
