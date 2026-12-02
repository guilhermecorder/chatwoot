<script setup>
// 🧭 item 446 — LINHAS do Meu Painel · Aquisição: uma ou mais séries no
// mesmo eixo de dias, área em gradiente que some no transparente e um balão
// ao passar o mouse.
//   escala 'eixos'   = eixo Y à esquerda (séries eixo 'esq', ex.: R$) e à
//                      direita (eixo 'dir', ex.: pessoas), cada um com 3–4
//                      marcas redondas e linhas de grade; datas embaixo;
//   escala 'propria' = cada linha na sua escala, sem eixo (mini-linha);
//   escala 'comum'   = uma escala só, sem eixo.
//   compacto = a linhazinha de dentro do cartão (sem legenda nem balão).
//   faixas   = trechos [{ de, ate }] (índices) pintados por baixo da curva
//              e numerados (a microanálise das quedas da retenção).
// 🧭 item 448: série com menos de 2 pontos, ou toda em zero, não é
// desenhada; sem nenhuma, fica a frase calma no lugar.
// 🧭 item 451 (02/12), ele sobre o Investido × agendamentos: "sem margem,
// sem escala… inútil". Agora com eixos, escala, margem interna e curva
// MONOTONE (não inventa pico: caminhoSuave no helper), pontas redondas.
import { ref, computed, onMounted, onBeforeUnmount, useId } from 'vue';
import {
  caminhoSuave,
  marcasEixo,
  pontosDaSerie,
  serieDesenhavel,
} from 'dashboard/helper/cevicoAquisicao';

