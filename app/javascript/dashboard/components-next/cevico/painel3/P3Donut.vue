<script setup>
// 🍩 item 442 — o DONUT do Meu Painel 3 com GRADIENTE e VIDRO (ele, 30/11:
// "gostei dos dashboardzinhos de donut… mas se for possível usar a mesma
// intenção de gradiente, de glass, desses gráficos que a gente está usando
// no restante, ficaria incrível"). Mesmo jeito de usar do DonutChart do kit
// (slices = [{ key, label, value, color }], até 6 fatias, total no miolo,
// passar o mouse destaca a fatia), mas cada fatia é um arco de ponta
// redonda pintado do tom claro ao forte, o trilho é translúcido, o anel tem
// um brilho leve e o miolo é um disco de vidro. Estilo em
// _cevico-painel3-graficos.scss (classes p3g-donut*). Os arcos vêm de
// arcosDonut (helper/cevicoPainel3Funil.js).
import { computed, ref, useId } from 'vue';
import { arcosDonut, clarear } from 'dashboard/helper/cevicoPainel3Funil';

const props = defineProps({
  slices: { type: Array, default: () => [] },
  size: { type: Number, default: 140 },
  thickness: { type: Number, default: 16 },
  format: {
    type: Function,
    default: v => Number(v || 0).toLocaleString('pt-BR'),
  },
  // palavra do todo, no miolo ("em aberto", "no período")
  unit: { type: String, default: '' },
  legend: { type: Boolean, default: true },
  emptyText: { type: String, default: 'nada no período' },
});

const base = `p3g-donut-${String(useId() || Math.random().toString(36).slice(2, 8)).replace(/[^\w-]/g, '')}`;

const MAX = 6;
const lista = computed(() => {
  const todas = props.slices
    .map(s => ({ ...s, value: Number(s.value) || 0 }))
    .filter(s => s.value > 0)
    .sort((a, b) => b.value - a.value);
  if (todas.length <= MAX) return todas;
  const resto = todas.slice(MAX - 1);
  return [
    ...todas.slice(0, MAX - 1),
    {
      key: 'outros',
      label: `Outros (${resto.length})`,
      color: '#94a3b8',
      value: resto.reduce((a, s) => a + s.value, 0),
    },
  ];
});
const total = computed(() => lista.value.reduce((a, s) => a + s.value, 0));
const pct = v => (total.value ? v / total.value : 0);
const pctTxt = v =>
  `${(pct(v) * 100).toLocaleString('pt-BR', { maximumFractionDigits: pct(v) < 0.1 ? 1 : 0 })}%`;

const meio = computed(() => props.size / 2);
const raio = computed(() => (props.size - props.thickness) / 2);
const arcos = computed(() => {
  const formas = arcosDonut(
    lista.value.map(s => s.value),
    { tamanho: props.size, espessura: props.thickness }
  );
  return lista.value
    .map((s, i) => ({
      ...s,
      forma: formas[i],
      idGrad: `${base}-${i}`,
      clara: clarear(s.color, 0.5),
    }))
    .filter(a => a.forma);
});

const hover = ref(null);
const miolo = computed(() => {
  const s = hover.value && lista.value.find(x => x.key === hover.value);
  if (s) return { grande: pctTxt(s.value), pequeno: s.label };
  return { grande: props.format(total.value), pequeno: props.unit };
});
const aria = computed(() =>
  [
    `${props.format(total.value)} ${props.unit}`.trim(),
    ...lista.value.map(
      s => `${s.label}: ${props.format(s.value)} (${pctTxt(s.value)})`
    ),
  ].join('; ')
);
</script>

<template>
  <div class="p3g-donut">
    <div
      class="p3g-donut-roda"
      :style="{
        '--p3g-donut-tam': `${size}px`,
        '--p3g-donut-esp': `${thickness}px`,
      }"
      role="img"
      :aria-label="total > 0 ? aria : emptyText"
    >
      <span class="p3g-donut-vidro" aria-hidden="true" />
      <svg
        :width="size"
        :height="size"
        :viewBox="`0 0 ${size} ${size}`"
        aria-hidden="true"
      >
        <defs>
          <linearGradient
            v-for="a in arcos"
            :id="a.idGrad"
            :key="a.idGrad"
            gradientUnits="userSpaceOnUse"
            :x1="a.forma.x1"
            :y1="a.forma.y1"
            :x2="a.forma.x2"
            :y2="a.forma.y2"
          >
            <stop offset="0%" :style="{ stopColor: a.clara }" />
            <stop offset="100%" :style="{ stopColor: a.color }" />
          </linearGradient>
        </defs>
        <circle
          class="p3g-donut-trilho"
          :class="{ 'p3g-donut-trilho-vazio': total <= 0 }"
          :cx="meio"
          :cy="meio"
          :r="raio"
          fill="none"
          :stroke-width="thickness"
        />
        <path
          v-for="a in arcos"
          :key="a.key"
          class="p3g-donut-fatia"
          :class="{ 'p3g-donut-fatia-apagada': hover && hover !== a.key }"
          :d="a.forma.d"
          fill="none"
          :stroke="a.forma.ponto ? a.color : `url(#${a.idGrad})`"
          :stroke-width="hover === a.key ? thickness + 4 : thickness"
          stroke-linecap="round"
          @mouseenter="hover = a.key"
          @mouseleave="hover = null"
        >
          <title>
            {{ a.label }}: {{ format(a.value) }} ({{ pctTxt(a.value) }})
          </title>
        </path>
      </svg>
      <span class="p3g-donut-miolo" aria-hidden="true">
        <template v-if="total > 0">
          <b
            class="p3g-donut-num"
            :class="{ 'p3g-donut-num-longo': String(miolo.grande).length > 8 }"
          >
            {{ miolo.grande }}
          </b>
          <small v-if="miolo.pequeno" class="p3g-donut-unid">
            {{ miolo.pequeno }}
          </small>
        </template>
        <span v-else class="p3g-donut-vazio">{{ emptyText }}</span>
      </span>
    </div>
    <ul v-if="legend && lista.length" class="p3g-donut-legenda">
      <li
        v-for="s in lista"
        :key="s.key"
        :class="{ 'p3g-donut-item-apagado': hover && hover !== s.key }"
        @mouseenter="hover = s.key"
        @mouseleave="hover = null"
      >
        <span
          class="p3g-donut-bola"
          :style="{
            background: `linear-gradient(135deg, ${clarear(s.color, 0.5)}, ${s.color})`,
          }"
          aria-hidden="true"
        />
        <span class="p3g-donut-rot">{{ s.label }}</span>
        <span class="p3g-donut-val">{{ format(s.value) }}</span>
        <b class="p3g-donut-pct">{{ pctTxt(s.value) }}</b>
      </li>
    </ul>
  </div>
</template>
