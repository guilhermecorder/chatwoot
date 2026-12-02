<script setup>
// 🧭 item 448 → 451 — FUNIL POR FONTE (sanfona própria).
// 🧭 item 451 (02/12), ele: barra horizontal "eu odeio… só ocupa espaço";
// no lugar, "gráfico com vários indicadores em que eu escolho qual ver";
// barra vertical pode entrar como contraponto. Então: UM gráfico com chips
// para ESCOLHER o indicador (as 9 etapas da jornada + o que aconteceu no
// período) e comparar as fontes:
//   • colunas VERTICAIS arredondadas, uma por fonte, com o número em cima
//     (altura contra a maior fonte);
//   • embaixo, um anel por fonte com a CONVERSÃO daquela etapa ("44% das
//     avaliações"); etapa sem conversão (ex.: Novos contatos) mostra a parte
//     da fonte no total.
// Dados: funilComparado / indicadoresFunil (helper).
import { ref, computed } from 'vue';
import P3Anel from 'dashboard/components-next/cevico/painel3/P3Anel.vue';
import AqSecao from './AqSecao.vue';
import { clarear } from 'dashboard/helper/cevicoPainel3Funil';
import {
  ETAPA_CHAVE,
  GRUPOS,
  funilComparado,
  indicadoresFunil,
} from 'dashboard/helper/cevicoAquisicao';

const props = defineProps({
  board: { type: Object, default: null },
  // só as fontes que aparecem: [{ key, label, cor, icone }]
  fontes: { type: Array, default: () => [] },
});

const escolhido = ref(ETAPA_CHAVE);
const indicadores = computed(() => indicadoresFunil(props.board));
const grupos = computed(() =>
  [
    ...GRUPOS,
    { key: 'atividade', label: 'No período', icone: 'i-lucide-activity' },
  ]
    .map(g => ({
      ...g,
      itens: indicadores.value.filter(i => i.grupo === g.key),
    }))
    .filter(g => g.itens.length)
);
const f = computed(() =>
  funilComparado(props.board, props.fontes, escolhido.value)
);
const fundo = cor => `linear-gradient(180deg, ${clarear(cor, 0.45)}, ${cor})`;
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <AqSecao
    id="funil"
    titulo="Funil por fonte"
    subtitulo="Escolha a etapa e compare as fontes."
    icone="i-lucide-chart-column"
  >
    <div class="aq-fn-chips">
      <div
        v-for="g in grupos"
        :key="g.key"
        class="aq-fn-chips-grupo"
        role="group"
        :aria-label="g.label"
      >
        <span class="aq-fn-chips-t">
          <span :class="g.icone" aria-hidden="true" />
          {{ g.label }}
        </span>
        <span class="aq-fn-chips-lista">
          <button
            v-for="i in g.itens"
            :key="i.key"
            type="button"
            class="aq-chip"
            :aria-pressed="f?.indicador.key === i.key"
            @click="escolhido = i.key"
          >
            <span :class="i.icone" aria-hidden="true" />
            {{ i.label }}
          </button>
        </span>
      </div>
    </div>

    <section
      v-if="f"
      class="p3-vidro aq-fn-cartao"
      :aria-label="`${f.indicador.label} por fonte`"
    >
      <header class="aq-fn-cab">
        <h3 class="aq-fn-titulo">
          <span :class="f.indicador.icone" aria-hidden="true" />
          {{ f.indicador.label }}
        </h3>
        <p class="aq-fn-total">
          Total <b>{{ f.totalTexto }}</b>
          <template v-if="f.taxaTotal">
            · <b>{{ f.taxaTotal.texto }}</b> {{ f.taxaTotal.frase }}
          </template>
        </p>
      </header>

      <p v-if="!fontes.length" class="aq-mudo m-0">Nenhuma fonte escolhida.</p>
      <template v-else>
        <!-- colunas verticais por fonte -->
        <ol class="aq-fn-colunas" :aria-label="f.indicador.label">
          <li
            v-for="c in f.colunas"
            :key="c.key"
            class="aq-fn-col"
            :style="{ '--aq-c': c.cor }"
          >
            <b class="aq-fn-col-num">{{ c.texto }}</b>
            <span class="aq-fn-col-trilho" aria-hidden="true">
              <span
                class="aq-fn-col-barra"
                :style="{ height: `${c.altura}%`, background: fundo(c.cor) }"
              />
            </span>
            <span class="aq-fn-col-nome">
              <span class="aq-bola aq-fn-bola" aria-hidden="true">
                <span :class="c.icone" />
              </span>
              <span class="aq-fn-col-rot">{{ c.label }}</span>
            </span>
          </li>
        </ol>

        <!-- a conversão daquela etapa, por fonte -->
        <div class="aq-fn-aneis-cab">
          <span class="aq-rot">
            <span class="i-lucide-gauge" aria-hidden="true" />
            {{ f.conversao ? 'Conversão' : 'Parte no total' }}:
            {{ f.legenda }}
          </span>
        </div>
        <ul class="aq-fn-aneis">
          <li
            v-for="c in f.colunas"
            :key="c.key"
            class="aq-fn-anel"
            :style="{ '--aq-c': c.cor }"
          >
            <P3Anel
              :pct="c.pct"
              :tamanho="84"
              :espessura="9"
              :descricao="`${c.label}, ${f.legenda}`"
            />
            <span class="aq-fn-anel-nome">
              <span class="aq-bola aq-fn-bola" aria-hidden="true">
                <span :class="c.icone" />
              </span>
              {{ c.label }}
            </span>
          </li>
        </ul>
      </template>
    </section>
  </AqSecao>
