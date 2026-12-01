<script setup>
// 🧭 item 448 — DIVISÃO POR FONTE (sanfona própria): de onde vêm os
// agendamentos, para onde vai a verba e a linha investido × agendamentos.
// Só entra o gráfico que tem o que mostrar (retorno dele: o cartão da linha
// estava "quase vazio, um ponto só"): donut com uma fatia só some; linha
// precisa de 2 dias ou mais com algo acima de zero. Sem nenhum, a página
// nem monta a seção. Dados: graficosVisaoGeral (helper).
import { computed } from 'vue';
import P3Donut from 'dashboard/components-next/cevico/painel3/P3Donut.vue';
import AqSecao from './AqSecao.vue';
import AqLinhas from './AqLinhas.vue';
import {
  formatarDinheiro,
  graficosVisaoGeral,
} from 'dashboard/helper/cevicoAquisicao';

const props = defineProps({
  board: { type: Object, default: null },
  // as chaves das fontes que aparecem
  chaves: { type: Array, default: () => [] },
});

const g = computed(() => graficosVisaoGeral(props.board, props.chaves));
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <AqSecao
    id="graficos"
    titulo="Divisão por fonte"
    subtitulo="De onde vêm agendamentos e verba."
    icone="i-lucide-chart-pie"
  >
    <div class="aq-gr-grade">
      <section
        v-if="g.agendamentos"
        class="p3-vidro aq-gr-cartao"
        aria-label="Agendamentos por fonte"
      >
        <h3 class="aq-gr-titulo">
          <span class="i-lucide-calendar-check" aria-hidden="true" />
          Agendamentos
        </h3>
        <P3Donut :slices="g.agendamentos" unit="agendamentos" />
      </section>
      <section
        v-if="g.verba"
        class="p3-vidro aq-gr-cartao"
        aria-label="Investimento por fonte"
      >
        <h3 class="aq-gr-titulo">
          <span class="i-lucide-wallet" aria-hidden="true" />
          Investimento
        </h3>
        <P3Donut
          :slices="g.verba"
          :format="formatarDinheiro"
          unit="investido"
        />
      </section>
      <section
        v-if="g.linha"
        class="p3-vidro aq-gr-cartao"
        aria-label="Investido e agendamentos por dia"
      >
        <h3 class="aq-gr-titulo">
          <span class="i-lucide-chart-line" aria-hidden="true" />
          Dia a dia
        </h3>
        <AqLinhas
          :series="g.linha.series"
          :labels="g.linha.labels"
          :altura="200"
          descricao="Investido e agendamentos por dia, todas as fontes"
        />
      </section>
    </div>
  </AqSecao>
</template>

<style scoped>
.aq-gr-grade {
  display: grid;
  gap: 16px;
  grid-template-columns: repeat(auto-fit, minmax(min(100%, 300px), 1fr));
}
.cv-page.p3 .p3-vidro.aq-gr-cartao {
  display: flex;
  flex-direction: column;
  gap: 14px;
  min-width: 0;
  padding: 20px;
  border-radius: 24px;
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
</style>
