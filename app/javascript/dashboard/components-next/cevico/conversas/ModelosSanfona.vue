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
//
// 🗂️ item 436 (30/11, Guilherme: "categorias mais importantes do processo… precisa
// ser fácil, rápido, poucos cliques… um pouco mais de contraste na sanfona e nas
// subgavetas que vão abrindo"): GRUPO (na ordem do processo do paciente, cada um com
// a sua cor e uma linha explicando) → SUBGAVETA (ex.: Abordagem → Antecipar consulta)
// → modelo. Grupo com uma subgaveta só mostra os modelos direto (um clique a menos).
// Ordem = jornada do paciente (Abordagem → … → Pós-operatório); Avisos e Outros
// ficam embaixo, depois de "Fora da jornada".
// Cores escolhidas sem depender de vermelho × verde (Dr. Henrique é daltônico).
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

// cor de cada grupo ("r g b"), na ordem do processo
const GROUP_COLORS = {
  abordagem: '37 99 235', // azul
  agendamento: '124 58 237', // roxo
  orcamento: '217 119 6', // âmbar
  cirurgia: '8 145 178', // ciano
  pos: '219 39 119', // rosa
  campanhas: '79 70 229', // anil
  avisos: '100 116 139', // cinza
  outros: '100 116 139',
};
// a cor do grupo também pinta o botão "Usar este modelo" (kit: --cv-grad)
const colorOf = group => {
  const rgb = GROUP_COLORS[group.key] || GROUP_COLORS.outros;
  return {
    '--grp': rgb,
    '--cv-rgb': rgb,
    '--cv-deep-rgb': rgb,
    '--cv-grad': `linear-gradient(135deg, rgb(${rgb}), rgb(${rgb} / 0.78))`,
  };
};
const searching = computed(() => !!props.query.trim());

// grupos abertos à mão · grupos recolhidos à mão durante a busca · o modelo aberto
const openGroups = ref({});
const closedInSearch = ref({});
const openSubgroups = ref({});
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

