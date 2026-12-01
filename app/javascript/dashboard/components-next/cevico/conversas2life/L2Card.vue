<script setup>
// ☀️🚦 CONVERSAS 2.0 da LIFE (01/12/2026) — o CARD de uma conversa na lista.
// No molde do card do Meu Painel 3 da LIFE (L3Card): a conta de temperatura
// (chama, sol, floco, com a palavra), o nome inteiro, a pílula com a etapa da
// venda, "assunto · esperando há quanto tempo" e os botões redondos:
// responder aqui, abrir em Conversas e marcar visto. O resto (o que a IA
// disse, o que o cliente disse, o porquê da temperatura, como responder e a
// resposta sugerida) fica no "ver mais". Botão direito abre o mesmo menu.
// Nas filas só de leitura (IA cuidando, follow-up…) não há temperatura nem
// visto: o card mostra a última mensagem e há quanto tempo.
import { ref, computed } from 'vue';
import { vCvMenu } from 'dashboard/composables/useCevicoContextMenu';
import PatientSpaceIcon from 'dashboard/routes/dashboard/patient/PatientSpaceIcon.vue';
import { TEMP_INFO } from 'dashboard/helper/lifePainel3';
import {
  crmDaLinha,
  dicaDaLinha,
  ehDeTrabalho,
  estaAberta,
  etapaDaLinha,
  metaDaLinha,
} from 'dashboard/helper/lifeConversas2';

const props = defineProps({
  row: { type: Object, required: true },
  selecionado: { type: Boolean, default: false },
  ocupado: { type: Boolean, default: false },
  agora: { type: Date, required: true },
  // o bonequinho (Central do cliente) só para quem tem esse acesso
  podePessoa: { type: Boolean, default: false },
  nomeDoEspaco: { type: String, default: 'Central do cliente' },
});

const emit = defineEmits([
  'responder',
  'abrir',
  'visto',
  'aberto',
  'copiar',
  'pessoa',
]);

const trabalho = computed(() => ehDeTrabalho(props.row.fila));
const info = computed(() =>
  trabalho.value ? TEMP_INFO[props.row.temperatura] || TEMP_INFO.frio : null
);
const aberta = computed(() => estaAberta(props.row));
const meta = computed(() => metaDaLinha(props.row, props.agora));
const classes = computed(() => [
  info.value?.classe || '',
  trabalho.value && !aberta.value ? 'p3-cartao-visto' : '',
  props.selecionado ? 'l2-escolhido' : '',
]);

const mais = ref(false);

