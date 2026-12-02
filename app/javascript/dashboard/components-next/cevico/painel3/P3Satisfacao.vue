<script setup>
// 🧊 item 438 — SATISFAÇÃO NO PÓS-OPERATÓRIO (Meu Painel 3, macroindicadores).
// 📊 retorno dele de 30/11 ("você colocou só texto… eu quero realmente
// pequenos gráficos"): a % de satisfeitos num ANEL com o número de respostas
// no miolo, as cinco faixas de nota em barras (uma cor só: as faixas se
// distinguem pelo nome e pela posição, nada de régua do vermelho ao verde,
// o Dr. Henrique é daltônico), a nota média e o "desde o início" num anel
// pequeno. A linha da evolução aparece quando o servidor mandar a série
// (`serie`, `serie_anterior`, `rotulos`); hoje ele manda só os totais.
// Sem respostas no período: anel vazio + "Sem respostas no período".
// `dados` = GET crm/home/satisfaction (null = sem o endpoint ou falhou).
// 🔗 item 451 (02/12, ele: barra horizontal "eu odeio"; "subiu X%… isso não
// me interessa"): as faixas de nota viraram colunas em pé (P3Colunas) e o
// anel mostra só o "antes", sem seta.
import { computed } from 'vue';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import CompareLine from 'dashboard/components-next/cevico/CompareLine.vue';
import {
  barrasFaixas,
  formatarTaxa,
  semNumeros,
} from 'dashboard/helper/cevicoPainel3Funil';
import P3Anel from './P3Anel.vue';
import P3Colunas from './P3Colunas.vue';

const props = defineProps({
  dados: { type: Object, default: null },
  carregando: { type: Boolean, default: false },
});

const n = v => Number(v || 0).toLocaleString('pt-BR');
const nota = v =>
  v === null || v === undefined
    ? '—'
    : Number(v).toLocaleString('pt-BR', {
        minimumFractionDigits: 1,
        maximumFractionDigits: 1,
      });
const respostas = v => `${n(v)} ${Number(v) === 1 ? 'resposta' : 'respostas'}`;

const total = computed(() => Number(props.dados?.total) || 0);
const pct = computed(() => {
  const v = props.dados?.satisfacao_pct;
  return v === null || v === undefined ? null : Number(v);
});
const faixas = computed(() => barrasFaixas(props.dados?.faixas));
const SERIE_FAIXA = [{ label: 'Respostas' }];
const anterior = computed(() => {
  const a = props.dados?.anterior;
  return a && Number(a.total) > 0 ? a.satisfacao_pct : null;
});
const antes = computed(() =>
  anterior.value === null || anterior.value === undefined
    ? ''
    : formatarTaxa(anterior.value)
);
const geral = computed(() => {
  const g = props.dados?.geral;
  return g && Number(g.total) > 0 ? g : null;
});
// a linha só quando o servidor mandar a série por dia
const temLinha = computed(
  () =>
    Array.isArray(props.dados?.serie) &&
    props.dados.serie.length > 1 &&
    !semNumeros(props.dados.serie, props.dados.serie_anterior)
);
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <section
    class="p3-vidro p3-vidro-pad p3n-sat p3g-sat"
    aria-labelledby="p3n-sat-titulo"
    :aria-busy="carregando"
  >
    <h3 id="p3n-sat-titulo" class="p3-h3 p3n-sat-titulo">
      Satisfação no pós-operatório
    </h3>

    <div v-if="carregando && !dados" class="p3g-grade p3g-grade-custos">
      <SkeletonPiece variant="tile" />
      <SkeletonPiece variant="block" class="h-32" :order="1" />
      <SkeletonPiece variant="tile" :order="2" />
    </div>

    <div v-else-if="!total" class="p3g-sat-vazio">
      <P3Anel
        :pct="null"
        vazio="Sem respostas"
        rotulo="Sem respostas no período"
        :tamanho="136"
        :espessura="13"
      />
      <P3Anel
        v-if="geral"
        :pct="Number(geral.satisfacao_pct)"
        :sub="respostas(geral.total)"
        rotulo="Desde o início"
        :tamanho="96"
        :espessura="9"
      />
    </div>

    <div v-else class="p3g-grade p3g-grade-custos">
      <div
        class="p3g-zona p3g-zona-anel"
        title="Notas de 7 a 10 ÷ todas as respostas do período, pela data da resposta."
      >
        <P3Anel
          :pct="pct"
          :sub="respostas(total)"
          rotulo="ficaram satisfeitos"
          :antes="antes"
          :tamanho="136"
          :espessura="13"
        />
      </div>

      <div class="p3g-zona">
        <P3Colunas :rows="faixas" :series="SERIE_FAIXA" :height="120" />
        <div v-if="temLinha" class="p3g-linha">
          <h4 class="p3-rotulo p3g-h4">Respostas no período</h4>
          <CompareLine
            :values="dados.serie"
            :prev-values="dados.serie_anterior || null"
            :labels="dados.rotulos || []"
            :prev-labels="dados.rotulos_anterior || []"
            current-label="agora"
            previous-label="antes"
            base-note=""
            :axis-headroom="1.5"
            :height="120"
            color="#2563eb"
          />
        </div>
      </div>

      <div class="p3g-zona p3g-sat-lado">
        <p class="p3g-soma">
          <span>Nota média</span>
          <b>{{ nota(dados.media) }}</b>
        </p>
        <P3Anel
          v-if="geral"
          :pct="Number(geral.satisfacao_pct)"
          :sub="respostas(geral.total)"
          rotulo="Desde o início"
          :tamanho="96"
          :espessura="9"
        />
      </div>
    </div>
  </section>
</template>

<style scoped>
.p3n-sat-titulo {
  margin: 0 0 20px;
}
</style>
