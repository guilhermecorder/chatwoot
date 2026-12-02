<script setup>
// 🧭 item 446 → 448 → 451 — CAMPANHAS de uma fonte (ambiente do Detalhe).
// Retorno dele (01/12): a tabela larga virou CARTÕES em ranking.
// 🧭 item 451 (02/12): "mais espaçamento, respiro", "o número dentro do
// quadradinho precisa de margem", barra horizontal "eu odeio". Então cada
// cartão: posição no ranking, nome (até 2 linhas, o inteiro no title),
// objetivo, AGENDAMENTOS grande com o ANEL da parte da campanha nos
// agendamentos da fonte e a MINI-LINHA dela no período (sem barra), e os
// quadradinhos com folga de verdade: investido, custo por agendamento,
// "% de agendamento" (a cada 100 leads), leads, custo por lead, CTR,
// consultas, cirurgias, retorno (só os que têm valor). A pílula ordena.
// Mostra 6 e "Ver todas"; sem verba e sem resultado fica escondida.
// Embaixo, Investido × agendamentos com eixos (AqLinhas 'eixos'); tocar num
// cartão mostra a linha só dele. No orgânico e na "Sem origem" as
// campanhas são as ORIGENS, sem R$.
import { ref, computed, watch } from 'vue';
import AqSecao from './AqSecao.vue';
import AqLinhas from './AqLinhas.vue';
import {
  CAMPOS_CAMPANHA,
  COR_AGENDAMENTO,
  CRITERIOS_CAMPANHA,
  cartoesDaLista,
  criteriosUteis,
  dinheiroCurto,
  formatarDinheiro,
  formatarNumero,
  formatarTaxa,
  serieDesenhavel,
  serieSomada,
  temDinheiro,
} from 'dashboard/helper/cevicoAquisicao';

const props = defineProps({
  campanhas: { type: Array, default: () => [] },
  // { key, label, cor, icone }
  fonte: { type: Object, required: true },
  // sem R$ (orgânico/sem origem): as campanhas são as origens
  origens: { type: Boolean, default: false },
});

