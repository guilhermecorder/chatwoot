<script setup>
// 🧊 item 438 — o "ver mais" do Meu Painel 3, dentro do CvPainelLateral:
//   • uma ETAPA: a linha grande (agora × base, dias anteriores, fim de semana,
//     dia em andamento) e, no quadrinho de desvios, as três partes;
//   • um BLOCO: o funil das etapas, as taxas e a linha de cada etapa.
// 📊 retorno dele de 30/11 ("isso não é o que eu quero… o mínimo do mínimo de
// texto possível: títulos e subtítulos e gráficos, dashboards, gráfico de
// linha, entender melhor ali as nuances"): as taxas viraram ANÉIS, a lista de
// texto saiu, a linha agora × antes escolhe a etapa por pílulas e a
// explicação ("O que conta…", "Conta do período…") ficou atrás do botão
// "Como é contado", fechado por padrão.
// O painel lateral vive fora do `.p3` (vai para o body): aqui só classes p3n-
// e p3g- com as variáveis --g-* do guia, que já mudam no escuro (o estilo
// novo mora em _cevico-painel3-graficos.scss, sob `.cvg-painel`).
import { computed, ref } from 'vue';
import CompareLine from 'dashboard/components-next/cevico/CompareLine.vue';
import FunnelSteps from 'dashboard/components-next/cevico/FunnelSteps.vue';
import HBars from 'dashboard/components-next/cevico/HBars.vue';
import {
  aneisDoBloco,
  barrasAgoraAntes,
  semNumeros,
  textoVariacao,
  GRADIENTE_BARRA,
} from 'dashboard/helper/cevicoPainel3Funil';
import P3Anel from './P3Anel.vue';

const props = defineProps({
  journey: { type: Object, default: null },
  // um quadrinho de montarBloco().tiles (ou null)
  tile: { type: Object, default: null },
  // o bloco inteiro de montarBloco() (ou null)
  bloco: { type: Object, default: null },
});

const n = v =>
  v === null || v === undefined ? '—' : Number(v).toLocaleString('pt-BR');
const tv = v => textoVariacao(v);

const rotuloBase = computed(
  () => props.journey?.comparacao?.rotulo || 'período anterior'
);
const baseTexto = computed(() => {
  const datas = props.journey?.comparacao?.datas;
  return `Antes = ${rotuloBase.value}${datas ? ` (${datas})` : ''}.`;
});
const balde = computed(() =>
  props.journey?.balde === 'mes' ? 'Mês a mês' : 'Dia a dia'
);
const extras = computed(() => ({
  leadValues: props.tile?.contexto || [],
  leadLabels: props.journey?.contexto?.rotulos || [],
  leadWeekends: props.journey?.contexto?.fins_de_semana || [],
  weekends: props.journey?.fins_de_semana || [],
  partial: !!props.journey?.parcial,
}));
// faltas, remarcações e cancelamentos: cair é bom
const bomQuandoSobe = computed(() => !props.tile?.partes);
const degraus = computed(() =>
  (props.bloco?.funil || []).map(f => ({
    label: f.label,
    value: f.value,
    color: '#2563eb',
  }))
);

// ── as séries agora × antes (as mesmas das linhas pequenas dos quadrinhos) ──
// item 442: barras em gradiente (o kit aceita um gradiente como cor)
const SERIES_DUO = [
  { label: 'Agora', color: GRADIENTE_BARRA.azul },
  { label: 'Antes', color: GRADIENTE_BARRA.cinza },
];
const tileSemBase = computed(
  () =>
    !props.tile ||
    props.tile.ausente ||
    semNumeros(props.tile.serie, props.tile.serieAnterior)
);
// as partes já têm chave, rótulo, valor, anterior e fórmula
const partesBarras = computed(() => barrasAgoraAntes(props.tile?.partes));

// ── o bloco: anéis + a linha da etapa escolhida ──
const aneis = computed(() => aneisDoBloco(props.bloco));
const escolhida = ref(null);
const linha = computed(() => {
  const linhas = props.bloco?.linhas || [];
  const chave = escolhida.value || props.bloco?.linhaPadrao;
  return linhas.find(l => l.chave === chave) || linhas[0] || null;
});
const linhaSemBase = computed(
  () => !linha.value || semNumeros(linha.value.serie, linha.value.serieAnterior)
);

