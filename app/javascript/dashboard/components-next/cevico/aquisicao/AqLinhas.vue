<script setup>
// 🧭 item 446 — LINHAS do Meu Painel · Aquisição: uma ou mais séries no
// mesmo eixo de dias, curva arredondada, área em gradiente que some no
// transparente e um balão ao passar o mouse.
//   escala 'propria' = cada linha na sua escala (R$ × pessoas no mesmo
//   gráfico, cada uma do chão ao teto); 'comum' = uma escala só (ex.: a
//   retenção do vídeo, de 0 a 100%).
//   compacto = a linhazinha do cabeçalho da coluna (sem legenda nem balão).
// A matemática mora em helper/cevicoAquisicao.js (pontosDaSerie, caminhoSuave).
// 🧭 item 448 (retorno dele: o gráfico "quase vazio, um ponto só"): série
// com menos de 2 pontos, ou toda em zero, não é desenhada (some da legenda);
// sem nenhuma, fica a frase calma no lugar. Legenda com o total do período
// (s.total) e datas maiores.
import { ref, computed, onMounted, onBeforeUnmount, useId } from 'vue';
import {
  caminhoSuave,
  pontosDaSerie,
  serieDesenhavel,
} from 'dashboard/helper/cevicoAquisicao';

const props = defineProps({
  // [{ key, label, values: [n|null], cor, format, total? }]
  series: { type: Array, default: () => [] },
  labels: { type: Array, default: () => [] },
  altura: { type: Number, default: 180 },
  escala: { type: String, default: 'propria' },
  // escala comum: teto mínimo (ex.: 100 para %)
  teto: { type: Number, default: 0 },
  compacto: { type: Boolean, default: false },
  vazio: { type: String, default: 'sem dados no período' },
  descricao: { type: String, default: '' },
});

const base = `aq-l-${String(useId() || Math.random().toString(36).slice(2, 8)).replace(/[^\w-]/g, '')}`;

const caixa = ref(null);
const largura = ref(320);
let observer = null;
onMounted(() => {
  if (caixa.value?.clientWidth) largura.value = caixa.value.clientWidth;
  if (typeof ResizeObserver !== 'undefined' && caixa.value) {
    observer = new ResizeObserver(entries => {
      const w = entries[0]?.contentRect?.width;
      if (w) largura.value = Math.max(60, Math.round(w));
    });
    observer.observe(caixa.value);
  }
});
onBeforeUnmount(() => observer?.disconnect());

const pad = computed(() =>
  props.compacto
    ? { cima: 3, baixo: 3, esq: 2, dir: 2 }
    : { cima: 16, baixo: 26, esq: 12, dir: 12 }
);

const valoresDe = s =>
  (s.values || []).map(v => (v === null ? null : Number(v)));
// só as séries que dá para desenhar (2 pontos ou mais, algo acima de zero)
const validas = computed(() =>
  props.series.filter(s => serieDesenhavel(valoresDe(s)))
);
const temDado = computed(() => validas.value.length > 0);
const tetoComum = computed(() =>
  Math.max(
    props.teto || 0,
    ...validas.value.flatMap(s => valoresDe(s).filter(v => v !== null))
  )
);

const desenho = computed(() =>
  validas.value.map((s, k) => {
    const vals = valoresDe(s);
    const teto =
      props.escala === 'comum'
        ? tetoComum.value
        : Math.max(...vals.filter(v => v !== null), 0);
    const pts = pontosDaSerie(vals, {
      largura: largura.value,
      altura: props.altura,
      teto: teto * (props.escala === 'comum' ? 1 : 1.08),
      pad: pad.value,
    });
    const linha = caminhoSuave(pts);
    const chao = props.altura - pad.value.baixo;
    const area =
      pts.length > 1
        ? `${linha} L${pts[pts.length - 1].x},${chao} L${pts[0].x},${chao} Z`
        : '';
    return { ...s, k, pts, linha, area, idGrad: `${base}-${k}` };
  })
);

