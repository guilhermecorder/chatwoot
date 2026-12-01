<script setup>
// 🧭 item 446 → 448 — CAMPANHAS de uma fonte (sanfona do Detalhe por fonte).
// Retorno dele (01/12): a tabela larga, com rolagem de lado e nome cortado,
// virou CARTÕES em ranking. Cada cartão: posição, nome (até 2 linhas, o
// inteiro no title), objetivo, AGENDAMENTOS grande (a conversão principal,
// ~R$ 150 cada) com a barra contra a campanha que mais agendou, e os outros
// números só quando têm valor (investido, custo por agendamento, leads, CPL,
// CTR, comparecimento, cirurgias, retorno). A pílula na faixa ordena.
// Campanha sem verba e sem resultado fica escondida ("Mostrar sem
// resultado"). Embaixo, a linha investido × agendamentos (só se der para
// desenhar); tocar num cartão mostra a linha só dele.
// No orgânico e em "Outros" as campanhas são as ORIGENS, sem R$.
import { ref, computed, watch } from 'vue';
import AqSecao from './AqSecao.vue';
import AqLinhas from './AqLinhas.vue';
import {
  CAMPOS_CAMPANHA,
  COR_AGENDAMENTO,
  CRITERIOS_CAMPANHA,
  cartoesDaLista,
  criteriosUteis,
  formatarDinheiro,
  formatarNumero,
  serieDesenhavel,
  serieSomada,
  temDinheiro,
} from 'dashboard/helper/cevicoAquisicao';

const props = defineProps({
  campanhas: { type: Array, default: () => [] },
  // { key, label, cor, icone }
  fonte: { type: Object, required: true },
  // sem R$ (orgânico/outros): as campanhas são as origens
  origens: { type: Boolean, default: false },
});

const LIMITE = 6;
const criterio = ref(CRITERIOS_CAMPANHA[0].key);
const mostrarTudo = ref(false);
const verTodas = ref(false);
const escolhida = ref(null);
watch(
  () => props.campanhas,
  () => {
    escolhida.value = null;
    verTodas.value = false;
    mostrarTudo.value = false;
  }
);

const criterios = computed(() =>
  criteriosUteis(CRITERIOS_CAMPANHA, props.campanhas)
);
// o critério escolhido pode não existir nesta fonte (ex.: sem R$): o 1º vale
const criterioOk = computed(() =>
  criterios.value.some(c => c.key === criterio.value)
    ? criterio.value
    : criterios.value[0].key
);
const lista = computed(() =>
  cartoesDaLista(props.campanhas, {
    criterio: criterioOk.value,
    criterios: CRITERIOS_CAMPANHA,
    campos: CAMPOS_CAMPANHA,
    mostrarTudo: mostrarTudo.value,
  })
);
const visiveis = computed(() =>
  verTodas.value ? lista.value.cartoes : lista.value.cartoes.slice(0, LIMITE)
);
const resto = computed(() => lista.value.cartoes.length - LIMITE);