// "Como é contado": fechado por padrão
const comoAberto = ref(false);
const idComo = `p3g-como-${Math.random().toString(36).slice(2, 8)}`;
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <div class="p3n-det p3g-det">
    <template v-if="tile">
      <section class="p3n-det-sec">
        <h3 class="p3g-h">{{ balde }}: agora × {{ rotuloBase }}</h3>
        <div v-if="tileSemBase" class="p3g-vazio" role="status">
          <span class="p3g-vazio-linha" aria-hidden="true" />
          <span class="p3g-vazio-texto">Sem base ainda</span>
        </div>
        <CompareLine
          v-else
          :values="tile.serie"
          :prev-values="tile.serieAnterior"
          :labels="journey?.rotulos || []"
          :prev-labels="journey?.rotulos_anterior || []"
          v-bind="extras"
          current-label="agora"
          previous-label="antes"
          base-note=""
          :unit="tile.medida"
          :good-when-up="bomQuandoSobe"
          :height="200"
          color="#2563eb"
        />
      </section>

      <section v-if="tile.partes" class="p3n-det-sec">
        <h3 class="p3g-h">As três partes</h3>
        <HBars
          :rows="partesBarras"
          :series="SERIES_DUO"
          :label-width="8"
          :highlight-max="false"
        />
        <ul class="p3g-vars">
          <li v-for="p in tile.partes" :key="p.chave">
            <span class="p3g-vars-rot">{{ p.rotulo }}</span>
            <span
              v-if="p.variacao.sentido !== 'sem_base'"
              class="p3g-var"
              :class="`p3g-var-${p.variacao.sentido}`"
            >
              <span :class="tv(p.variacao).icone" aria-hidden="true" />
              {{ tv(p.variacao).texto }}
            </span>
          </li>
        </ul>
      </section>

      <section class="p3n-det-sec">
        <button
          type="button"
          class="p3g-como"
          :aria-expanded="comoAberto"
          :aria-controls="idComo"
          @click="comoAberto = !comoAberto"
        >
          Como é contado
          <span
            class="i-lucide-chevron-down p3g-como-seta"
            aria-hidden="true"
          />
        </button>
        <div v-if="comoAberto" :id="idComo" class="p3g-como-texto">
          <p class="p3n-det-texto">
            {{ tile.formula || 'Sem dados desta etapa no período.' }}
          </p>
          <template v-if="tile.partes">
            <p v-for="p in tile.partes" :key="p.chave" class="p3n-det-nota">
              <b>{{ p.rotulo }}:</b> {{ p.formula }}
            </p>
          </template>
          <p class="p3n-det-nota">{{ baseTexto }}</p>
        </div>
      </section>
    </template>

    <template v-else-if="bloco">
      <section v-if="bloco.funil.length > 1" class="p3n-det-sec">
        <h3 class="p3g-h">O caminho no período</h3>
        <div class="p3n-det-funil">
          <FunnelSteps :steps="degraus" :height="120" />
        </div>
      </section>

      <section class="p3n-det-sec">
        <h3 class="p3g-h">As taxas</h3>
        <div class="p3g-aneis">
          <P3Anel
            v-for="a in aneis"
            :key="a.chave"
            :pct="a.atual"
            :rotulo="a.rotulo"
            :variacao="a.variacao"
            :tamanho="92"
            :espessura="9"
          />
        </div>
      </section>

      <section class="p3n-det-sec">
        <h3 class="p3g-h">{{ balde }}: agora × {{ rotuloBase }}</h3>
        <div
          v-if="bloco.linhas.length > 1"
          class="p3g-pilulas"
          role="group"
          aria-label="Etapa da linha"
        >
          <button
            v-for="l in bloco.linhas"
            :key="l.chave"
            type="button"
            class="p3g-pilula"
            :aria-pressed="linha?.chave === l.chave"
            @click="escolhida = l.chave"
          >
            {{ l.rotulo }}
          </button>
        </div>
        <div v-if="linhaSemBase" class="p3g-vazio" role="status">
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
          :weekends="journey?.fins_de_semana || []"
          :partial="!!journey?.parcial"
          current-label="agora"
          previous-label="antes"
          base-note=""
          :unit="linha.medida"
          :good-when-up="linha.bomQuandoSobe"
          :height="200"
          color="#2563eb"
        />
      </section>

      <section class="p3n-det-sec">
        <button
          type="button"
          class="p3g-como"
          :aria-expanded="comoAberto"
          :aria-controls="idComo"
          @click="comoAberto = !comoAberto"
        >
          Como é contado
          <span
            class="i-lucide-chevron-down p3g-como-seta"
            aria-hidden="true"
          />
        </button>
        <div v-if="comoAberto" :id="idComo" class="p3g-como-texto">
          <p class="p3n-det-nota">{{ bloco.nota }}</p>
          <p v-for="t in bloco.tiles" :key="t.chave" class="p3n-det-nota">
            <b>{{ t.n }}. {{ t.rotulo }} ({{ n(t.valor) }}):</b>
            {{ t.formula || 'Sem dados desta etapa no período.' }}
          </p>
          <p class="p3n-det-nota">{{ baseTexto }}</p>
        </div>
      </section>
    </template>
  </div>
</template>

<style scoped>
.p3n-det {
  display: flex;
  flex-direction: column;
  gap: 28px;
  min-width: 0;
}
.p3n-det-sec {
  min-width: 0;
}
.p3n-det-texto {
  margin: 0;
  font-size: 14px;
  line-height: 21px;
  color: var(--g-texto, #111827);
}
.p3n-det-nota {
  margin: 6px 0 0;
  font-size: 12px;
  line-height: 18px;
  color: var(--g-texto-3, #6b7280);
}
.p3n-det-nota b {
  font-weight: 600;
  color: var(--g-texto-2, #4b5563);
}
/* o funil cabe no celular: setas e números encolhem com a caixa */
.p3n-det-funil {
  container-type: inline-size;
}
@container (max-width: 380px) {
  .p3n-det-funil :deep(.cv-funnel-arrow) {
    width: 34px;
  }
  .p3n-det-funil :deep(.cv-funnel-arrow-sub) {
    display: none;
  }
  .p3n-det-funil :deep(.cv-funnel-n) {
    font-size: 15px;
  }
  .p3n-det-funil :deep(.cv-funnel-label) {
    font-size: 10.5px;
    overflow-wrap: anywhere;
  }
}
</style>