// ── o balão ──
const foco = ref(null);
const total = computed(() =>
  Math.max(0, ...validas.value.map(s => (s.values || []).length))
);
const passo = computed(() =>
  total.value > 1
    ? (largura.value - pad.value.esq - pad.value.dir) / (total.value - 1)
    : 0
);
const mover = ev => {
  if (props.compacto || !total.value) return;
  const r = caixa.value?.getBoundingClientRect();
  if (!r) return;
  const x = ev.clientX - r.left - pad.value.esq;
  const i = passo.value ? Math.round(x / passo.value) : 0;
  foco.value = Math.min(total.value - 1, Math.max(0, i));
};
const xFoco = computed(() =>
  foco.value === null ? 0 : pad.value.esq + foco.value * passo.value
);
const fmt = (s, v) =>
  v === null || v === undefined
    ? '—'
    : (s.format || (x => Number(x).toLocaleString('pt-BR')))(v);
const balao = computed(() => {
  if (foco.value === null) return null;
  return {
    titulo: props.labels[foco.value] ?? '',
    linhas: validas.value.map(s => ({
      key: s.key,
      label: s.label,
      cor: s.cor,
      texto: fmt(s, (s.values || [])[foco.value]),
    })),
    lado: xFoco.value > largura.value / 2 ? 'esq' : 'dir',
  };
});

// datas embaixo: começo, meio e fim
const ancoraDe = (i, n) => {
  if (i === 0) return 'start';
  return i === n - 1 ? 'end' : 'middle';
};
const marcas = computed(() => {
  const n = props.labels.length;
  if (props.compacto || n < 2) return [];
  const idx = [...new Set([0, Math.floor((n - 1) / 2), n - 1])];
  return idx.map(i => ({
    i,
    x: pad.value.esq + i * passo.value,
    texto: props.labels[i],
    ancora: ancoraDe(i, n),
  }));
});

const aria = computed(
  () =>
    props.descricao ||
    validas.value
      .map(s => s.label)
      .filter(Boolean)
      .join(' × ')
);
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <div class="aq-linhas" :class="{ 'aq-linhas-compacto': compacto }">
    <ul
      v-if="!compacto && (validas.length > 1 || validas[0]?.total)"
      class="aq-linhas-legenda"
    >
      <li v-for="s in validas" :key="s.key">
        <span class="aq-linhas-traco" :style="{ background: s.cor }" />
        {{ s.label }}
        <b v-if="s.total">{{ s.total }}</b>
      </li>
    </ul>
    <div
      ref="caixa"
      class="aq-linhas-caixa"
      :style="{ height: `${altura}px` }"
      role="img"
      :aria-label="temDado ? aria : vazio"
      @mousemove="mover"
      @mouseleave="foco = null"
    >
      <p v-if="!temDado && !compacto" class="aq-linhas-vazio">{{ vazio }}</p>
      <svg
        v-if="temDado"
        :width="largura"
        :height="altura"
        :viewBox="`0 0 ${largura} ${altura}`"
        aria-hidden="true"
      >
        <defs>
          <linearGradient
            v-for="d in desenho"
            :id="d.idGrad"
            :key="d.idGrad"
            x1="0"
            y1="0"
            x2="0"
            y2="1"
          >
            <stop
              offset="0%"
              :stop-color="d.cor"
              :stop-opacity="d.k ? 0.12 : 0.26"
            />
            <stop offset="100%" :stop-color="d.cor" stop-opacity="0" />
          </linearGradient>
        </defs>
        <line
          v-if="!compacto"
          class="aq-linhas-chao"
          :x1="pad.esq"
          :x2="largura - pad.dir"
          :y1="altura - pad.baixo"
          :y2="altura - pad.baixo"
        />
        <template v-for="d in desenho" :key="d.key">
          <path v-if="d.area" :d="d.area" :fill="`url(#${d.idGrad})`" />
          <path
            :d="d.linha"
            fill="none"
            :stroke="d.cor"
            :stroke-width="compacto ? 2 : 3"
            stroke-linecap="round"
            stroke-linejoin="round"
          />
        </template>
        <template v-if="foco !== null">
          <line
            class="aq-linhas-guia"
            :x1="xFoco"
            :x2="xFoco"
            :y1="pad.cima"
            :y2="altura - pad.baixo"
          />
          <template v-for="d in desenho" :key="`f-${d.key}`">
            <circle
              v-for="p in d.pts.filter(q => q.i === foco)"
              :key="p.i"
              :cx="p.x"
              :cy="p.y"
              r="4.5"
              :fill="d.cor"
              class="aq-linhas-ponto"
            />
          </template>
        </template>
        <text
          v-for="m in marcas"
          :key="m.i"
          class="aq-linhas-data"
          :x="m.x"
          :y="altura - 7"
          :text-anchor="m.ancora"
        >
          {{ m.texto }}
        </text>
      </svg>
      <div
        v-if="balao"
        class="aq-linhas-balao"
        :class="`aq-linhas-balao-${balao.lado}`"
        :style="{ left: `${xFoco}px` }"
      >
        <b>{{ balao.titulo }}</b>
        <span v-for="l in balao.linhas" :key="l.key">
          <i :style="{ background: l.cor }" />
          {{ l.label }}: <strong>{{ l.texto }}</strong>
        </span>
      </div>
    </div>
  </div>