const LIMITE = 6;
// 454 (02/12): nome da linha de quem veio sem clique gravado (servidor)
const SEM_CLIQUE = '(sem clique gravado)';
const criterio = ref(CRITERIOS_CAMPANHA[0].key);
const mostrarTudo = ref(false);
const quantas = ref(LIMITE);
const escolhida = ref(null);
watch(
  () => props.campanhas,
  () => {
    escolhida.value = null;
    quantas.value = LIMITE;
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
const visiveis = computed(() => lista.value.cartoes.slice(0, quantas.value));
const resto = computed(() => lista.value.cartoes.length - quantas.value);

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
        formatEixo: dinheiroCurto,
        eixo: 'esq',
      }
    : {
        key: 'leads',
        label: 'Leads',
        values: s.leads,
        cor: props.fonte.cor,
        format: formatarNumero,
        eixo: 'esq',
        inteiro: true,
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
        eixo: 'dir',
        inteiro: true,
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
const miniSerie = c => [
  {
    key: 'agendaram',
    label: 'Agendamentos',
    values: c.linha,
    cor: COR_AGENDAMENTO,
  },
];
// 🧭 item 457 (02/12): o cartão no molde do Meu Painel 3 — 4 quadros
// (agendamentos com a parte na fonte e a linha, leads, investido ou
// consultas, consultas ou fecharam) e o cartão azul com o número que decide
// (custo por agendamento; sem R$, o % de agendamento) e as outras contas.
const QUADROS_COM_RS = ['leads', 'investimento', 'compareceram'];
const QUADROS_SEM_RS = ['leads', 'compareceram', 'fecharam'];
const metrica = (c, k) => c.metricas.find(m => m.key === k) || null;
const quadrosDe = c => {
  const chaves = metrica(c, 'investimento') ? QUADROS_COM_RS : QUADROS_SEM_RS;
  return [
    {
      key: 'agendaram',
      label: c.agendaram === 1 ? 'Agendamento' : 'Agendamentos',
      texto: formatarNumero(c.agendaram),
      pilula:
        c.participacao === null
          ? ''
          : `${formatarTaxa(c.participacao)} da fonte`,
      linha: !!c.linha,
      foco: criterioOk.value === 'agendaram',
    },
    ...chaves.map(k => {
      const m = metrica(c, k);
      const rotulo = CAMPOS_CAMPANHA.find(x => x.key === k)?.label || k;
      return {
        key: k,
        label: rotulo,
        texto: m ? m.texto : '—',
        foco: !!m?.foco,
      };
    }),
  ];
};
const destaqueDe = c => {
  const usados = new Set(['agendaram', ...quadrosDe(c).map(q => q.key)]);
  const principal =
    metrica(c, 'custo_agendamento') || metrica(c, 'taxa_agendamento');
  if (!principal) return null;
  return {
    label:
      principal.label === 'Custo por agend.'
        ? 'Custo por agendamento'
        : principal.label,
    texto: principal.texto,
    passos: c.metricas.filter(
      m => m.key !== principal.key && !usados.has(m.key)
    ),
  };
};
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <AqSecao
    id="campanhas"
    :nivel="3"
    :cor="fonte.cor"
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
          <!-- 454: a linha de quem veio da fonte sem clique gravado -->
          <span v-else-if="c.nome === SEM_CLIQUE" class="aq-it-obj">
            <span class="i-lucide-info" aria-hidden="true" />
            sem clique: não dá para saber a campanha
          </span>
          <!-- item 457: 4 quadros + o cartão azul (molde do Meu Painel 3) -->
          <span class="aq-cp-corpo">
            <span class="aq-cp-quatro">
              <span
                v-for="(q, i) in quadrosDe(c)"
                :key="q.key"
                class="aq-cp-q"
                :class="{ 'aq-cp-q-foco': q.foco }"
              >
                <span class="aq-cp-q-topo">
                  <span class="p3-etapa-n">{{ i + 1 }}</span>
                  <span v-if="q.pilula" class="p3-taxa">{{ q.pilula }}</span>
                </span>
                <small class="aq-cp-q-rot">{{ q.label }}</small>
                <b class="aq-cp-q-num">{{ q.texto }}</b>
                <span v-if="q.linha" class="aq-cp-mini" aria-hidden="true">
                  <AqLinhas
                    :series="miniSerie(c)"
                    :labels="[]"
                    :altura="30"
                    compacto
                  />
                </span>
              </span>
            </span>
            <span v-if="destaqueDe(c)" class="p3-conv aq-cp-conv">
              <span class="aq-cp-conv-rot">{{ destaqueDe(c).label }}</span>
              <b class="aq-cp-conv-num">{{ destaqueDe(c).texto }}</b>
              <span
                v-for="m in destaqueDe(c).passos"
                :key="m.key"
                class="p3-conv-linha"
              >
                <span>{{ m.label }}</span>
                <strong>{{ m.texto }}</strong>
              </span>
            </span>
          </span>
        </component>
      </li>
    </ol>

    <div
      v-if="resto > 0 || quantas > LIMITE || lista.escondidos"
      class="flex flex-wrap items-center gap-2 mt-4"
    >
      <button
        v-if="resto > 0"
        type="button"
        class="p3-botao"
        @click="quantas += LIMITE"
      >
        <span class="i-lucide-chevron-down" aria-hidden="true" />
        Ver mais ({{ resto }})
      </button>
      <button
        v-if="quantas > LIMITE"
        type="button"
        class="p3-botao"
        @click="quantas = LIMITE"
      >
        <span class="i-lucide-chevron-up" aria-hidden="true" />
        Ver menos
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
          :title="`${alvo.nome}: tocar volta para todas`"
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
        escala="eixos"
        :altura="260"
        vazio="Poucos dias com dados para desenhar."
      />
    </section>
  </AqSecao>
</template>

<style scoped>
.aq-cp-corpo {
  display: flex;
  flex-direction: column;
  gap: 12px;
  min-width: 0;
}
.aq-cp-quatro {
  display: grid;
  gap: 10px;
  grid-template-columns: repeat(2, minmax(0, 1fr));
}
.aq-cp-q {
  display: flex;
  flex-direction: column;
  gap: 6px;
  min-width: 0;
  padding: 12px 14px;
  border-radius: 18px;
  text-align: left;
  background: rgba(255, 255, 255, 0.85);
  border: 1px solid rgb(var(--p3-azul-rgb) / 0.14);
  box-shadow: inset 0 1px 0 #fff;
}
.aq-cp-q-foco {
  border-color: rgb(var(--p3-azul-rgb) / 0.5);
  box-shadow: 0 0 0 3px rgb(var(--p3-azul-rgb) / 0.1);
}
.aq-cp-q-topo {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 4px;
  min-width: 0;
}
.aq-cp-q-rot {
  font-size: 0.74rem;
  font-weight: 600;
  line-height: 1.25;
  color: var(--p3-tinta-2);
}
.aq-cp-q-num {
  font-size: clamp(1.1rem, 0.9rem + 0.8vw, 1.6rem);
  font-weight: 800;
  line-height: 1;
  letter-spacing: -0.025em;
  white-space: nowrap;
  font-variant-numeric: tabular-nums;
  color: var(--p3-tinta);
}
.aq-cp-mini {
  display: block;
  min-width: 0;
  overflow: hidden;
}
/* o cartão azul: o número que decide e as outras contas embaixo */
.cv-page.p3 .p3-conv.aq-cp-conv {
  gap: 8px;
  padding: 16px 18px;
  border-radius: 20px;
}
.aq-cp-conv-rot {
  font-size: 0.76rem;
  font-weight: 600;
  color: rgba(255, 255, 255, 0.82);
}
.aq-cp-conv-num {
  font-size: clamp(1.6rem, 1.3rem + 1vw, 2.2rem);
  font-weight: 800;
  line-height: 1;
  letter-spacing: -0.03em;
  font-variant-numeric: tabular-nums;
  white-space: nowrap;
}
.cv-page.p3 .aq-cp-conv .p3-conv-linha {
  padding-top: 8px;
}
:global(.dark .aq-cp-q) {
  background: rgba(255, 255, 255, 0.04);
  border-color: rgba(255, 255, 255, 0.12);
  box-shadow: none;
}
.cv-page.p3 .p3-vidro.aq-it-grafico {
  display: flex;
  flex-direction: column;
  gap: 14px;
  margin-top: 24px;
  padding: 20px;
  border-radius: 24px;
}
@media (max-width: 479px) {
  .cv-page.p3 .p3-vidro.aq-it-grafico {
    padding: 14px 10px;
  }
}
.aq-gr-h4 {
  display: flex;
  align-items: center;
  gap: 8px;
  margin: 0;
  font-size: 0.95rem;
  font-weight: 800;
  color: var(--p3-tinta);
}
</style>
