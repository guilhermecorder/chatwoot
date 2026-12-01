<script setup>
// 🧊 item 438 — MACROINDICADORES do Meu Painel 3: o resumo para bater o olho.
// 📊 retorno dele de 30/11 ("você colocou só texto e não colocou os
// dashboards que eu pedi… pequenos gráficos, dashboards, gráfico de linha,
// coisa para ter noção mesmo"): cada cartão virou um pequeno painel, com o
// mínimo de palavras, em três zonas (empilham na tela estreita):
//   1. a taxa grande num ANEL (ou "Sem base");
//   2. barras agora × antes por etapa e, embaixo, a LINHA da etapa final;
//   3. o dinheiro em gráfico: "Quanto gastamos" = rosca por fonte com o total
//      no miolo; "Quanto custou cada" = barras curtas com o valor na ponta.
// Quem não vê dinheiro (ou o Financeiro não respondeu) não vê a zona 3: as
// outras duas ocupam a largura, sem cadeado nem aviso. Embaixo, a satisfação
// do pós-operatório.
// 💎 item 442: barras em gradiente, donut com gradiente e vidro (P3Donut).
// A zona 3 é o ÚNICO lugar do Painel 3 com valor em R$ (GET
// crm/acquisition_cost): só aparece com o nó `cifrao` (podeVerDinheiro). Estilo em _cevico-painel3-graficos.scss (p3g-*).
// 🧱 item 442 (30/11 noite, ele: "ou a gente enquadra melhor, ou adiciona um
// pouco mais de informação"): a coluna do dinheiro terminava cedo e sobrava
// um buraco. Ganhou um SEGUNDO cartão com o que o Financeiro já manda:
//   • Do contato à consulta: "Custo por lead" Google × Meta, com a média;
//   • Da consulta à cirurgia: "Investido × faturado" e o retorno (3,2×).
// O anel fica no meio da altura do bloco e as linhas usam o eixo com 50% de
// folga acima do maior número.
import { computed } from 'vue';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import CompareLine from 'dashboard/components-next/cevico/CompareLine.vue';
import HBars from 'dashboard/components-next/cevico/HBars.vue';
import {
  montarMacro,
  custosGasto,
  custosPorEtapa,
  formatarDinheiro,
  barrasAgoraAntes,
  fatiasGasto,
  barrasCusto,
  custoPorLeadCanal,
  retornoDoGasto,
  formatarVezes,
  semNumeros,
  GRADIENTE_BARRA,
} from 'dashboard/helper/cevicoPainel3Funil';
import P3Anel from './P3Anel.vue';
import P3Donut from './P3Donut.vue';
import P3Satisfacao from './P3Satisfacao.vue';

const props = defineProps({
  journey: { type: Object, default: null },
  // GET crm/acquisition_cost (null = sem permissão, falhou ou carregando)
  custo: { type: Object, default: null },
  custoCarregando: { type: Boolean, default: false },
  podeVerDinheiro: { type: Boolean, default: false },
  // a chavinha de fonte está na CEVICO (o gasto é da CEVICO)
  fonteCevico: { type: Boolean, default: true },
  satisfacao: { type: Object, default: null },
  satisfacaoCarregando: { type: Boolean, default: false },
});

const TITULO_CUSTOS = {
  gasto: 'Quanto gastamos',
  porEtapa: 'Quanto custou cada',
};
const SERIES_DUO = [
  { label: 'Agora', color: GRADIENTE_BARRA.azul },
  { label: 'Antes', color: GRADIENTE_BARRA.cinza },
];
const dinheiro = v => formatarDinheiro(v);
const SERIE_CUSTO = [
  { label: 'Custo', color: GRADIENTE_BARRA.azul, format: dinheiro },
];
const SERIE_VALOR = [
  { label: 'Valor', color: GRADIENTE_BARRA.azul, format: dinheiro },
];

const referenciaLead = media =>
  media === null
    ? null
    : { value: media, label: 'média', color: 'var(--p3-tinta, #0f172a)' };