const menu = event => ({
  title: props.row.name,
  subtitle: etapaDaLinha(props.row),
  items: [
    {
      label: 'Responder aqui',
      icon: 'i-lucide-message-circle',
      action: () => emit('responder', event),
    },
    {
      label: 'Abrir em Conversas',
      icon: 'i-lucide-external-link',
      action: () => emit('abrir'),
    },
    ...(props.podePessoa && props.row.contact_id
      ? [
          {
            label: props.nomeDoEspaco,
            icon: 'i-lucide-user-round',
            action: () => emit('pessoa'),
          },
        ]
      : []),
    ...(trabalho.value
      ? [
          aberta.value
            ? {
                label: 'Marcar visto',
                icon: 'i-lucide-check',
                action: () => emit('visto', event),
              }
            : {
                label: 'Voltar para aberto',
                icon: 'i-lucide-undo-2',
                action: () => emit('aberto'),
              },
        ]
      : []),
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
  <article v-cv-menu="menu" class="p3-cartao l2-cartao" :class="classes">
    <div class="flex items-start gap-3">
      <span
        v-if="info"
        class="p3-conta"
        role="img"
        :title="info.rotulo"
        :aria-label="info.rotulo"
      >
        <span :class="info.icone" class="text-lg" aria-hidden="true" />
      </span>
      <div class="min-w-0 flex-1 flex flex-col gap-1.5">
        <h3 class="p3-cartao-nome m-0">{{ row.name }}</h3>
        <span
          class="p3-pilula p3-gente self-start l2-pilula"
          :title="`CRM: ${crmDaLinha(row)}`"
        >
          <span
            class="l2-ponto"
            :style="{ backgroundColor: row.etapa_cor || '#6B7280' }"
            aria-hidden="true"
          />
          {{ etapaDaLinha(row) }}
        </span>
        <p v-if="meta" class="p3-cartao-meta m-0">{{ meta }}</p>
        <p v-if="row.fila === 'sem_atendimento'" class="l2-alerta m-0">
          <span class="i-lucide-triangle-alert" aria-hidden="true" />
          Ninguém respondeu
        </p>
        <p
          v-else-if="trabalho && row.cliente_esperando"
          class="l2-esperando m-0"
        >
          <span class="i-lucide-message-circle-warning" aria-hidden="true" />
          cliente escreveu por último
        </p>
        <p v-if="row.ultima_msg" class="l2-trecho m-0">
          <span
            :class="
              row.quem_falou === 'cliente'
                ? 'i-lucide-user-round'
                : 'i-lucide-bot'
            "
            aria-hidden="true"
          />
          <span>{{ row.ultima_msg }}</span>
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
        title="Abrir em Conversas"
        aria-label="Abrir em Conversas"
        @click="emit('abrir')"
      >
        <span class="i-lucide-external-link text-base" aria-hidden="true" />
      </button>
      <button
        v-if="podePessoa && row.contact_id"
        type="button"
        class="p3-botao l2-pessoa"
        :title="nomeDoEspaco"
        :aria-label="nomeDoEspaco"
        @click="emit('pessoa')"
      >
        <PatientSpaceIcon :size="20" />
      </button>
      <button
        v-if="trabalho && aberta"
        type="button"
        class="p3-botao"
        title="Marcar visto"
        aria-label="Marcar visto"
        :disabled="ocupado"
        @click="emit('visto', $event)"
      >
        <span class="i-lucide-check text-base" aria-hidden="true" />
      </button>
      <button
        v-else-if="trabalho"
        type="button"
        class="p3-botao"
        title="Voltar para aberto"
        aria-label="Voltar para aberto"
        :disabled="ocupado"
        @click="emit('aberto')"
      >
        <span class="i-lucide-undo-2 text-base" aria-hidden="true" />
      </button>
      <button
        type="button"
        class="l2-mais ml-auto"
        :aria-expanded="mais"
        :aria-controls="`l2-mais-${row.conversation_id}`"
        @click="mais = !mais"
      >
        <span
          class="i-lucide-chevron-down l2-seta"
          :class="mais ? 'l2-seta-aberta' : ''"
          aria-hidden="true"
        />
        {{ mais ? 'ver menos' : 'ver mais' }}
      </button>
    </div>

    <div
      v-show="mais"
      :id="`l2-mais-${row.conversation_id}`"
      class="l2-detalhe"
    >
      <p v-if="info && row.temperatura_motivo" class="l2-motivo m-0">
        <span :class="info.icone" aria-hidden="true" />
        {{ info.rotulo }}: {{ row.temperatura_motivo }}
      </p>
      <p class="m-0">
        <b>CRM:</b>
        {{ crmDaLinha(row) }}
      </p>
      <p v-if="row.resumo" class="m-0">{{ row.resumo }}</p>
      <p v-if="row.ia_disse" class="m-0">
        <b>A IA disse:</b>
        {{ row.ia_disse }}
      </p>
      <p v-if="row.cliente_disse" class="m-0">
        <b>O cliente disse:</b>
        “{{ row.cliente_disse }}”
      </p>
      <p v-if="trabalho" class="m-0">
        <b>Como responder:</b>
        {{ dicaDaLinha(row) }}
      </p>
      <p v-if="row.sugestao" class="l2-sugestao m-0">
        <b>Resposta sugerida:</b>
        {{ row.sugestao }}
      </p>
    </div>
  </article>
</template>

<style scoped>
/* etapa comprida ("Vistoria Técnica Agendada") quebra a linha, não vaza */
.cv-page.p3 .p3-cartao .p3-pilula.l2-pilula {
  max-width: 100%;
  white-space: normal;
  overflow-wrap: anywhere;
}
/* o card escolhido (a conversa aberta ao lado): contorno forte */
.cv-page.p3 .p3-cartao.l2-escolhido {
  box-shadow:
    0 0 0 2px rgb(var(--p3-azul-rgb)),
    0 14px 28px -18px rgb(var(--p3-azul-rgb) / 0.9);
}
.l2-ponto {
  flex: none;
  width: 8px;
  height: 8px;
  border-radius: 9999px;
}
.cv-page.p3 .p3-botao.l2-pessoa {
  padding: 0;
}
.l2-alerta {
  display: inline-flex;
  align-items: center;
  align-self: flex-start;
  gap: 6px;
  padding: 3px 10px;
  border-radius: 9999px;
  font-size: 0.74rem;
  font-weight: 800;
  line-height: 1.2;
  color: #fff;
  background: var(--p3-tinta);
}
:global(.dark .l2-alerta) {
  color: #1c1410;
  background: #f8fafc;
}
.l2-esperando {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  font-size: 0.72rem;
  font-weight: 700;
  color: var(--p3-tinta);
}
/* a última mensagem: até duas linhas */
.l2-trecho {
  display: flex;
  align-items: flex-start;
  gap: 6px;
  font-size: 0.8rem;
  line-height: 1.35;
  color: var(--p3-tinta-2);
}
.l2-trecho > :first-child {
  flex: none;
  margin-top: 2px;
}
.l2-trecho > :last-child {
  display: -webkit-box;
  -webkit-box-orient: vertical;
  -webkit-line-clamp: 2;
  overflow: hidden;
  overflow-wrap: anywhere;
}
.l2-mais {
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
.l2-mais:hover {
  color: var(--p3-tinta);
}
.l2-seta {
  transition: transform 0.15s ease;
}
.l2-seta-aberta {
  transform: rotate(180deg);
}
.l2-detalhe {
  display: flex;
  flex-direction: column;
  gap: 6px;
  font-size: 0.8rem;
  line-height: 1.45;
  color: var(--p3-tinta-2);
  overflow-wrap: anywhere;
}
.l2-detalhe b {
  color: var(--p3-tinta);
}
.l2-motivo {
  display: flex;
  align-items: flex-start;
  gap: 6px;
  font-weight: 600;
  color: var(--p3-t-letra);
}
.l2-sugestao {
  padding: 8px 10px;
  border-radius: 12px;
  background: rgb(var(--p3-azul-rgb) / 0.08);
}
@media (prefers-reduced-motion: reduce) {
  .l2-seta {
    transition: none;
  }
}
</style>
