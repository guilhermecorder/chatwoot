<script setup>
// 🧭 item 448 → 451 — O PERÍODO DIA A DIA (sanfona própria).
// 🧭 item 451 (02/12), ele sobre o Investido × agendamentos: "sem margem,
// sem escala… inútil"; quer eixo, escala, margem, a variação, e que ocupe
// mais espaço. Então:
//   • o gráfico GRANDE na largura toda (altura ≥ 320 px no computador),
//     eixo da esquerda em R$, da direita em quantidade, 3–4 marcas cada,
//     datas embaixo, legenda e dica ao passar o mouse;
//   • no cabeçalho, os totais do período com a variação contra o período
//     anterior em texto discreto (aqui ela faz sentido: "a porcentagem de
//     crescimento");
//   • chips para trocar a segunda linha (Agendamentos, Novos contatos,
//     Orçamentos, Avaliações, Consultas realizadas, Cirurgias) e chips de
//     fonte (Todas ou uma);
//   • embaixo, as roscas: de onde vêm os agendamentos e a verba.
// Dados: graficoPeriodo e donutsPorFonte (helper). Fonte sem série (formato
// antigo) volta para "Todas".
import { ref, computed, onMounted, onBeforeUnmount } from 'vue';
import P3Donut from 'dashboard/components-next/cevico/painel3/P3Donut.vue';
import AqSecao from './AqSecao.vue';
import AqLinhas from './AqLinhas.vue';
import {
  TOTAL_INFO,
  donutsPorFonte,
  formatarDinheiro,
  graficoPeriodo,
} from 'dashboard/helper/cevicoAquisicao';

const props = defineProps({
  board: { type: Object, default: null },
  // as fontes que aparecem: [{ key, label, cor, icone }]
  fontes: { type: Array, default: () => [] },
});

const campo = ref('agendaram');
const fonte = ref(TOTAL_INFO.key);

const opcoesFonte = computed(() => [
  { ...TOTAL_INFO, label: 'Todas' },
  ...props.fontes.filter(
    f => (props.board?.colunas?.[f.key]?.serie || []).length > 1
  ),
]);
const fonteOk = computed(() =>
  opcoesFonte.value.some(f => f.key === fonte.value)
    ? fonte.value
    : TOTAL_INFO.key
);
const g = computed(() =>
  graficoPeriodo(props.board, { fonte: fonteOk.value, campo: campo.value })
);
const donuts = computed(() =>
  donutsPorFonte(
    props.board,
    props.fontes.map(f => f.key)
  )
);

