<script setup>
// 🧊 item 438 — o ANEL de uma taxa no Meu Painel 3 (retorno dele de 30/11:
// "o mínimo do mínimo de texto… pequenos gráficos, coisa para ter noção").
// Um círculo só, com a % no miolo, a ponta ARREDONDADA, o rótulo curto
// embaixo e a seta com a palavra (subiu / caiu) para antes. Sem base = só o
// trilho e uma palavra calma no miolo. O DonutChart do kit reparte um todo em
// fatias; aqui é uma taxa sozinha (que pode passar de 100%), por isso a peça.
// Vale dentro do `.p3` e na gaveta levada ao <body>: o estilo mora em
// _cevico-painel3-graficos.scss (classes p3g-anel*).
import { computed } from 'vue';
import {
  arcoAnel,
  formatarTaxa,
  textoVariacao,
} from 'dashboard/helper/cevicoPainel3Funil';

const props = defineProps({
  // a taxa em % (null = sem base)
  pct: { type: Number, default: null },
  tamanho: { type: Number, default: 96 },
  espessura: { type: Number, default: 10 },
  // rótulo de até 4 palavras, embaixo do anel
  rotulo: { type: String, default: '' },
  // linha miúda no miolo, embaixo da % (ex.: "34 respostas")
  sub: { type: String, default: '' },
  // palavra do miolo quando não há base
  vazio: { type: String, default: 'Sem base' },
  // { sentido, pct | pontos } (variacao/variacaoPontos) ou null
  variacao: { type: Object, default: null },
});

const meio = computed(() => props.tamanho / 2);
const raio = computed(() => (props.tamanho - props.espessura) / 2);
const arco = computed(() => arcoAnel(props.pct, raio.value));
const tv = computed(() =>
  props.variacao ? textoVariacao(props.variacao) : null
);
const aria = computed(() =>
  [
    props.rotulo,
    props.pct === null ? props.vazio : formatarTaxa(props.pct),
    tv.value?.texto,
  ]
    .filter(Boolean)
    .join(': ')
);
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <figure
    class="p3g-anel"
    :class="{ 'p3g-anel-sem': pct === null }"
    :style="{ '--p3g-anel-tam': `${tamanho}px` }"
  >
    <div class="p3g-anel-roda" role="img" :aria-label="aria">
      <svg
        :width="tamanho"
        :height="tamanho"
        :viewBox="`0 0 ${tamanho} ${tamanho}`"
        aria-hidden="true"
      >
        <circle
          class="p3g-anel-trilho"
          :cx="meio"
          :cy="meio"
          :r="raio"
          fill="none"
          :stroke-width="espessura"
        />
        <circle
          v-if="arco && arco.cheio > 0"
          class="p3g-anel-arco"
          :cx="meio"
          :cy="meio"
          :r="raio"
          fill="none"
          :stroke-width="espessura"
          stroke-linecap="round"
          :stroke-dasharray="`${arco.cheio} ${arco.total}`"
          :transform="`rotate(-90 ${meio} ${meio})`"
        />
      </svg>
      <span class="p3g-anel-miolo" aria-hidden="true">
        <b v-if="pct !== null" class="p3g-anel-num">{{ formatarTaxa(pct) }}</b>
        <span v-else class="p3g-anel-vazio">{{ vazio }}</span>
        <small v-if="sub" class="p3g-anel-sub">{{ sub }}</small>
      </span>
    </div>
    <figcaption v-if="rotulo || tv" class="p3g-anel-pe">
      <span v-if="rotulo" class="p3g-anel-rot">{{ rotulo }}</span>
      <span
        v-if="tv && variacao.sentido !== 'sem_base'"
        class="p3g-var"
        :class="`p3g-var-${variacao.sentido}`"
      >
        <span :class="tv.icone" aria-hidden="true" />
        {{ tv.texto }}
      </span>
    </figcaption>
  </figure>
</template>