const linhas = computed(() =>
  montarMacro(props.journey).map(m => {
    const custos =
      m.custos === 'gasto'
        ? custosGasto(props.custo)
        : custosPorEtapa(props.custo, props.journey, {
            fonteCevico: props.fonteCevico,
          });
    return {
      ...m,
      barras: barrasAgoraAntes(m.linhas),
      linhaVazia: !m.final || semNumeros(m.final.serie, m.final.serieAnterior),
      custosDados: custos,
      custosTitulo: TITULO_CUSTOS[m.custos],
      fatias: m.custos === 'gasto' ? fatiasGasto(custos) : [],
      barrasCusto: m.custos === 'porEtapa' ? barrasCusto(custos) : [],
      // o segundo cartão da coluna do dinheiro
      porLead: m.custos === 'gasto' ? custoPorLeadCanal(props.custo) : null,
      retorno: m.custos === 'porEtapa' ? retornoDoGasto(props.custo) : null,
      // a zona aparece carregando ou com dados; falhou = some
      comCustos: props.podeVerDinheiro && (props.custoCarregando || !!custos),
    };
  })
);
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <div class="p3n-macro p3g-macro">
    <h2 class="p3-titulo p3n-macro-titulo">
      Macroindicadores
      <span class="p3-l2">O resumo para bater o olho.</span>
    </h2>

    <section
      v-for="m in linhas"
      :key="m.key"
      class="p3-vidro p3-vidro-pad"
      :aria-labelledby="`p3n-macro-${m.key}`"
    >
      <h3 :id="`p3n-macro-${m.key}`" class="p3-h3 p3n-macro-h">
        {{ m.titulo }}
      </h3>
      <div class="p3g-grade" :class="{ 'p3g-grade-custos': m.comCustos }">
        <!-- 1. a taxa grande, num anel -->
        <div class="p3g-zona p3g-zona-anel" :title="m.nota">
          <P3Anel
            :pct="m.principal.atual"
            :rotulo="m.principal.frase"
            :variacao="m.principal.variacao"
            vazio="Sem base ainda"
            :tamanho="136"
            :espessura="13"
          />
        </div>

        <!-- 2. agora × antes por etapa + a linha da etapa final -->
        <div class="p3g-zona">
          <HBars
            :rows="m.barras"
            :series="SERIES_DUO"
            :label-width="7"
            :highlight-max="false"
          />
          <div class="p3g-linha">
            <h4 class="p3-rotulo p3g-h4">
              {{ m.final ? m.final.rotulo : 'Evolução' }} no período
            </h4>
            <div v-if="m.linhaVazia" class="p3g-vazio p3g-vazio-p">
              <span class="p3g-vazio-linha" aria-hidden="true" />
              <span class="p3g-vazio-texto">Sem base ainda</span>
            </div>
            <CompareLine
              v-else
              :values="m.final.serie"
              :prev-values="m.final.serieAnterior"
              :labels="journey?.rotulos || []"
              :prev-labels="journey?.rotulos_anterior || []"
              :weekends="journey?.fins_de_semana || []"
              :partial="!!journey?.parcial"
              current-label="agora"
              previous-label="antes"
              base-note=""
              :axis-headroom="1.5"
              :height="120"
              color="#2563eb"
            />
          </div>
        </div>

        <!-- 3. o dinheiro (só para quem vê dinheiro) -->
        <div v-if="m.comCustos" class="p3g-zona p3g-zona-custos">
          <h4 class="p3-rotulo p3g-h4">{{ m.custosTitulo }}</h4>
          <template v-if="m.custosDados">
            <div v-if="m.custos === 'gasto'" class="p3g-gasto">
              <P3Donut
                :slices="m.fatias"
                :size="140"
                :thickness="16"
                :format="dinheiro"
                unit="no período"
                empty-text="Sem gasto no período"
              />
            </div>
            <template v-else>
              <p class="p3g-soma" :title="m.custosDados.soma.titulo">
                <span>Investido</span>
                <b>{{ dinheiro(m.custosDados.soma.valor) }}</b>
              </p>
              <HBars
                :rows="m.barrasCusto"
                :series="SERIE_CUSTO"
                :format="dinheiro"
                :label-width="8"
                :highlight-max="false"
              />
            </template>

            <!-- o segundo cartão: mais um número para comparar -->
            <div v-if="m.porLead" class="p3g-extra">
              <h4 class="p3-rotulo p3g-h4">Custo por lead</h4>
              <HBars
                :rows="m.porLead.linhas"
                :series="SERIE_CUSTO"
                :format="dinheiro"
                :label-width="5"
                :highlight-max="false"
                :reference="referenciaLead(m.porLead.media)"
              />
            </div>
            <div v-if="m.retorno" class="p3g-extra">
              <h4 class="p3-rotulo p3g-h4">Investido × faturado</h4>
              <p
                class="p3g-soma"
                title="Receita das cirurgias do período ÷ gasto total (o retorno do Financeiro)."
              >
                <span>Retorno</span>
                <b>{{ formatarVezes(m.retorno.retorno) }}</b>
              </p>
              <HBars
                :rows="m.retorno.barras"
                :series="SERIE_VALOR"
                :format="dinheiro"
                :label-width="6"
                :highlight-max="false"
              />
            </div>
          </template>
          <div v-else class="p3g-esqueleto">
            <SkeletonPiece variant="block" class="p3g-esqueleto-roda" />
            <SkeletonPiece v-for="i in 3" :key="i" variant="line" :order="i" />
          </div>
        </div>
      </div>
    </section>

    <P3Satisfacao :dados="satisfacao" :carregando="satisfacaoCarregando" />
  </div>
</template>

<style scoped>
.p3n-macro {
  display: flex;
  flex-direction: column;
  gap: 20px;
}
.p3-raiz .p3-titulo.p3n-macro-titulo {
  margin: 0 0 4px;
  font-size: clamp(1.3rem, 1rem + 1vw, 1.9rem);
}
.p3n-macro-h {
  margin: 0 0 20px;
}
</style>