// ── a linha investido (ou leads) × agendamentos ──
const comDinheiro = computed(() => temDinheiro(props.campanhas));
const serieDe = listas => {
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
};
const linhaTodas = computed(() => serieDe(props.campanhas.map(c => c.serie)));
const temGrafico = computed(() =>
  linhaTodas.value.series.some(s => serieDesenhavel(s.values))
);
const alvo = computed(
  () => lista.value.cartoes.find(c => c.key === escolhida.value) || null
);
const linha = computed(() =>
  alvo.value ? serieDe([alvo.value.item.serie]) : linhaTodas.value
);
const escolher = k => {
  if (!temGrafico.value) return;
  escolhida.value = escolhida.value === k ? null : k;
};
const plural = n => (n === 1 ? 'agendamento' : 'agendamentos');
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <AqSecao
    id="campanhas"
    :nivel="3"
    :titulo="origens ? 'Origens' : 'Campanhas'"
    :subtitulo="
      origens ? 'De onde vieram as pessoas.' : 'Quem trouxe mais agendamentos.'
    "
    :icone="origens ? 'i-lucide-route' : 'i-lucide-layers'"
  >
    <template v-if="criterios.length > 1" #acoes>
      <div class="p3-seg aq-seg-mini" role="group" aria-label="Ordenar por">
        <button
          v-for="c in criterios"
          :key="c.key"
          type="button"
          class="p3-seg-item"
          :aria-pressed="criterioOk === c.key"
          @click="criterio = c.key"
        >
          {{ c.label }}
        </button>
      </div>
    </template>

    <p v-if="!lista.cartoes.length" class="aq-vazio">
      <span class="i-lucide-inbox" aria-hidden="true" />
      Nada desta fonte no período.
    </p>
    <ol v-else class="aq-itens" :style="{ '--aq-c': fonte.cor }">
      <li v-for="c in visiveis" :key="c.key">
        <component
          :is="temGrafico ? 'button' : 'div'"
          :type="temGrafico ? 'button' : undefined"
          class="aq-it"
          :class="{ 'aq-it-on': escolhida === c.key }"
          :aria-pressed="temGrafico ? escolhida === c.key : undefined"
          @click="escolher(c.key)"
        >
          <span class="aq-it-topo">
            <span class="aq-it-pos" :class="{ 'aq-it-pos-1': c.posicao === 1 }">
              {{ c.posicao }}
            </span>
            <span class="aq-it-nome" :title="c.nome">{{ c.nome }}</span>
          </span>
          <span v-if="c.item.objetivo" class="aq-it-obj">
            <span class="i-lucide-flag" aria-hidden="true" />
            {{ c.item.objetivo }}
          </span>
          <span class="aq-it-ag">
            <b>{{ formatarNumero(c.agendaram) }}</b>
            <small>{{ plural(c.agendaram) }}</small>
          </span>
          <span class="aq-it-trilho" aria-hidden="true">
            <span :style="{ width: `${c.barra}%` }" />
          </span>
          <span v-if="c.metricas.length" class="aq-it-nums">
            <span
              v-for="m in c.metricas"
              :key="m.key"
              class="aq-it-num"
              :class="{ 'aq-it-num-chave': m.chave, 'aq-it-num-foco': m.foco }"
            >
              <small>{{ m.label }}</small>
              <b>{{ m.texto }}</b>
            </span>
          </span>
        </component>
      </li>
    </ol>

    <div
      v-if="resto > 0 || lista.escondidos"
      class="flex flex-wrap items-center gap-2 mt-3"
    >
      <button
        v-if="resto > 0"
        type="button"
        class="p3-botao"
        :aria-expanded="verTodas"
        @click="verTodas = !verTodas"
      >
        <span
          :class="verTodas ? 'i-lucide-chevron-up' : 'i-lucide-chevron-down'"
          aria-hidden="true"
        />
        {{ verTodas ? 'Ver menos' : `Ver todas (+${resto})` }}
      </button>
      <button
        v-if="lista.escondidos"
        type="button"
        class="p3-botao"
        :aria-pressed="mostrarTudo"
        @click="mostrarTudo = !mostrarTudo"
      >
        <span
          :class="mostrarTudo ? 'i-lucide-eye-off' : 'i-lucide-eye'"
          aria-hidden="true"
        />
        {{
          mostrarTudo
            ? 'Esconder sem resultado'
            : `Mostrar sem resultado (${lista.escondidos})`
        }}
      </button>
    </div>

    <section
      v-if="temGrafico"
      class="p3-vidro aq-it-grafico"
      aria-label="Linha do período"
    >
      <div class="flex flex-wrap items-center justify-between gap-2">
        <h4 class="aq-gr-h4">
          <span class="i-lucide-chart-line" aria-hidden="true" />
          {{ comDinheiro ? 'Investido' : 'Leads' }} × agendamentos
        </h4>
        <button
          v-if="alvo"
          type="button"
          class="aq-chip"
          aria-pressed="true"
          :title="`${alvo.nome} — tocar volta para todas`"
          @click="escolhida = null"
        >
          <span class="aq-chip-texto">{{ alvo.nome }}</span>
          <span class="i-lucide-x aq-chip-estado" aria-hidden="true" />
        </button>
        <span v-else class="aq-mudo">Todas · toque num cartão</span>
      </div>
      <AqLinhas
        :series="linha.series"
        :labels="linha.labels"
        :altura="190"
        vazio="Poucos dias com dados para desenhar."
      />
    </section>
  </AqSecao>
</template>

<style scoped>
.cv-page.p3 .p3-vidro.aq-it-grafico {
  display: flex;
  flex-direction: column;
  gap: 12px;
  margin-top: 16px;
  padding: 18px;
  border-radius: 24px;
}
.aq-gr-h4 {
  display: flex;
  align-items: center;
  gap: 8px;
  margin: 0;
  font-size: 0.92rem;
  font-weight: 800;
  color: var(--p3-tinta);
}
</style>
