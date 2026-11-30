<script setup>
// 🪗 item 432 (30/11, Dr. Henrique: "essa janela dos templates é muito difícil de
// visualizar… sanfonado: aparece só os nomes, quando clica ele abre a descrição da
// mensagem"): a lista virou SANFONA POR GRUPO (ModelosSanfona). Esta peça é a mesma
// da conversa, do CRM (botão "Modelos"), dos robôs de follow-up e das automações —
// todas ganham o desenho novo. Escolher = abrir o modelo e tocar em "Usar este modelo".
import { ref, computed, toRef } from 'vue';
import { useAlert } from 'dashboard/composables';
import { useFunctionGetter, useStore } from 'dashboard/composables/store';
import { filterTemplates } from 'dashboard/helper/cevicoTemplateGroups';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import ModelosSanfona from 'dashboard/components-next/cevico/conversas/ModelosSanfona.vue';
import { useI18n } from 'vue-i18n';

const props = defineProps({
  inboxId: {
    type: Number,
    default: undefined,
  },
  // o painel de fora já rola (CRM): a lista não cria uma segunda rolagem
  semRolagem: {
    type: Boolean,
    default: false,
  },
});

const emit = defineEmits(['onSelect']);

const { t } = useI18n();
const store = useStore();
const query = ref('');
const isRefreshing = ref(false);

const whatsAppTemplateMessages = useFunctionGetter(
  'inboxes/getFilteredWhatsAppTemplates',
  toRef(props, 'inboxId')
);

// busca pelo nome (com _ ou com espaço) e também pelo texto da mensagem
const filteredTemplateMessages = computed(() =>
  filterTemplates(whatsAppTemplateMessages.value, query.value)
);

const refreshTemplates = async () => {
  isRefreshing.value = true;
  try {
    await store.dispatch('inboxes/syncTemplates', props.inboxId);
    useAlert(t('WHATSAPP_TEMPLATES.PICKER.REFRESH_SUCCESS'));
  } catch (error) {
    useAlert(t('WHATSAPP_TEMPLATES.PICKER.REFRESH_ERROR'));
  } finally {
    isRefreshing.value = false;
  }
};
</script>

<template>
  <div class="w-full">
    <div class="flex gap-2 mb-2.5">
      <div
        class="flex flex-1 gap-1 items-center px-2.5 py-0 rounded-lg bg-n-alpha-black2 outline outline-1 outline-n-weak hover:outline-n-slate-6 dark:hover:outline-n-slate-6 focus-within:outline-n-brand dark:focus-within:outline-n-brand"
      >
        <fluent-icon icon="search" class="text-n-slate-12" size="16" />
        <input
          v-model="query"
          type="search"
          :placeholder="t('WHATSAPP_TEMPLATES.PICKER.SEARCH_PLACEHOLDER')"
          class="reset-base w-full h-9 bg-transparent text-n-slate-12 !text-sm !outline-0"
        />
      </div>
      <button
        :disabled="isRefreshing"
        class="flex justify-center items-center w-9 h-9 rounded-lg bg-n-alpha-black2 outline outline-1 outline-n-weak hover:outline-n-slate-6 dark:hover:outline-n-slate-6 hover:bg-n-alpha-2 dark:hover:bg-n-solid-2 disabled:opacity-50 disabled:cursor-not-allowed"
        :title="t('WHATSAPP_TEMPLATES.PICKER.REFRESH_BUTTON')"
        @click="refreshTemplates"
      >
        <Icon
          icon="i-lucide-refresh-ccw"
          class="text-n-slate-12 size-4"
          :class="{ 'animate-spin': isRefreshing }"
        />
      </button>
    </div>
    <!-- a lista rola dentro da janela, até o fim (computador e celular) -->
    <div
      class="bg-n-background outline-n-container outline outline-1 rounded-lg p-2.5"
      :class="props.semRolagem ? '' : 'max-h-[min(28rem,60vh)] overflow-y-auto'"
      data-test="modelos-lista"
    >
      <ModelosSanfona
        v-if="filteredTemplateMessages.length"
        :templates="filteredTemplateMessages"
        :query="query"
        @select="emit('onSelect', $event)"
      />
      <div v-if="!filteredTemplateMessages.length" class="py-8 text-center">
        <div v-if="query && whatsAppTemplateMessages.length">
          <p>
            {{ t('WHATSAPP_TEMPLATES.PICKER.NO_TEMPLATES_FOUND') }}
            <strong>{{ query }}</strong>
          </p>
        </div>
        <div v-else-if="!whatsAppTemplateMessages.length" class="space-y-4">
          <p class="text-n-slate-11">
            {{ t('WHATSAPP_TEMPLATES.PICKER.NO_TEMPLATES_AVAILABLE') }}
          </p>
        </div>
      </div>
    </div>
  </div>
</template>