const props = defineProps({
  // [{ key, label, values: [n|null], cor, format, formatEixo?, eixo?,
  //    inteiro?, total? }]
  series: { type: Array, default: () => [] },
  labels: { type: Array, default: () => [] },
  altura: { type: Number, default: 180 },
  escala: { type: String, default: 'propria' },
  // teto mínimo (ex.: 100 para %)
  teto: { type: Number, default: 0 },
  compacto: { type: Boolean, default: false },
  legenda: { type: Boolean, default: true },
  faixas: { type: Array, default: () => [] },
  // quantas marcas no eixo Y (com o zero)
  marcas: { type: Number, default: 4 },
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

const valoresDe = s =>
  (s.values || []).map(v => (v === null || v === undefined ? null : Number(v)));
// só as séries que dá para desenhar (2 pontos ou mais, algo acima de zero)
const validas = computed(() =>
  props.series.filter(s => serieDesenhavel(valoresDe(s)))
);
const temDado = computed(() => validas.value.length > 0);
const comEixos = computed(() => props.escala === 'eixos' && !props.compacto);
const maiorDe = lista =>
  Math.max(
    props.teto || 0,
    0,
    ...lista.flatMap(s => valoresDe(s).filter(v => v !== null))
  );

// ── os eixos (só na escala 'eixos') ──
const lado = l =>
  validas.value.filter(s =>
    l === 'dir' ? s.eixo === 'dir' : s.eixo !== 'dir'
  );
const eixoDe = l => {
  const lista = lado(l);
  if (!lista.length) return null;
  const m = marcasEixo(maiorDe(lista), {
    quantas: props.marcas,
    inteiro: lista.every(s => s.inteiro),
  });
  const s0 = lista[0];
  const fmt =
    s0.formatEixo || s0.format || (x => Number(x).toLocaleString('pt-BR'));
  return {
    ...m,
    textos: m.marcas.map(v => fmt(v)),
    cor: lista.length === 1 ? s0.cor : null,
  };
};
const eixoEsq = computed(() => (comEixos.value ? eixoDe('esq') : null));
const eixoDir = computed(() => (comEixos.value ? eixoDe('dir') : null));

// margem interna: espaço do texto de cada eixo
const pad = computed(() => {
  if (props.compacto) return { cima: 3, baixo: 3, esq: 2, dir: 2 };
  if (!comEixos.value) return { cima: 16, baixo: 26, esq: 12, dir: 12 };
  const largo = e =>
    e ? Math.min(78, 14 + 6.4 * Math.max(...e.textos.map(t => t.length))) : 16;
  return {
    cima: 16,
    baixo: 30,
    esq: largo(eixoEsq.value),
    dir: largo(eixoDir.value),
  };
});
const chao = computed(() => props.altura - pad.value.baixo);
const yDe = (v, teto) =>
  pad.value.cima +
  (1 - Math.min(Math.max(v, 0), teto) / (teto || 1)) *
    (props.altura - pad.value.cima - pad.value.baixo);
const grade = computed(() => {
  const e = eixoEsq.value || eixoDir.value;
  if (!e) return [];
  return e.marcas.map(v => yDe(v, e.teto));
});

const tetoDa = (s, vals) => {
  if (comEixos.value) {
    const e = s.eixo === 'dir' ? eixoDir.value : eixoEsq.value;
    return e?.teto || 1;
  }
  if (props.escala === 'comum') return maiorDe(validas.value);
  return Math.max(...vals.filter(v => v !== null), 0) * 1.08;
};

const desenho = computed(() =>
  validas.value.map((s, k) => {
    const vals = valoresDe(s);
    const pts = pontosDaSerie(vals, {
      largura: largura.value,
      altura: props.altura,
      teto: tetoDa(s, vals),
      pad: pad.value,
    });
    const linha = caminhoSuave(pts);
    const area =
      pts.length > 1
        ? `${linha} L${pts[pts.length - 1].x},${chao.value} L${pts[0].x},${chao.value} Z`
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
const xDe = i => pad.value.esq + i * passo.value;
const mover = ev => {
  if (props.compacto || !total.value) return;
  const r = caixa.value?.getBoundingClientRect();
  if (!r) return;
  const x = ev.clientX - r.left - pad.value.esq;
  const i = passo.value ? Math.round(x / passo.value) : 0;
  foco.value = Math.min(total.value - 1, Math.max(0, i));
};
const xFoco = computed(() => (foco.value === null ? 0 : xDe(foco.value)));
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

// datas embaixo: até 6 marcas espalhadas (com eixos); começo, meio e fim
const ancoraDe = (i, n) => {
  if (i === 0) return 'start';
  return i === n - 1 ? 'end' : 'middle';
};
const marcasX = computed(() => {
  const n = props.labels.length;
  if (props.compacto || n < 2) return [];
  let idx;
  if (comEixos.value) {
    const cabe = Math.max(2, Math.min(6, Math.floor(largura.value / 70)));
    const salto = Math.max(1, Math.ceil((n - 1) / (cabe - 1)));
    idx = [];
    for (let i = 0; i < n - 1; i += salto) idx.push(i);
    if (idx.length > 1 && n - 1 - idx[idx.length - 1] < salto / 2) idx.pop();
    idx.push(n - 1);
  } else {
    idx = [...new Set([0, Math.floor((n - 1) / 2), n - 1])];
  }
  return idx.map(i => ({
    i,
    x: xDe(i),
    texto: props.labels[i],
    ancora: ancoraDe(i, n),
  }));
});

// as faixas sombreadas (trechos de queda), numeradas
const faixasDesenho = computed(() =>
  props.compacto || !temDado.value
    ? []
    : props.faixas
        .filter(f => Number.isFinite(f?.de) && Number.isFinite(f?.ate))
        .map((f, k) => ({
          k,
          x: xDe(f.de),
          w: Math.max(2, xDe(f.ate) - xDe(f.de)),
        }))
);
const corFaixa = computed(() => validas.value[0]?.cor || '#2563eb');

const aria = computed(
  () =>
    props.descricao ||
    validas.value
      .map(s => s.label)
      .filter(Boolean)
      .join(' × ')
);
const mostrarLegenda = computed(
  () =>
    props.legenda &&
    !props.compacto &&
    (validas.value.length > 1 || validas.value[0]?.total)
);
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <div class="aq-linhas" :class="{ 'aq-linhas-compacto': compacto }">
    <ul v-if="mostrarLegenda" class="aq-linhas-legenda">
      <li v-for="s in validas" :key="s.key">
        <span class="aq-linhas-traco" :style="{ background: s.cor }" />
        {{ s.label }}
        <small v-if="comEixos" class="aq-linhas-lado">
          {{ s.eixo === 'dir' ? 'eixo da direita' : 'eixo da esquerda' }}
        </small>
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
              :stop-opacity="d.k ? 0.12 : 0.24"
            />
            <stop offset="100%" :stop-color="d.cor" stop-opacity="0" />
          </linearGradient>
        </defs>

        <!-- faixas de queda (por baixo de tudo) -->
        <g v-for="f in faixasDesenho" :key="`fx-${f.k}`">
          <rect
            :x="f.x"
            :y="pad.cima"
            :width="f.w"
            :height="chao - pad.cima"
            :fill="corFaixa"
            :fill-opacity="f.k === 0 ? 0.16 : 0.09"
            rx="6"
          />
          <circle
            :cx="f.x + f.w / 2"
            :cy="pad.cima + 10"
            r="9"
            :fill="corFaixa"
          />
          <text
            class="aq-linhas-faixa-n"
            :x="f.x + f.w / 2"
            :y="pad.cima + 14"
            text-anchor="middle"
          >
            {{ f.k + 1 }}
          </text>
        </g>

        <!-- grade e eixos -->
        <template v-if="comEixos">
          <line
            v-for="(y, i) in grade"
            :key="`g-${i}`"
            class="aq-linhas-grade"
            :class="{ 'aq-linhas-chao': i === 0 }"
            :x1="pad.esq"
            :x2="largura - pad.dir"
            :y1="y"
            :y2="y"
          />
          <template v-if="eixoEsq">
            <text
              v-for="(t, i) in eixoEsq.textos"
              :key="`e-${i}`"
              class="aq-linhas-eixo"
              :x="pad.esq - 8"
              :y="yDe(eixoEsq.marcas[i], eixoEsq.teto) + 4"
              text-anchor="end"
              :style="eixoEsq.cor && eixoDir ? { fill: eixoEsq.cor } : null"
            >
              {{ t }}
            </text>
          </template>
          <template v-if="eixoDir">
            <text
              v-for="(t, i) in eixoDir.textos"
              :key="`d-${i}`"
              class="aq-linhas-eixo"
              :x="largura - pad.dir + 8"
              :y="yDe(eixoDir.marcas[i], eixoDir.teto) + 4"
              text-anchor="start"
              :style="eixoDir.cor ? { fill: eixoDir.cor } : null"
            >
              {{ t }}
            </text>
          </template>
        </template>
        <line
          v-else-if="!compacto"
          class="aq-linhas-chao"
          :x1="pad.esq"
          :x2="largura - pad.dir"
          :y1="chao"
          :y2="chao"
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
            :y2="chao"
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
          v-for="m in marcasX"
          :key="m.i"
          class="aq-linhas-data"
          :x="m.x"
          :y="altura - 8"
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
  gap: 6px 18px;
  margin: 0 0 10px;
  padding: 0;
  list-style: none;
  font-size: 0.8rem;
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
.aq-linhas-lado {
  font-size: 0.7rem;
  font-weight: 600;
  opacity: 0.8;
}
.aq-linhas-traco {
  width: 16px;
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
.aq-linhas-grade {
  stroke: rgb(var(--p3-azul-rgb, 37 99 235) / 0.1);
  stroke-width: 1;
  stroke-dasharray: 3 5;
}
.aq-linhas-chao {
  stroke: rgb(var(--p3-azul-rgb, 37 99 235) / 0.25);
  stroke-width: 1.5;
  stroke-dasharray: none;
  stroke-linecap: round;
}
.aq-linhas-eixo {
  font-size: 11px;
  font-weight: 700;
  font-variant-numeric: tabular-nums;
  fill: var(--p3-tinta-2);
}
.aq-linhas-faixa-n {
  font-size: 11px;
  font-weight: 800;
  fill: #fff;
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
  gap: 4px;
  min-width: 140px;
  padding: 10px 12px;
  border-radius: 12px;
  font-size: 0.74rem;
  white-space: nowrap;
  pointer-events: none;
  color: var(--p3-tinta);
  background: rgba(255, 255, 255, 0.97);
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
:global(.dark .aq-linhas-data),
:global(.dark .aq-linhas-eixo) {
  fill: #cbd5e1;
}
:global(.dark .aq-linhas-legenda) {
  color: #cbd5e1;
}
:global(.dark .aq-linhas-grade) {
  stroke: rgba(255, 255, 255, 0.1);
}
:global(.dark .aq-linhas-chao) {
  stroke: rgba(255, 255, 255, 0.22);
}
</style>
