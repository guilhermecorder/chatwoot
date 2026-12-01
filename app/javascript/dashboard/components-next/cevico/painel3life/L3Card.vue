<script setup>
// ☀️🧊 MEU PAINEL 3 da LIFE (30/11) — o CARD de quem espera, no molde do
// P3CardPaciente da CEVICO: a conta de temperatura (chama, sol, floco, com a
// palavra), o nome inteiro, a pílula com a etapa da venda, "assunto · há
// quanto tempo" e três botões redondos: responder aqui (balão com a resposta
// sugerida já escrita), abrir a conversa e copiar a sugestão. O resto (o que
// a IA disse, o que o cliente disse, o porquê da temperatura) fica no "ver
// mais". Botão direito abre o mesmo menu.
import { ref, computed } from 'vue';
import { vCvMenu } from 'dashboard/composables/useCevicoContextMenu';
import {
  TEMP_INFO,
  temperaturaLife,
  porqueTemperatura,
  tempoEsperando,
} from 'dashboard/helper/lifePainel3';

const props = defineProps({
  row: { type: Object, required: true },
});

const emit = defineEmits(['responder', 'abrir', 'copiar', 'foco']);

const temperatura = computed(() => temperaturaLife(props.row));
const info = computed(() => TEMP_INFO[temperatura.value]);
const nome = computed(() => props.row.name || `#${props.row.display_id}`);
const meta = computed(() =>
  [
    props.row.topic_label,
    `esperando ${tempoEsperando(props.row.minutes)}`,
    props.row.pedidos > 1 ? `${props.row.pedidos} pedidos` : '',
  ]
    .filter(Boolean)
    .join(' · ')
);

const mais = ref(false);
const alternarMais = () => {
  mais.value = !mais.value;
  emit('foco', mais.value);
};
const raiz = ref(null);
const sair = event => {
  if (mais.value) return;
  if (event?.relatedTarget && raiz.value?.contains(event.relatedTarget)) return;
  emit('foco', false);
};

const menu = event => ({
  title: nome.value,
  subtitle: props.row.etapa || '',
  items: [
    {
      label: 'Responder aqui',
      icon: 'i-lucide-message-circle',
      action: () => emit('responder', event),
    },
    {
      label: 'Abrir a conversa',
      icon: 'i-lucide-external-link',
      action: () => emit('abrir'),
    },
    ...(props.row.sugestao
      ? [
          {
            label: 'Copiar a resposta sugerida',
            icon: 'i-lucide-copy',
            action: () => emit('copiar'),
          },
        ]
      : []),
  ],
});
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <article
    ref="raiz"
    v-cv-menu="menu"
    class="p3-cartao"
    :class="info.classe"
    @mouseenter="emit('foco', true)"
    @mouseleave="sair"
    @focusin="emit('foco', true)"
    @focusout="sair"
  >
    <div class="flex items-start gap-3">
      <span
        class="p3-conta"
        role="img"
        :title="info.rotulo"
        :aria-label="info.rotulo"
      >
        <span :class="info.icone" class="text-lg" aria-hidden="true" />
      </span>
      <div class="min-w-0 flex-1 flex flex-col gap-1.5">
        <h3 class="p3-cartao-nome m-0">{{ nome }}</h3>
        <span
          v-if="row.etapa"
          class="p3-pilula p3-gente self-start l3-pilula"
          title="Etapa da venda"
        >
          <span class="i-lucide-user-round" aria-hidden="true" />
          {{ row.etapa }}
        </span>
        <p class="p3-cartao-meta m-0">{{ meta }}</p>
        <p v-if="row.cliente_esperando" class="l3-esperando m-0">
          <span class="i-lucide-message-circle-warning" aria-hidden="true" />
          cliente escreveu por último
        </p>
      </div>
    </div>

    <div class="flex items-center gap-2 mt-auto">
      <button
        type="button"
        class="p3-botao p3-botao-principal"
        title="Responder aqui"
        aria-label="Responder aqui"
        @click="emit('responder', $event)"
      >
        <span class="i-lucide-message-circle text-base" aria-hidden="true" />
      </button>
      <button
        type="button"
        class="p3-botao"
        title="Abrir a conversa"
        aria-label="Abrir a conversa"
        @click="emit('abrir')"
      >
        <span class="i-lucide-external-link text-base" aria-hidden="true" />
      </button>
      <button
        v-if="row.sugestao"
        type="button"
        class="p3-botao"
        title="Copiar a resposta sugerida"
        aria-label="Copiar a resposta sugerida"
        @click="emit('copiar')"
      >
        <span class="i-lucide-copy text-base" aria-hidden="true" />
      </button>
      <button
        type="button"
        class="l3-mais ml-auto"
        :aria-expanded="mais"
        :aria-controls="`l3-mais-${row.conversation_id}`"
        @click="alternarMais"
      >
        <span
          class="i-lucide-chevron-down l3-seta"
          :class="mais ? 'l3-seta-aberta' : ''"
          aria-hidden="true"
        />
        {{ mais ? 'ver menos' : 'ver mais' }}
      </button>
    </div>

    <div
      v-show="mais"
      :id="`l3-mais-${row.conversation_id}`"
      class="l3-detalhe"
    >
      <p class="l3-motivo m-0">
        <span :class="info.icone" aria-hidden="true" />
        {{ info.rotulo }}: {{ porqueTemperatura(row) }}
      </p>
      <p v-if="row.motivo" class="m-0">
        <b>A IA disse:</b>
        {{ row.motivo }}
      </p>
      <p v-if="row.cliente_disse" class="m-0">
        <b>O cliente disse:</b>
        “{{ row.cliente_disse }}”
      </p>
      <p v-if="row.sugestao" class="l3-sugestao m-0">
        <b>Resposta sugerida:</b>
        {{ row.sugestao }}
      </p>
    </div>
  </article>
</template>

<style scoped>
/* etapa comprida ("Vistoria Técnica Agendada") quebra a linha, não vaza do card */
.p3-cartao .p3-pilula.l3-pilula {
  max-width: 100%;
  white-space: normal;
  overflow-wrap: anywhere;
}
.l3-esperando {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  font-size: 0.72rem;
  font-weight: 700;
  color: var(--p3-tinta);
}
.l3-mais {
  white-space: nowrap;
  display: inline-flex;
  align-items: center;
  gap: 4px;
  padding: 2px 0;
  font-size: 0.74rem;
  font-weight: 700;
  color: var(--p3-tinta-2);
  cursor: pointer;
}
.l3-mais:hover {
  color: var(--p3-tinta);
}
.l3-seta {
  transition: transform 0.15s ease;
}
.l3-seta-aberta {
  transform: rotate(180deg);
}
.l3-detalhe {
  display: flex;
  flex-direction: column;
  gap: 6px;
  font-size: 0.8rem;
  line-height: 1.45;
  color: var(--p3-tinta-2);
  overflow-wrap: anywhere;
}
.l3-detalhe b {
  color: var(--p3-tinta);
}
.l3-motivo {
  display: flex;
  align-items: flex-start;
  gap: 6px;
  font-weight: 600;
  color: var(--p3-t-letra);
}
.l3-sugestao {
  padding: 8px 10px;
  border-radius: 12px;
  background: rgb(var(--p3-azul-rgb) / 0.08);
}
@media (prefers-reduced-motion: reduce) {
  .l3-seta {
    transition: none;
  }
}
</style>
