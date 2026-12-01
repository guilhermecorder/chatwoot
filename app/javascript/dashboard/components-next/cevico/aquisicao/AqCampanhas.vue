<script setup>
// 🧭 item 446 — RESULTADO POR CAMPANHA (Visão detalhada de uma fonte).
// Dados à esquerda (a tabela: objetivo, investido, leads, CPL, CTR,
// agendamentos, custo por agendamento, comparecimento, cirurgias, ROAS;
// as colunas de R$ somem na fonte sem verba), gráficos à direita: as
// barras do custo por agendamento (sem R$: dos agendamentos) e a linha
// investido × agendamentos no período. Tocar numa campanha (na tabela ou
// na barra) mostra a linha só dela; tocar de novo volta para todas.
import { ref, computed, watch } from 'vue';
import AqTabela from './AqTabela.vue';
import AqBarras from './AqBarras.vue';
import AqLinhas from './AqLinhas.vue';
import {
  CAMPOS_CAMPANHA,
  COR_AGENDAMENTO,
  barrasCampanhas,
  camposVisiveis,
  formatarDinheiro,
  formatarNumero,
  serieSomada,
  temDinheiro,
} from 'dashboard/helper/cevicoAquisicao';

const props = defineProps({
  campanhas: { type: Array, default: () => [] },
  // { key, label, cor, icone }
  fonte: { type: Object, required: true },
  titulo: { type: String, default: 'Resultado por campanha' },
  rotuloNome: { type: String, default: 'Campanha' },
});

const chave = c => c.id ?? c.nome;
const escolhida = ref(null);
watch(
  () => props.campanhas,
  () => {
    escolhida.value = null;
  }
);
const escolher = k => {
  escolhida.value = escolhida.value === k ? null : k;
};
const alvo = computed(
  () => props.campanhas.find(c => chave(c) === escolhida.value) || null
);

const comDinheiro = computed(() => temDinheiro(props.campanhas));
const campos = computed(() => camposVisiveis(CAMPOS_CAMPANHA, props.campanhas));
const barras = computed(() =>
  barrasCampanhas(props.campanhas, props.fonte.cor)
);

const linha = computed(() => {
  const listas = alvo.value
    ? [alvo.value.serie]
    : props.campanhas.map(c => c.serie);
  const s = serieSomada(listas, ['investimento', 'leads', 'agendaram']);
  const primeira = comDinheiro.value
    ? {
        key: 'investimento',
        label: 'Investido',
        values: s.investimento,
        cor: props.fonte.cor,
        format: formatarDinheiro,
      }
    : {
        key: 'leads',
        label: 'Leads',
        values: s.leads,
        cor: props.fonte.cor,
        format: formatarNumero,
      };
  return {
    labels: s.labels,
    series: [
      primeira,
      {
        key: 'agendaram',
        label: 'Agendamentos',
        values: s.agendaram,
        cor: COR_AGENDAMENTO,
        format: formatarNumero,
      },
    ],
  };
});
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <section class="aq-bloco" :aria-label="titulo">
    <h3 class="p3-h3 aq-bloco-titulo">
      <span class="i-lucide-layers" aria-hidden="true" />
      {{ titulo }}
    </h3>
    <p v-if="!campanhas.length" class="p3-vidro p3-vidro-pad p3-sub m-0">
      Nada desta fonte no período.
    </p>
    <div v-else class="p3-duo p3-duo-3-2">
      <div class="p3-vidro aq-bloco-tabela">
        <AqTabela
          :campos="campos"
          :linhas="campanhas"
          :rotulo-nome="rotuloNome"
          :escolhido="escolhida"
          :descricao="titulo"
          @escolher="escolher"
        />
      </div>
      <div class="flex min-w-0 flex-col gap-5">
        <section class="p3-vidro p3-vidro-pad flex flex-col gap-3">
          <h4 class="p3-rotulo m-0 inline-flex items-center gap-1.5">
            <span
              :class="
                comDinheiro ? 'i-lucide-target' : 'i-lucide-calendar-check'
              "
              aria-hidden="true"
            />
            {{ comDinheiro ? 'Custo por agendamento' : 'Agendamentos' }}
          </h4>
          <AqBarras
            :linhas="barras"
            :escolhido="escolhida"
            clicavel
            vazio="nenhum agendamento no período"
            @escolher="escolher"
          />
        </section>
        <section class="p3-vidro p3-vidro-pad flex flex-col gap-3">
          <div class="flex flex-wrap items-center justify-between gap-2">
            <h4 class="p3-rotulo m-0 inline-flex items-center gap-1.5">
              <span class="i-lucide-chart-line" aria-hidden="true" />
              {{ comDinheiro ? 'Investido' : 'Leads' }} × agendamentos
            </h4>
            <button
              v-if="alvo"
              type="button"
              class="aq-chip"
              title="Voltar para todas as campanhas"
              @click="escolhida = null"
            >
              {{ alvo.nome }}
              <span class="i-lucide-x" aria-hidden="true" />
            </button>
            <span v-else class="aq-chip aq-chip-quieto">Todas</span>
          </div>
          <AqLinhas
            :series="linha.series"
            :labels="linha.labels"
            :altura="180"
          />
        </section>
      </div>
    </div>
  </section>
</template>

<style scoped>
.aq-bloco-titulo {
  display: flex;
  align-items: center;
  gap: 8px;
  margin: 0 0 12px;
}
.cv-page.p3 .p3-vidro.aq-bloco-tabela {
  padding: 6px;
  align-self: start;
}
.aq-chip {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  max-width: 100%;
  padding: 3px 10px;
  border-radius: 9999px;
  font-size: 0.72rem;
  font-weight: 700;
  overflow-wrap: anywhere;
  color: #1d4ed8;
  background: rgb(37 99 235 / 0.1);
  border: 1px solid rgb(37 99 235 / 0.25);
}
button.aq-chip {
  cursor: pointer;
}
.aq-chip-quieto {
  color: var(--p3-tinta-2);
  background: transparent;
  border-color: rgb(var(--p3-azul-rgb) / 0.16);
}
:global(.dark .aq-chip:not(.aq-chip-quieto)) {
  color: #bfdbfe;
  background: rgba(96, 165, 250, 0.14);
}
</style>
