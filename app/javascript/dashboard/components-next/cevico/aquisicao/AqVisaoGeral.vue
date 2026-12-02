<script setup>
// 🧭 item 446 → 448 → 451 — VISÃO GERAL do Meu Painel · Aquisição.
// Retorno dele (01/12): "a visão de planilha eu não tenho interesse, me
// interessa a visão de dashboard… o que for zero a gente pode tirar…
// adicionar e tirar". Então:
//   • uma fileira de chips das fontes (tocar põe/tira; fonte sem nada no
//     período começa fora e aparece na linha "Sem dados no período");
//   • o cartão RESULTADOS (a soma), largo e na frente;
//   • um cartão por fonte que aparece (AqCartaoFonte).
// 🧭 item 451 (02/12): os cartões perderam as barras e os selos
// "subiu/caiu"; agora seguem a jornada em três grupos com a conversão de
// cada etapa (ver AqCartaoFonte). "Blocos" (na faixa da sanfona) liga e
// desliga as partes dos cartões (Contato, Agenda, Cirurgia, No período,
// Dinheiro). As fontes vêm do servidor (agora 6, com "Parceiros e
// indicação" e "Sem origem"). O que a pessoa escolhe fica lembrado.
import { ref, computed } from 'vue';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import AqSecao from './AqSecao.vue';
import AqCartaoFonte from './AqCartaoFonte.vue';
import {
  PARTES,
  TOTAL_INFO,
  cartaoFonte,
} from 'dashboard/helper/cevicoAquisicao';

const props = defineProps({
  board: { type: Object, default: null },
  carregando: { type: Boolean, default: false },
  // fontesVisiveis(): [{ key, label, cor, icone, temDados, visivel }]
  fontes: { type: Array, default: () => [] },
  // as partes ligadas dos cartões (normalizarPartes)
  partes: { type: Array, default: () => [] },
});

const emit = defineEmits(['alternarFonte', 'alternarParte']);

const ajustar = ref(false);

const cartoes = computed(() =>
  props.fontes
    .filter(f => f.visivel)
    .map(f => cartaoFonte(props.board, f, props.partes))
);
const total = computed(() =>
  cartaoFonte(props.board, TOTAL_INFO, props.partes)
);
const semDados = computed(() =>
  props.fontes.filter(f => !f.temDados && !f.visivel).map(f => f.label)
);
const ligada = k => props.partes.includes(k);
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <AqSecao
    id="geral"
    titulo="Visão geral"
    subtitulo="A jornada de cada fonte, com a conversão."
    icone="i-lucide-layout-dashboard"
  >
    <template #acoes>
      <button
        type="button"
        class="p3-botao"
        :aria-expanded="ajustar"
        aria-controls="aq-vg-partes"
        @click="ajustar = !ajustar"
      >
        <span class="i-lucide-sliders-horizontal" aria-hidden="true" />
        Blocos
      </button>
    </template>

    <!-- as partes dos cartões (liga e desliga) -->
    <div
      v-if="ajustar"
      id="aq-vg-partes"
      class="aq-vg-ajuste"
      role="group"
      aria-label="Blocos dos cartões"
    >
      <button
        v-for="p in PARTES"
        :key="p.key"
        type="button"
        class="aq-chip"
        :aria-pressed="ligada(p.key)"
        @click="emit('alternarParte', p.key)"
      >
        <span :class="p.icone" aria-hidden="true" />
        {{ p.label }}
        <span
          class="aq-chip-estado"
          :class="ligada(p.key) ? 'i-lucide-check' : 'i-lucide-plus'"
          aria-hidden="true"
        />
      </button>
    </div>

    <!-- as fontes (põe e tira) -->
    <div class="aq-vg-fontes" role="group" aria-label="Fontes no painel">
      <button
        v-for="f in fontes"
        :key="f.key"
        type="button"
        class="aq-chip"
        :class="{ 'aq-chip-sem': !f.temDados }"
        :style="{ '--aq-c': f.cor }"
        :aria-pressed="f.visivel"
        @click="emit('alternarFonte', f)"
      >
        <span class="aq-bola" aria-hidden="true">
          <span :class="f.icone" />
        </span>
        {{ f.label }}
        <span
          class="aq-chip-estado"
          :class="f.visivel ? 'i-lucide-check' : 'i-lucide-plus'"
          aria-hidden="true"
        />
      </button>
    </div>
    <p v-if="board && semDados.length" class="aq-mudo aq-vg-sem">
      <span class="i-lucide-eye-off flex-none" aria-hidden="true" />
      Sem dados no período: {{ semDados.join(', ') }}.
    </p>

    <div v-if="!board && carregando" class="aq-vg-cartoes">
      <SkeletonPiece variant="block" class="h-44 aq-vg-largo" :order="1" />
      <SkeletonPiece
        v-for="i in 3"
        :key="i"
        variant="block"
        class="h-64"
        :order="i + 1"
      />
    </div>
    <div v-else-if="board" class="aq-vg-cartoes">
      <AqCartaoFonte :cartao="total" destaque />
      <AqCartaoFonte v-for="c in cartoes" :key="c.key" :cartao="c" />
      <p v-if="!cartoes.length" class="aq-mudo aq-vg-largo m-0">
        Nenhuma fonte escolhida. Toque numa fonte acima.
      </p>
    </div>
  </AqSecao>
</template>

<style scoped>
.aq-vg-ajuste,
.aq-vg-fontes {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
  margin-bottom: 16px;
}
.aq-vg-ajuste {
  padding: 12px;
  border-radius: 18px;
  background: rgb(var(--p3-azul-rgb) / 0.06);
  border: 1px solid rgb(var(--p3-azul-rgb) / 0.16);
}
.aq-vg-sem {
  display: flex;
  align-items: center;
  gap: 6px;
  margin: -4px 0 16px;
}
.aq-vg-cartoes {
  display: grid;
  gap: 20px;
  margin-top: 8px;
  align-items: start;
  grid-template-columns: repeat(auto-fill, minmax(min(100%, 340px), 1fr));
}
.aq-vg-largo {
  grid-column: 1 / -1;
}
:global(.dark .aq-vg-ajuste) {
  background: rgba(255, 255, 255, 0.05);
  border-color: rgba(255, 255, 255, 0.12);
}
</style>