</template>

<style scoped>
.aq-linhas {
  min-width: 0;
}
.aq-linhas-legenda {
  display: flex;
  flex-wrap: wrap;
  gap: 4px 14px;
  margin: 0 0 8px;
  padding: 0;
  list-style: none;
  font-size: 0.78rem;
  font-weight: 700;
  color: var(--p3-tinta-2);
}
.aq-linhas-legenda li {
  display: inline-flex;
  align-items: center;
  gap: 6px;
}
.aq-linhas-legenda b {
  font-weight: 800;
  font-variant-numeric: tabular-nums;
  color: var(--p3-tinta);
}
.aq-linhas-traco {
  width: 14px;
  height: 4px;
  border-radius: 9999px;
}
.aq-linhas-caixa {
  position: relative;
  width: 100%;
}
.aq-linhas-caixa svg {
  display: block;
  overflow: visible;
}
.aq-linhas-vazio {
  display: grid;
  place-items: center;
  height: 100%;
  margin: 0;
  padding: 0 12px;
  font-size: 0.84rem;
  text-align: center;
  color: var(--p3-tinta-2);
  border-radius: 16px;
  background: rgb(var(--p3-azul-rgb, 37 99 235) / 0.05);
}
.aq-linhas-chao {
  stroke: rgb(var(--p3-azul-rgb, 37 99 235) / 0.22);
  stroke-width: 1.5;
  stroke-linecap: round;
}
.aq-linhas-guia {
  stroke: rgb(var(--p3-azul-rgb, 37 99 235) / 0.35);
  stroke-width: 1;
  stroke-dasharray: 3 3;
}
.aq-linhas-ponto {
  stroke: #fff;
  stroke-width: 2;
}
.aq-linhas-data {
  font-size: 11px;
  font-weight: 700;
  fill: var(--p3-tinta-2);
}
.aq-linhas-balao {
  position: absolute;
  top: 4px;
  z-index: 2;
  display: flex;
  flex-direction: column;
  gap: 3px;
  min-width: 130px;
  padding: 8px 10px;
  border-radius: 12px;
  font-size: 0.72rem;
  white-space: nowrap;
  pointer-events: none;
  color: var(--p3-tinta);
  background: rgba(255, 255, 255, 0.96);
  border: 1px solid rgb(var(--p3-azul-rgb, 37 99 235) / 0.18);
  box-shadow: 0 12px 24px -14px rgba(11, 26, 64, 0.5);
}
.aq-linhas-balao-dir {
  transform: translateX(10px);
}
.aq-linhas-balao-esq {
  transform: translateX(calc(-100% - 10px));
}
.aq-linhas-balao span {
  display: inline-flex;
  align-items: center;
  gap: 6px;
}
.aq-linhas-balao i {
  width: 8px;
  height: 8px;
  border-radius: 9999px;
}
:global(.dark .aq-linhas-balao) {
  background: rgba(15, 23, 42, 0.96);
  border-color: rgba(255, 255, 255, 0.14);
}
:global(.dark .aq-linhas-ponto) {
  stroke: #0f172a;
}
:global(.dark .aq-linhas-vazio) {
  color: #cbd5e1;
  background: rgba(255, 255, 255, 0.05);
}
:global(.dark .aq-linhas-data) {
  fill: #cbd5e1;
}
:global(.dark .aq-linhas-chao) {
  stroke: rgba(255, 255, 255, 0.2);
}
</style>
