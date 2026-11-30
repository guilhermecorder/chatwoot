<script setup>
// 🪗 item 432 (30/11, Dr. Henrique: "essa janela dos templates é muito difícil de
// visualizar, precisamos algo mais fácil para as meninas… sanfonado: aparece só os
// nomes dos templates aí, quando clica ele abre a descrição da mensagem"; Guilherme:
// "se a gente sanfonasse por grupos, ficaria bem melhor").
// Lista de modelos do WhatsApp em SANFONA POR GRUPO: a linha do grupo (nome +
// quantidade) abre os NOMES; o nome abre ali mesmo o texto, os botões, a categoria e
// o botão de usar. Um modelo aberto por vez. Buscando, os grupos com resultado já
// vêm abertos. Mesma sanfona da Agenda → Configurações → Abrir e fechar (item 431).
// A regra dos grupos mora em helper/cevicoTemplateGroups.js.
import { computed, nextTick, ref, watch } from 'vue';
import {
  groupTemplates,
  prettyTemplateName,
  templateKey,
} from 'dashboard/helper/cevicoTemplateGroups';

const props = defineProps({
  // modelos a mostrar (já filtrados pela busca de quem usa a lista)
  templates: { type: Array, default: () => [] },
  // o texto da busca: com texto, os grupos com resultado aparecem abertos
  query: { type: String, default: '' },
  // "antecipar_consulta_1_dia" → "Antecipar consulta 1 dia"
  prettyNames: { type: Boolean, default: false },
  useLabel: { type: String, default: 'Usar este modelo' },
});

const emit = defineEmits(['select']);

const CATEGORY_LABELS = {
  MARKETING: 'Marketing',
  UTILITY: 'Utilidade',
  AUTHENTICATION: 'Autenticação',
};
const MEDIA_LABELS = {
  IMAGE: 'uma imagem',
  VIDEO: 'um vídeo',
  DOCUMENT: 'um documento',
  LOCATION: 'uma localização',
};

const groups = computed(() => groupTemplates(props.templates));
const searching = computed(() => !!props.query.trim());

// grupos abertos à mão · grupos recolhidos à mão durante a busca · o modelo aberto
const openGroups = ref({});
const closedInSearch = ref({});
const openTemplate = ref('');
const root = ref(null);

// busca nova (ou busca limpa) = volta tudo ao jeito padrão daquela situação
watch(
  () => props.query,
  () => {
    closedInSearch.value = {};
  }
);

const isGroupOpen = key => {
  if (searching.value) return !closedInSearch.value[key];
  // um grupo só não precisa de mais um clique
  return openGroups.value[key] ?? groups.value.length === 1;
};

const toggleGroup = group => {
  const closing = isGroupOpen(group.key);
  if (searching.value) {
    closedInSearch.value = { ...closedInSearch.value, [group.key]: closing };
  } else {
    openGroups.value = { ...openGroups.value, [group.key]: !closing };
  }
  if (
    closing &&
    group.templates.some(t => templateKey(t) === openTemplate.value)
  ) {
    openTemplate.value = '';
  }
};

const isTemplateOpen = template => openTemplate.value === templateKey(template);

const toggleTemplate = async template => {
  const key = templateKey(template);
  openTemplate.value = openTemplate.value === key ? '' : key;
  if (!openTemplate.value) return;
  // o modelo aberto no fim da lista precisa aparecer inteiro, sem a pessoa caçar
  await nextTick();
  root.value
    ?.querySelector('[data-open="true"]')
    ?.scrollIntoView?.({ block: 'nearest' });
};

const nameOf = template =>
  props.prettyNames ? prettyTemplateName(template.name) : template.name;

// nome comprido quebra DEPOIS do "_" (espaço invisível), não no meio da palavra
const breakable = name => String(name || '').replaceAll('_', '_\u200b');

const part = (template, type) =>
  (template.components || []).find(c => c.type === type) || null;