// subgaveta: "grupo/sub" — começa fechada; buscando, já vem aberta
const subKey = (group, sub) => `${group.key}/${sub.key}`;
const showsDrawers = group => group.subgroups.length > 1;
const isSubgroupOpen = (group, sub) => {
  if (!showsDrawers(group) || searching.value) return true;
  return !!openSubgroups.value[subKey(group, sub)];
};
const toggleSubgroup = (group, sub) => {
  const key = subKey(group, sub);
  const closing = !!openSubgroups.value[key];
  openSubgroups.value = { ...openSubgroups.value, [key]: !closing };
  if (
    closing &&
    sub.templates.some(t => templateKey(t) === openTemplate.value)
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
    class="cv-page cv-overlay w-full min-w-0 space-y-2.5"
    data-test="modelos-sanfona"
  >
    <template v-for="(group, index) in groups" :key="group.key">
      <p
        v-if="group.outside && index > 0 && !groups[index - 1].outside"
        class="ms-divider"
        data-test="fora-da-jornada"
      >
        Fora da jornada
      </p>
      <section
        class="ms-group bg-n-solid-1"
        :class="{ 'ms-open': isGroupOpen(group.key) }"
        :style="colorOf(group)"
        :data-test="`grupo-${group.key}`"
      >
        <button
          type="button"
          class="ms-head"
          :aria-expanded="isGroupOpen(group.key)"
          data-test="grupo-cabecalho"
          @click="toggleGroup(group)"
        >
          <span class="ms-medal">
            <span :class="group.icon" class="text-base" />
          </span>
          <span class="min-w-0 flex-1">
            <span
              class="block text-sm font-bold text-n-slate-12 break-words"
              data-test="grupo-nome"
            >
              {{ group.label }}
            </span>
            <span
              v-if="group.hint"
              class="block text-xs text-n-slate-11 break-words"
              data-test="grupo-dica"
            >
              {{ group.hint }}
            </span>
          </span>
          <span class="ms-count tabular-nums" data-test="grupo-total">
            {{ group.templates.length }}
          </span>
          <span
            :class="
              isGroupOpen(group.key)
                ? 'i-lucide-chevron-up'
                : 'i-lucide-chevron-down'
            "
            class="ms-chev text-base flex-shrink-0"
          />
        </button>

        <div
          v-if="isGroupOpen(group.key)"
          class="ms-body space-y-2"
          data-test="grupo-lista"
        >
          <div
            v-for="sub in group.subgroups"
            :key="sub.key"
            :class="{ 'ms-drawer bg-n-solid-1': showsDrawers(group) }"
            :data-test="`subgrupo-${sub.key}`"
          >
            <button
              v-if="showsDrawers(group)"
              type="button"
              class="ms-sub-head"
              :aria-expanded="isSubgroupOpen(group, sub)"
              data-test="subgrupo-cabecalho"
              @click="toggleSubgroup(group, sub)"
            >
              <span
                :class="sub.icon"
                class="ms-sub-icon text-sm flex-shrink-0"
              />
              <span
                class="min-w-0 flex-1 text-sm font-semibold text-n-slate-12 break-words"
                data-test="subgrupo-nome"
              >
                {{ sub.label }}
              </span>
              <span
                class="ms-sub-count tabular-nums"
                data-test="subgrupo-total"
              >
                {{ sub.templates.length }}
              </span>
              <span
                :class="
                  isSubgroupOpen(group, sub)
                    ? 'i-lucide-chevron-up'
                    : 'i-lucide-chevron-down'
                "
                class="ms-chev text-sm flex-shrink-0"
              />
            </button>
            <div
              v-if="isSubgroupOpen(group, sub)"
              class="space-y-1.5"
              :class="{ 'ms-sub-body': showsDrawers(group) }"
              data-test="subgrupo-lista"
            >
              <div
                v-for="template in sub.templates"
                :key="templateKey(template)"
                class="ms-item bg-n-solid-1 min-w-0"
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
                    class="i-lucide-message-square-text ms-sub-icon text-sm flex-shrink-0"
                  />
                  <span
                    class="min-w-0 flex-1 text-sm text-n-slate-12 break-words [overflow-wrap:anywhere]"
                    :class="
                      isTemplateOpen(template) ? 'font-bold' : 'font-medium'
                    "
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
                  <div
                    v-if="buttonsOf(template).length"
                    data-test="modelo-botoes"
                  >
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
          </div>
        </div>
      </section>
    </template>
  </div>
</template>

<style scoped>
/* 🗂️ item 436: mais contraste — cada grupo com a sua cor (fio à esquerda,
   medalhão e contagem), subgaveta com fundo próprio, modelo num cartão branco */
.ms-group {
  --grp: 100 116 139;
  border-radius: 16px;
  border: 1px solid rgb(var(--grp) / 0.28);
  border-left: 4px solid rgb(var(--grp));
  overflow: hidden;
  transition: box-shadow 0.15s ease;
}
.ms-group.ms-open {
  box-shadow: 0 6px 18px -10px rgb(var(--grp) / 0.55);
}
.ms-head {
  display: flex;
  align-items: center;
  gap: 10px;
  width: 100%;
  min-height: 56px;
  padding: 10px 14px 10px 12px;
  text-align: left;
}
.ms-head:hover,
.ms-open > .ms-head {
  background: rgb(var(--grp) / 0.08);
}
.ms-head:focus-visible,
.ms-sub-head:focus-visible {
  outline: 2px solid rgb(var(--grp));
  outline-offset: -2px;
}
.ms-medal {
  display: grid;
  place-items: center;
  flex-shrink: 0;
  width: 34px;
  height: 34px;
  border-radius: 11px;
  color: rgb(var(--grp));
  background: rgb(var(--grp) / 0.14);
}
.ms-count {
  flex-shrink: 0;
  min-width: 28px;
  padding: 2px 9px;
  border-radius: 999px;
  font-size: 12px;
  font-weight: 700;
  text-align: center;
  color: #fff;
  background: rgb(var(--grp));
}
.ms-chev {
  color: rgb(var(--grp));
}
.ms-body {
  padding: 10px 12px 12px;
  border-top: 1px solid rgb(var(--grp) / 0.2);
  background: rgb(var(--grp) / 0.05);
}
.ms-drawer {
  border-radius: 12px;
  border: 1px solid rgb(var(--grp) / 0.22);
  overflow: hidden;
}
.ms-sub-head {
  display: flex;
  align-items: center;
  gap: 8px;
  width: 100%;
  min-height: 44px;
  padding: 8px 12px;
  text-align: left;
}
.ms-sub-head:hover,
.ms-sub-head[aria-expanded='true'] {
  background: rgb(var(--grp) / 0.1);
}
.ms-sub-icon {
  color: rgb(var(--grp));
}
.ms-sub-count {
  flex-shrink: 0;
  min-width: 24px;
  padding: 1px 8px;
  border-radius: 999px;
  font-size: 11px;
  font-weight: 700;
  text-align: center;
  color: rgb(var(--grp));
  background: rgb(var(--grp) / 0.14);
}
.ms-sub-body {
  padding: 6px 8px 8px;
  border-top: 1px dashed rgb(var(--grp) / 0.25);
}
.ms-divider {
  display: flex;
  align-items: center;
  gap: 8px;
  padding: 6px 4px 0;
  font-size: 11px;
  font-weight: 700;
  letter-spacing: 0.06em;
  text-transform: uppercase;
  color: rgb(100 116 139);
}
.ms-divider::after {
  content: '';
  flex: 1;
  height: 1px;
  background: rgb(100 116 139 / 0.3);
}
.ms-item {
  border-radius: 12px;
  border: 1px solid rgb(100 116 139 / 0.28);
}
.ms-item[data-open='true'] {
  border-color: rgb(var(--grp) / 0.6);
  box-shadow: 0 0 0 1px rgb(var(--grp) / 0.35);
}
</style>
