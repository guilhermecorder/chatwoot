<script setup>
// 📈 item 451 (02/12) — UM gráfico de linha grande com CHIPS para ele
// escolher o indicador (Meu Painel 3, macroindicadores). Ele: barra
// horizontal "eu odeio… só ocupa espaço"; "menos número solto e mais
// gráfico". Em cima, os chips (botões de verdade, aria-pressed) e o total do
// indicador escolhido em destaque, com o "antes" discreto; no meio, a linha
// com eixo e escala (CompareLine do kit: curva monotone que não inventa pico,
// antes pontilhado, dica ao passar o mouse); embaixo, os anéis pequenos da
// conversão entre as etapas.
//   linhas = [{ chave, rotulo, medida, valor, anterior, serie,
//               serieAnterior, contexto, bomQuandoSobe, ausente }]
//   aneis  = [{ chave, rotulo, atual, anterior }]
import { computed, ref, watch } from 'vue';
import CompareLine from 'dashboard/components-next/cevico/CompareLine.vue';
import { formatarTaxa, semNumeros } from 'dashboard/helper/cevicoPainel3Funil';
import P3Anel from './P3Anel.vue';

const props = defineProps({
  linhas: { type: Array, default: () => [] },
  padrao: { type: String, default: '' },
  aneis: { type: Array, default: () => [] },
  journey: { type: Object, default: null },
  // nome do grupo de chips para o leitor de tela
  rotulo: { type: String, default: 'Indicador do gráfico' },
  height: { type: Number, default: 220 },
});

const n = v =>
  v === null || v === undefined ? '—' : Number(v).toLocaleString('pt-BR');

const disponiveis = computed(() =>
  props.linhas.filter(l => !l.ausente && Array.isArray(l.serie))
);
const escolhida = ref(null);
watch(
  () => props.padrao,
  () => {
    escolhida.value = null;
  }
);
const linha = computed(
  () =>
    disponiveis.value.find(l => l.chave === escolhida.value) ||
    disponiveis.value.find(l => l.chave === props.padrao) ||
    disponiveis.value[0] ||
    null
);
const semBase = computed(
  () => !linha.value || semNumeros(linha.value.serie, linha.value.serieAnterior)
);
const extras = computed(() => ({
  leadValues: linha.value?.contexto || [],
  leadLabels: props.journey?.contexto?.rotulos || [],
  leadWeekends: props.journey?.contexto?.fins_de_semana || [],
  weekends: props.journey?.fins_de_semana || [],
  partial: !!props.journey?.parcial,
}));
const antesTexto = computed(() =>
  linha.value && linha.value.anterior !== null
    ? `antes ${n(linha.value.anterior)}`
    : ''
);
const aneisOk = computed(() => props.aneis.filter(Boolean));
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <div class="p3le">
    <div class="p3le-topo">
      <div
        v-if="disponiveis.length > 1"
        class="p3-seg p3le-chips"
        role="group"
        :aria-label="rotulo"
      >
        <button
          v-for="l in disponiveis"
          :key="l.chave"
          type="button"
          class="p3-seg-item"
          :aria-pressed="linha?.chave === l.chave"
          @click="escolhida = l.chave"
        >
          {{ l.rotulo }}
        </button>
      </div>
      <p v-if="linha" class="p3le-total" aria-live="polite">
        <b class="p3le-num">{{ n(linha.valor) }}</b>
        <span class="p3le-total-lado">
          <span class="p3le-total-rot">{{ linha.rotulo }}</span>
          <span v-if="antesTexto" class="p3le-antes">{{ antesTexto }}</span>
        </span>
      </p>
    </div>

    <div v-if="semBase" class="p3g-vazio" role="status">
      <span class="p3g-vazio-linha" aria-hidden="true" />
      <span class="p3g-vazio-texto">Sem base ainda</span>
    </div>
    <CompareLine
      v-else
      :key="linha.chave"
      :values="linha.serie"
      :prev-values="linha.serieAnterior"
      :labels="journey?.rotulos || []"
      :prev-labels="journey?.rotulos_anterior || []"
      v-bind="extras"
      current-label="agora"
      previous-label="antes"
      base-note=""
      :unit="linha.medida"
      :good-when-up="linha.bomQuandoSobe !== false"
      :axis-headroom="1.5"
      :height="height"
      color="#2563eb"
    />

    <div v-if="aneisOk.length" class="p3le-aneis">
      <P3Anel
        v-for="a in aneisOk"
        :key="a.chave"
        :pct="a.atual"
        :rotulo="a.rotulo"
        :antes="a.anterior === null ? '' : formatarTaxa(a.anterior)"
        :tamanho="78"
        :espessura="8"
      />
    </div>
  </div>
</template>

<style scoped>
.p3le {
  display: flex;
  flex-direction: column;
  gap: 20px;
  min-width: 0;
}
.p3le-topo {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 14px 20px;
  min-width: 0;
}
.p3le-chips {
  max-width: 100%;
}
.p3le-total {
  display: flex;
  align-items: center;
  gap: 12px;
  min-width: 0;
  margin: 0;
  padding: 10px 16px;
  border-radius: 16px;
  background: rgb(var(--p3-azul-rgb, 37 99 235) / 0.07);
  border: 1px solid rgb(var(--p3-azul-rgb, 37 99 235) / 0.14);
}
.p3le-num {
  font-size: clamp(1.4rem, 1.1rem + 1vw, 1.9rem);
  font-weight: 800;
  line-height: 1;
  letter-spacing: -0.02em;
  white-space: nowrap;
  font-variant-numeric: tabular-nums;
  color: var(--p3-tinta, #0b1a40);
}
.p3le-total-lado {
  display: flex;
  flex-direction: column;
  gap: 2px;
  min-width: 0;
}
.p3le-total-rot {
  font-size: 0.78rem;
  font-weight: 700;
  line-height: 1.2;
  color: var(--p3-tinta, #0b1a40);
}
.p3le-antes {
  font-size: 0.72rem;
  font-weight: 600;
  white-space: nowrap;
  font-variant-numeric: tabular-nums;
  color: var(--p3-tinta-2, #475569);
}
.p3le-aneis {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(min(100%, 136px), 1fr));
  gap: 18px 16px;
  padding-top: 18px;
  border-top: 1px solid rgb(var(--p3-azul-rgb, 37 99 235) / 0.12);
}
:global(.dark .p3le-total) {
  background: rgb(255 255 255 / 0.05);
  border-color: rgb(255 255 255 / 0.12);
}
:global(.dark .p3le-aneis) {
  border-top-color: rgb(255 255 255 / 0.1);
}
</style>
