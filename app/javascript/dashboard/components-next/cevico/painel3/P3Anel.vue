<script setup>
// 🧊 item 438 — o ANEL de uma taxa no Meu Painel 3 (retorno dele de 30/11:
// "o mínimo do mínimo de texto… pequenos gráficos, coisa para ter noção").
// Um círculo só, com a % no miolo, a ponta ARREDONDADA, o rótulo curto
// embaixo e a seta com a palavra (subiu / caiu) para antes. Sem base = só o
// trilho e uma palavra calma no miolo. O DonutChart do kit reparte um todo em
// fatias; aqui é uma taxa sozinha (que pode passar de 100%), por isso a peça.
// 💎 item 442 (ele: "a mesma intenção de gradiente, de glass"): o traço é um
// GRADIENTE do tom claro para o tom forte, o trilho é translúcido, o anel
// tem um brilho suave da própria cor e o miolo é um disco de VIDRO.
//   tom 'azul' = a cor da marca; tom 'temp' = a cor da temperatura do pai
//   (.p3-quente = oportunidade, verde · .p3-morno amarelo · .p3-frio vermelho).
// Vale dentro do `.p3` e na gaveta levada ao <body>: o estilo mora em
// _cevico-painel3-graficos.scss (classes p3g-anel*).
// 🔗 item 451 (02/12, ele: "subiu X% / caiu X%… isso não me interessa"): o
// Meu Painel 3 passa `antes` ("69%") no lugar da variação: uma linha discreta
// embaixo do rótulo, sem seta. A variação continua para quem ainda a usa.
import { computed, useId } from 'vue';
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
  // item 451: o valor de antes já escrito ("69%"); '' = não mostra
  antes: { type: String, default: '' },
  // 'azul' (marca) | 'temp' (a cor da temperatura do elemento pai)
  tom: { type: String, default: 'azul' },
  // texto para o leitor de tela quando não há rótulo visível
  descricao: { type: String, default: '' },
  // dentro de um botão que já diz tudo: o anel é só enfeite
  decorativo: { type: Boolean, default: false },
});

// id único do gradiente por anel (vários anéis na mesma tela)
// (só letras, números e hífen: o id vai dentro de um url(#…))
const idGrad = `p3g-anel-${String(useId() || Math.random().toString(36).slice(2, 8)).replace(/[^\w-]/g, '')}`;

const meio = computed(() => props.tamanho / 2);
const raio = computed(() => (props.tamanho - props.espessura) / 2);
const arco = computed(() => arcoAnel(props.pct, raio.value));
const tv = computed(() =>
  props.variacao ? textoVariacao(props.variacao) : null
);
const aria = computed(() =>
  [
    props.rotulo || props.descricao,
    props.pct === null ? props.vazio : formatarTaxa(props.pct),
    tv.value?.texto,
    props.antes ? `antes ${props.antes}` : '',
  ]
    .filter(Boolean)
    .join(': ')
);
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <figure
    class="p3g-anel"
    :class="[{ 'p3g-anel-sem': pct === null }, `p3g-tom-${tom}`]"
    :style="{
      '--p3g-anel-tam': `${tamanho}px`,
      '--p3g-anel-esp': `${espessura}px`,
    }"
  >
    <div
      class="p3g-anel-roda"
      :role="decorativo ? undefined : 'img'"
      :aria-label="decorativo ? undefined : aria"
      :aria-hidden="decorativo ? 'true' : undefined"
    >
      <!-- o miolo de vidro, atrás do número -->
      <span class="p3g-anel-vidro" aria-hidden="true" />
      <svg
        :width="tamanho"
        :height="tamanho"
        :viewBox="`0 0 ${tamanho} ${tamanho}`"
        aria-hidden="true"
      >
        <defs>
          <!-- o anel começa às 12 h (girado -90°): o tom claro fica no começo
               do traço e o forte perto do fim -->
          <linearGradient :id="idGrad" x1="1" y1="1" x2="0" y2="0">
            <stop offset="0%" class="p3g-stop-clara" />
            <stop offset="100%" class="p3g-stop-forte" />
          </linearGradient>
        </defs>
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
          :stroke="`url(#${idGrad})`"
          :stroke-width="espessura"
          stroke-linecap="round"
          :stroke-dasharray="`${arco.cheio} ${arco.total}`"
          :transform="`rotate(-90 ${meio} ${meio})`"
        />
      </svg>
      <span class="p3g-anel-miolo" aria-hidden="true">
        <slot>
          <b v-if="pct !== null" class="p3g-anel-num">
            {{ formatarTaxa(pct) }}
          </b>
          <span v-else class="p3g-anel-vazio">{{ vazio }}</span>
          <small v-if="sub" class="p3g-anel-sub">{{ sub }}</small>
        </slot>
      </span>
    </div>
    <figcaption v-if="rotulo || tv || antes" class="p3g-anel-pe">
      <span v-if="rotulo" class="p3g-anel-rot">{{ rotulo }}</span>
      <span v-if="antes" class="p3g-anel-antes">antes {{ antes }}</span>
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

<style scoped>
/* item 451: o "antes" discreto, no lugar do subiu/caiu */
.p3g-anel-antes {
  font-size: 11.5px;
  font-weight: 600;
  line-height: 1.2;
  white-space: nowrap;
  font-variant-numeric: tabular-nums;
  color: var(--p3g-tinta-2, #475569);
}
</style>