const bodyOf = template => part(template, 'BODY')?.text || '';
const footerOf = template => part(template, 'FOOTER')?.text || '';
const buttonsOf = template => part(template, 'BUTTONS')?.buttons || [];
const headerOf = template => {
  const header = part(template, 'HEADER');
  if (!header) return '';
  if (header.format === 'TEXT' || (!header.format && header.text)) {
    return header.text || '';
  }
  const media = MEDIA_LABELS[header.format];
  return media ? `Vai com ${media} no começo.` : '';
};
const categoryOf = template =>
  CATEGORY_LABELS[template.category] || template.category || '';
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <div
    ref="root"
    class="cv-page cv-overlay w-full min-w-0 space-y-2"
    data-test="modelos-sanfona"
  >
    <section
      v-for="group in groups"
      :key="group.key"
      class="cv-blue cv-sub cv-ag-acc"
      :data-test="`grupo-${group.key}`"
    >
      <button
        type="button"
        class="cv-ag-acc-head"
        :aria-expanded="isGroupOpen(group.key)"
        data-test="grupo-cabecalho"
        @click="toggleGroup(group)"
      >
        <span
          :class="group.icon"
          class="text-sm text-n-slate-10 flex-shrink-0"
        />
        <span
          class="text-sm font-bold text-n-slate-12 min-w-0 break-words"
          data-test="grupo-nome"
        >
          {{ group.label }}
        </span>
        <span
          class="cv-chip cv-slate tabular-nums flex-shrink-0"
          data-test="grupo-total"
        >
          {{ group.templates.length }}
        </span>
        <span
          :class="
            isGroupOpen(group.key)
              ? 'i-lucide-chevron-up'
              : 'i-lucide-chevron-down'
          "
          class="text-sm text-n-slate-10 ml-auto flex-shrink-0"
        />
      </button>

      <div
        v-if="isGroupOpen(group.key)"
        class="cv-ag-acc-body space-y-1.5"
        data-test="grupo-lista"
      >
        <div
          v-for="template in group.templates"
          :key="templateKey(template)"
          class="cv-row min-w-0"
          :data-open="isTemplateOpen(template)"
          data-test="modelo"
        >
          <button
            type="button"
            class="w-full min-h-[40px] flex items-center gap-2 px-3 py-2 text-left rounded-[12px] focus-visible:outline focus-visible:outline-2 focus-visible:outline-[#1d4ed8]"
            :aria-expanded="isTemplateOpen(template)"
            data-test="modelo-nome"
            @click="toggleTemplate(template)"
          >
            <span
              class="i-lucide-message-square-text text-sm text-n-slate-10 flex-shrink-0"
            />
            <span
              class="min-w-0 flex-1 text-sm text-n-slate-12 break-words [overflow-wrap:anywhere]"
              :class="isTemplateOpen(template) ? 'font-bold' : 'font-medium'"
            >
              {{ breakable(nameOf(template)) }}
            </span>
            <span
              :class="
                isTemplateOpen(template)
                  ? 'i-lucide-chevron-up'
                  : 'i-lucide-chevron-down'
              "
              class="text-sm text-n-slate-10 flex-shrink-0"
            />
          </button>

          <div
            v-if="isTemplateOpen(template)"
            class="px-3 pb-3 space-y-2.5"
            data-test="modelo-detalhe"
          >
            <p
              v-if="headerOf(template)"
              class="text-sm font-semibold text-n-slate-12 break-words"
              data-test="modelo-cabecalho"
            >
              {{ headerOf(template) }}
            </p>
            <p
              class="rounded-xl bg-n-alpha-2 px-3 py-2.5 text-sm leading-relaxed text-n-slate-12 whitespace-pre-wrap break-words"
              data-test="modelo-texto"
            >
              {{ bodyOf(template) }}
            </p>
            <p
              v-if="footerOf(template)"
              class="text-xs text-n-slate-10 break-words"
            >
              {{ footerOf(template) }}
            </p>
            <div v-if="buttonsOf(template).length" data-test="modelo-botoes">
              <p class="cv-label mb-1">Botões</p>
              <div class="flex flex-wrap gap-1.5">
                <span
                  v-for="(button, i) in buttonsOf(template)"
                  :key="i"
                  class="cv-chip cv-chip-wrap"
                >
                  {{ button.text }}
                </span>
              </div>
            </div>
            <div class="flex items-center gap-1.5 flex-wrap">
              <span v-if="categoryOf(template)" class="cv-chip cv-slate">
                Categoria: {{ categoryOf(template) }}
              </span>
              <span v-if="template.language" class="cv-chip cv-slate">
                Idioma: {{ template.language }}
              </span>
              <button
                type="button"
                class="cv-btn ml-auto w-full sm:w-auto"
                data-test="modelo-usar"
                @click="emit('select', template)"
              >
                <span class="i-lucide-check text-sm" />
                {{ useLabel }}
              </button>
            </div>
          </div>
        </div>
      </div>
    </section>
  </div>
</template>
