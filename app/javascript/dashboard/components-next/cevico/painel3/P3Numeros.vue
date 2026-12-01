<script setup>
// 🧊 item 438 (30/11) — MEU PAINEL 3, a metade dos NÚMEROS: a jornada do
// paciente em três blocos ("três grandes telas para cobrir a jornada"),
// depois os macroindicadores e a satisfação do pós-operatório. Uma régua de
// período só manda em tudo ("podemos usar a última que a gente fez") e fica
// guardada no navegador.
// Busca: a jornada (sempre), os custos (só com o nó `cifrao`, item 442;
// 403 = sem custos, em silêncio), a satisfação e o número de mensagens do WhatsApp.
// Resposta de um pedido antigo (trocou o período no meio) é jogada fora.
// 🧭 item 446: e o "De onde vieram" de todas as gavetas (crm/acquisition/
// origin, mesmos parâmetros da jornada). Só na lente CEVICO (o endpoint conta
// só a CEVICO); falhou ou 403 = a seção some das gavetas, em silêncio.
import { ref, computed, watch } from 'vue';
import CrmAPI from 'dashboard/api/crm';
import PeriodRuler from 'dashboard/components-next/cevico/PeriodRuler.vue';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import {
  periodParams,
  periodPresetsWith,
  periodRangeFor,
} from 'dashboard/helper/cevicoPeriod';
import {
  compareParams,
  COMPARE_DEFAULT,
} from 'dashboard/helper/cevicoComparison';
import { BLOCOS_P3, montarBloco } from 'dashboard/helper/cevicoPainel3Funil';
import P3BlocoFunil from './P3BlocoFunil.vue';
import P3Macro from './P3Macro.vue';

const props = defineProps({
  // lente da fonte da chavinha do Meu Painel (cevico | oftalmofacil | all)
  source: { type: String, default: '' },
  podeVerDinheiro: { type: Boolean, default: false },
});

// ── o período: começa em 7 dias e lembra a última escolha ──
const PERIODO_STORE = 'cevico_p3_periodo';
const EXTRAS = ['last2'];
const lerPeriodo = () => {
  const padrao = { preset: 'last7', ...periodRangeFor('last7') };
  try {
    const salvo = JSON.parse(window.localStorage.getItem(PERIODO_STORE));
    if (salvo?.preset === 'custom' && salvo.from && salvo.to)
      return { preset: 'custom', from: salvo.from, to: salvo.to };
    if (periodPresetsWith(EXTRAS).some(p => p.key === salvo?.preset))
      return { preset: salvo.preset, ...periodRangeFor(salvo.preset) };
  } catch {
    // navegador sem armazenamento ou valor estragado: 7 dias
  }
  return padrao;
};
const periodo = ref(lerPeriodo());
watch(
  periodo,
  v => {
    try {
      window.localStorage.setItem(PERIODO_STORE, JSON.stringify(v));
    } catch {
      // sem armazenamento: vale só nesta visita
    }
  },
  { deep: true }
);

// ── os dados ──
const journey = ref(null);
const carregando = ref(true);
const erro = ref(false);
const custo = ref(null);
const custoCarregando = ref(false);
const satisfacao = ref(null);
const satisfacaoCarregando = ref(false);
const mensagensWa = ref(null);
const origem = ref(null);
const origemCarregando = ref(false);

let seq = 0;
const carregar = () => {
  seq += 1;
  const meu = seq;
  const atual = () => meu === seq;
  const base = {
    ...periodParams(periodo.value),
    source: props.source || undefined,
  };
  const comBase = { ...base, ...compareParams(COMPARE_DEFAULT) };

  carregando.value = true;
  erro.value = false;
  CrmAPI.getJourney(comBase)
    .then(({ data }) => {
      if (atual()) journey.value = data;
    })
    .catch(() => {
      if (!atual()) return;
      journey.value = null;
      erro.value = true;
    })
    .finally(() => {
      if (atual()) carregando.value = false;
    });

  // 🧭 item 446: de onde vieram as pessoas de cada etapa
  origem.value = null;
  const pedirOrigem = CrmAPI.getAcquisitionOrigin;
  const querOrigem =
    (!props.source || props.source === 'cevico') &&
    typeof pedirOrigem === 'function';
  origemCarregando.value = querOrigem;
  if (querOrigem) {
    Promise.resolve()
      .then(() => pedirOrigem.call(CrmAPI, comBase))
      .then(({ data }) => {
        if (atual()) origem.value = data?.etapas ? data : null;
      })
      .catch(() => {
        // 404/403/falha: a seção não aparece
      })
      .finally(() => {
        if (atual()) origemCarregando.value = false;
      });
  }

  // custos: o Financeiro não olha a fonte (é o gasto da CEVICO)
  custo.value = null;
  custoCarregando.value = props.podeVerDinheiro;
  if (props.podeVerDinheiro) {
    CrmAPI.getAcquisitionCost(periodParams(periodo.value))
      .then(({ data }) => {
        if (atual()) custo.value = data?.spend ? data : null;
      })
      .catch(() => {
        // 403 (sem o Financeiro) ou falha: a zona de custos some
      })
      .finally(() => {
        if (atual()) custoCarregando.value = false;
      });
  }

  // satisfação: o endpoint é novo; sem ele, o bloco mostra o vazio
  satisfacao.value = null;
  const pedirSatisfacao = CrmAPI.getHomeSatisfaction;
  satisfacaoCarregando.value = typeof pedirSatisfacao === 'function';
  if (typeof pedirSatisfacao === 'function') {
    Promise.resolve()
      .then(() => pedirSatisfacao.call(CrmAPI, base))
      .then(({ data }) => {
        if (atual()) satisfacao.value = data || null;
      })
      .catch(() => {
        // sem respostas ou sem o endpoint: estado vazio
      })
      .finally(() => {
        if (atual()) satisfacaoCarregando.value = false;
      });
  }

  // mensagens enviadas no WhatsApp: do cesto de indicadores (mesmos
  // parâmetros do Meu Painel, para aproveitar o cache do servidor)
  mensagensWa.value = null;
  CrmAPI.getKpiBag(comBase)
    .then(({ data }) => {
      const v = data?.metrics?.wa_messages_sent?.value;
      if (atual()) mensagensWa.value = Number.isFinite(v) ? v : null;
    })
    .catch(() => {
      // sem o número: a linha não aparece
    });
};