// altura: generosa no computador, menor no celular
const largo = ref(true);
let mq = null;
const medir = () => {
  largo.value = !mq || mq.matches;
};
onMounted(() => {
  if (typeof window === 'undefined' || !window.matchMedia) return;
  mq = window.matchMedia('(min-width: 768px)');
  medir();
  mq.addEventListener?.('change', medir);
});
onBeforeUnmount(() => mq?.removeEventListener?.('change', medir));
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <AqSecao
    id="graficos"
    titulo="Dia a dia"
    subtitulo="Investido e resultado no período."
    icone="i-lucide-chart-line"
  >
    <section
      class="p3-vidro aq-gr-grande"
      aria-label="Investido e resultado por dia"
    >
      <header class="aq-gr-cab">
        <dl v-if="g" class="aq-gr-totais">
          <div
            v-for="t in g.totais"
            :key="t.key"
            class="aq-gr-total"
            :style="{ '--aq-c': t.cor }"
          >
            <dt class="aq-rot">
              <span class="aq-gr-traco" aria-hidden="true" />
              {{ t.label }}
            </dt>
            <dd class="aq-gr-total-num">{{ t.texto }}</dd>
            <dd v-if="t.variacao" class="aq-gr-total-var">
              {{ t.variacao }}
            </dd>
          </div>
        </dl>
      </header>

      <div class="aq-gr-filtros">
        <div
          v-if="g && g.campos.length > 1"
          class="aq-gr-chips"
          role="group"
          aria-label="Linha do resultado"
        >
          <button
            v-for="c in g.campos"
            :key="c.key"
            type="button"
            class="aq-chip"
            :style="{ '--aq-c': '#d97706' }"
            :aria-pressed="g.campo === c.key"
            @click="campo = c.key"
          >
            {{ c.label }}
          </button>
        </div>
        <div
          v-if="opcoesFonte.length > 1"
          class="aq-gr-chips"
          role="group"
          aria-label="Fonte do gráfico"
        >
          <button
            v-for="f in opcoesFonte"
            :key="f.key"
            type="button"
            class="aq-chip"
            :style="{ '--aq-c': f.cor }"
            :aria-pressed="fonteOk === f.key"
            @click="fonte = f.key"
          >
            <span class="aq-bola" aria-hidden="true">
              <span :class="f.icone" />
            </span>
            {{ f.label }}
          </button>
        </div>
      </div>

      <AqLinhas
        v-if="g"
        :series="g.series"
        :labels="g.labels"
        escala="eixos"
        :altura="largo ? 340 : 240"
        descricao="Investido e resultado por dia, com eixos"
      />
      <p v-else class="aq-vazio">
        <span class="i-lucide-chart-line" aria-hidden="true" />
        Poucos dias com dados para desenhar.
      </p>
    </section>

    <div v-if="donuts.agendamentos || donuts.verba" class="aq-gr-roscas">
      <section
        v-if="donuts.agendamentos"
        class="p3-vidro aq-gr-cartao"
        aria-label="Agendamentos por fonte"
      >
        <h3 class="aq-gr-titulo">
          <span class="i-lucide-calendar-check" aria-hidden="true" />
          De onde vêm os agendamentos
        </h3>
        <P3Donut :slices="donuts.agendamentos" unit="agendamentos" />
      </section>
      <section
        v-if="donuts.verba"
        class="p3-vidro aq-gr-cartao"
        aria-label="Investimento por fonte"
      >
        <h3 class="aq-gr-titulo">
          <span class="i-lucide-wallet" aria-hidden="true" />
          Para onde vai a verba
        </h3>
        <P3Donut
          :slices="donuts.verba"
          :format="formatarDinheiro"
          unit="investido"
        />
      </section>
    </div>
  </AqSecao>
</template>

<style scoped>
.cv-page.p3 .p3-vidro.aq-gr-grande {
  display: flex;
  flex-direction: column;
  gap: 18px;
  min-width: 0;
  padding: 24px 24px 18px;
  border-radius: 26px;
}
@media (max-width: 479px) {
  .cv-page.p3 .p3-vidro.aq-gr-grande {
    padding: 16px 12px 12px;
  }
}
.aq-gr-totais {
  display: flex;
  flex-wrap: wrap;
  gap: 16px 40px;
  margin: 0;
}
.aq-gr-total {
  display: flex;
  flex-direction: column;
  gap: 4px;
  min-width: 0;
}
.aq-gr-total dd {
  margin: 0;
}
.aq-gr-traco {
  display: inline-block;
  width: 16px;
  height: 4px;
  border-radius: 9999px;
  background: var(--aq-c);
}
.aq-gr-total-num {
  font-size: clamp(1.5rem, 1.1rem + 1.4vw, 2.1rem);
  font-weight: 800;
  line-height: 1.05;
  letter-spacing: -0.03em;
  font-variant-numeric: tabular-nums;
  white-space: nowrap;
  color: var(--p3-tinta);
}
.aq-gr-total-var {
  font-size: 0.76rem;
  font-weight: 600;
  color: var(--p3-tinta-2);
}
.aq-gr-filtros {
  display: flex;
  flex-direction: column;
  gap: 10px;
}
.aq-gr-chips {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
}
.aq-gr-roscas {
  display: grid;
  gap: 20px;
  margin-top: 24px;
  grid-template-columns: repeat(auto-fit, minmax(min(100%, 320px), 1fr));
}
.cv-page.p3 .p3-vidro.aq-gr-cartao {
  display: flex;
  flex-direction: column;
  gap: 16px;
  min-width: 0;
  padding: 22px;
  border-radius: 26px;
}
.aq-gr-titulo {
  display: flex;
  align-items: center;
  gap: 8px;
  margin: 0;
  font-size: 0.95rem;
  font-weight: 800;
  color: var(--p3-tinta);
}
:global(.dark .aq-gr-total-var) {
  color: #cbd5e1;
}
</style>