</template>

<style scoped>
.aq-fn-chips {
  display: flex;
  flex-wrap: wrap;
  gap: 14px 24px;
  margin-bottom: 20px;
}
.aq-fn-chips-grupo {
  display: flex;
  flex-direction: column;
  gap: 8px;
  min-width: 0;
}
.aq-fn-chips-t {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  font-size: 0.72rem;
  font-weight: 800;
  letter-spacing: 0.04em;
  text-transform: uppercase;
  color: var(--p3-tinta-2);
}
.aq-fn-chips-lista {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
}
.cv-page.p3 .p3-vidro.aq-fn-cartao {
  display: flex;
  flex-direction: column;
  gap: 20px;
  min-width: 0;
  padding: 22px;
  border-radius: 26px;
}
@media (max-width: 479px) {
  .cv-page.p3 .p3-vidro.aq-fn-cartao {
    padding: 16px 12px;
  }
}
.aq-fn-cab {
  display: flex;
  flex-wrap: wrap;
  align-items: baseline;
  justify-content: space-between;
  gap: 6px 16px;
}
.aq-fn-titulo {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  margin: 0;
  font-size: 1.1rem;
  font-weight: 800;
  color: var(--p3-tinta);
}
.aq-fn-total {
  margin: 0;
  font-size: 0.84rem;
  font-weight: 600;
  color: var(--p3-tinta-2);
}
.aq-fn-total b {
  font-weight: 800;
  font-variant-numeric: tabular-nums;
  color: var(--p3-tinta);
}

/* colunas verticais arredondadas */
.aq-fn-colunas {
  display: grid;
  grid-auto-flow: column;
  grid-auto-columns: minmax(0, 1fr);
  gap: clamp(6px, 2vw, 24px);
  margin: 0;
  padding: 0 4px;
  list-style: none;
}
.aq-fn-col {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 8px;
  min-width: 0;
}
.aq-fn-col-num {
  font-size: clamp(0.9rem, 0.75rem + 0.6vw, 1.2rem);
  font-weight: 800;
  font-variant-numeric: tabular-nums;
  white-space: nowrap;
  color: var(--p3-tinta);
}
.aq-fn-col-trilho {
  display: flex;
  align-items: flex-end;
  justify-content: center;
  width: 100%;
  max-width: 72px;
  height: 200px;
  border-radius: 16px;
  background: rgb(var(--p3-azul-rgb) / 0.05);
}
.aq-fn-col-barra {
  display: block;
  width: 100%;
  border-radius: 14px;
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.45);
  transition: height 0.4s ease;
}
.aq-fn-col-nome,
.aq-fn-anel-nome {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 4px;
  min-width: 0;
  font-size: 0.72rem;
  font-weight: 700;
  line-height: 1.2;
  text-align: center;
  color: var(--p3-tinta-2);
}
.aq-fn-col-rot {
  display: -webkit-box;
  overflow: hidden;
  overflow-wrap: anywhere;
  -webkit-line-clamp: 2;
  -webkit-box-orient: vertical;
}
.aq-fn-bola {
  width: 22px;
  height: 22px;
}
.aq-fn-aneis-cab {
  padding-top: 16px;
  border-top: 1px dashed rgb(var(--p3-azul-rgb) / 0.22);
}
.aq-fn-aneis {
  display: grid;
  gap: 16px;
  margin: 0;
  padding: 0;
  list-style: none;
  grid-template-columns: repeat(auto-fill, minmax(96px, 1fr));
}
.aq-fn-anel {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 8px;
  min-width: 0;
}
@media (max-width: 479px) {
  .aq-fn-col-trilho {
    height: 160px;
  }
  .aq-fn-col-rot {
    font-size: 0.64rem;
  }
}
:global(.dark .aq-fn-chips-t),
:global(.dark .aq-fn-total),
:global(.dark .aq-fn-col-nome),
:global(.dark .aq-fn-anel-nome) {
  color: #cbd5e1;
}
:global(.dark .aq-fn-col-trilho) {
  background: rgba(255, 255, 255, 0.05);
}
:global(.dark .aq-fn-aneis-cab) {
  border-top-color: rgba(255, 255, 255, 0.16);
}
@media (prefers-reduced-motion: reduce) {
  .aq-fn-col-barra {
    transition: none;
  }
}
</style>