watch(
  () => [JSON.stringify(periodo.value), props.source, props.podeVerDinheiro],
  carregar,
  { immediate: true }
);

const blocos = computed(() =>
  journey.value ? BLOCOS_P3.map(b => montarBloco(journey.value, b)) : []
);
const n = v => Number(v).toLocaleString('pt-BR');
const rodapeWa = computed(() =>
  mensagensWa.value === null
    ? ''
    : `Mensagens enviadas no WhatsApp: ${n(mensagensWa.value)}`
);
const fonteCevico = computed(() => !props.source || props.source === 'cevico');
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <section
    class="p3-raiz p3-secao p3n-numeros"
    aria-labelledby="p3n-numeros-titulo"
    :aria-busy="carregando"
  >
    <header class="p3n-topo">
      <h2 id="p3n-numeros-titulo" class="p3-titulo">
        Os números da jornada
        <span class="p3-l2">Do primeiro contato à cirurgia.</span>
      </h2>
      <div class="p3n-regua">
        <PeriodRuler v-model="periodo" :extra-presets="EXTRAS" glass />
      </div>
    </header>

    <div v-if="erro" class="p3-vidro p3-vidro-pad p3n-erro" role="status">
      <p class="p3-sub">Não consegui carregar os números agora.</p>
      <button type="button" class="p3-botao" @click="carregar">
        <span class="i-lucide-rotate-cw" aria-hidden="true" />
        Tentar de novo
      </button>
    </div>

    <div v-else-if="!journey" class="p3n-blocos">
      <div v-for="i in 3" :key="i" class="p3-vidro p3-vidro-pad p3n-esqueleto">
        <SkeletonPiece variant="title" :order="i" />
        <div class="p3-duo p3-duo-3-2">
          <div class="p3-quatro">
            <SkeletonPiece
              v-for="j in 4"
              :key="j"
              variant="tile"
              :order="i + j"
            />
          </div>
          <SkeletonPiece variant="block" class="p3n-esqueleto-conv" />
        </div>
      </div>
    </div>

    <template v-else>
      <div class="p3n-blocos" :class="{ 'p3n-atualizando': carregando }">
        <P3BlocoFunil
          v-for="b in blocos"
          :key="b.key"
          :bloco="b"
          :journey="journey"
          :rodape="b.key === 'aquisicao' ? rodapeWa : ''"
          :origem="origem"
          :origem-carregando="origemCarregando"
        />
      </div>

      <P3Macro
        class="p3n-macro-area"
        :class="{ 'p3n-atualizando': carregando }"
        :journey="journey"
        :custo="custo"
        :custo-carregando="custoCarregando"
        :pode-ver-dinheiro="podeVerDinheiro"
        :fonte-cevico="fonteCevico"
        :satisfacao="satisfacao"
        :satisfacao-carregando="satisfacaoCarregando"
      />
    </template>
  </section>
</template>

<style scoped>
.p3n-topo {
  display: flex;
  flex-direction: column;
  gap: 16px;
  margin-bottom: 28px;
}
.p3n-regua {
  max-width: 100%;
  min-width: 0;
}
.p3n-blocos {
  display: flex;
  flex-direction: column;
  gap: 24px;
}
.p3n-macro-area {
  margin-top: 56px;
}
.p3n-erro {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 12px 20px;
}
.p3n-erro .p3-sub {
  margin: 0;
}
.p3n-esqueleto {
  display: flex;
  flex-direction: column;
  gap: 24px;
}
.p3n-esqueleto-conv {
  min-height: 220px;
}
.p3n-atualizando {
  opacity: 0.6;
  transition: opacity 0.2s ease;
}
@media (prefers-reduced-motion: reduce) {
  .p3n-atualizando {
    transition: none;
  }
}
</style>
