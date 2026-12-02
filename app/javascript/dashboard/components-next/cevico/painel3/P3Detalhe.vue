<script setup>
// 🧊 item 438 — o "ver mais" do Meu Painel 3, dentro do CvPainelLateral:
//   • uma ETAPA (um dos quatro números de um bloco);
//   • um BLOCO: o funil das etapas, as taxas e a linha de cada etapa.
// 📊 retorno dele de 30/11 ("o mínimo do mínimo de texto possível: títulos e
// subtítulos e gráficos"): as taxas viraram ANÉIS, a linha agora × antes
// escolhe a etapa por pílulas e a explicação ficou atrás do botão "Como é
// contado", fechado por padrão.
// 💎 item 442 (30/11 noite, ele: "o expandido sem os indicadores, sem os
// gráficos, eu não consigo ter comparativo… quero que o ambiente dos outros
// 4 indicadores sejam parecidos, equivalentes"): a gaveta de uma ETAPA segue
// o MESMO molde da do bloco: barras agora × antes (ela e as etapas ligadas),
// anéis com as taxas ligadas a ela (subiu/caiu), a linha dia a dia com
// pílulas e, em Agendaram, o "Tempo até agendar" (mediana, faixas, quando
// chegou e a média por dia). Tudo vem pronto de montarGaveta().
// O painel lateral vive fora do `.p3` (vai para o body): aqui só classes p3n-
// e p3g- com as variáveis --g-* do guia, que já mudam no escuro (o estilo
// mora em _cevico-painel3-graficos.scss, sob `.cvg-painel`).
// 🧭 item 446 (01/12, ele: "a ORIGEM precisa estar em TODOS os
// indicadores"): toda gaveta ganha o "De onde vieram" (P3Origem): por fonte
// ou caixa, quantas pessoas e a taxa de cada fonte.
// 🔗 item 451 (02/12, ele: barra horizontal "eu odeio… no máximo 5% das
// vezes"; "subiu X%… isso não me interessa"): o "Agora × antes" e o "Quanto
// demorou" viram COLUNAS EM PÉ (P3Colunas), os anéis mostram só o "antes" e
// some a lista de subiu/caiu. A turma da cirurgia (consultas_tm…) busca a
// origem nas chaves novas do servidor (etapaDaOrigem / taxasOrigemTurma).
import { computed, ref, watch } from 'vue';
import CompareLine from 'dashboard/components-next/cevico/CompareLine.vue';
import FunnelSteps from 'dashboard/components-next/cevico/FunnelSteps.vue';
import {
  aneisDoBloco,
  etapaDaOrigem,
  formatarDias,
  formatarTaxa,
  semNumeros,
  taxasOrigemTurma,
  NOTA_TAXA,
} from 'dashboard/helper/cevicoPainel3Funil';
import {
  taxasDaGavetaOrigem,
  taxasDoBlocoOrigem,
} from 'dashboard/helper/cevicoOrigem';
import P3Anel from './P3Anel.vue';
import P3Colunas from './P3Colunas.vue';
import P3Donut from './P3Donut.vue';
import P3Origem from './P3Origem.vue';

const props = defineProps({
  journey: { type: Object, default: null },
  // um quadrinho de montarBloco().tiles (ou null)
  tile: { type: Object, default: null },
  // montarGaveta() do quadrinho aberto (ou null)
  gaveta: { type: Object, default: null },
  // o bloco inteiro de montarBloco() (ou null)
  bloco: { type: Object, default: null },
  // 🧭 item 446: a chave do bloco do quadrinho aberto e o "origin"
  blocoKey: { type: String, default: '' },
  origem: { type: Object, default: null },
  origemCarregando: { type: Boolean, default: false },
});

const n = v =>
  v === null || v === undefined ? '—' : Number(v).toLocaleString('pt-BR');
const antesDe = a => (a.anterior === null ? '' : formatarTaxa(a.anterior));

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
const degraus = computed(() =>
  (props.bloco?.funil || []).map(f => ({
    label: f.label,
    value: f.value,
    color: '#2563eb',
  }))
);

// colunas em pé: agora × antes, ou uma série só
const SERIES_DUO = [{ label: 'Agora' }, { label: 'Antes' }];
const SERIE_UMA = [{ label: 'Pessoas' }];

// ── a linha escolhida pelas pílulas (etapa ou bloco) ──
const aneisBloco = computed(() => aneisDoBloco(props.bloco));
const linhasDaVez = computed(() =>
  props.tile ? props.gaveta?.linhas || [] : props.bloco?.linhas || []
);
const padraoDaVez = computed(() =>
  props.tile ? props.gaveta?.linhaPadrao : props.bloco?.linhaPadrao
);
const escolhida = ref(null);
const linha = computed(() => {
  const chave = escolhida.value || padraoDaVez.value;
  return (
    linhasDaVez.value.find(l => l.chave === chave) ||
    linhasDaVez.value[0] ||
    null
  );
});
// trocou de número ou de bloco com a gaveta aberta: volta para a linha padrão
watch(
  () => [props.tile?.chave, props.bloco?.key],
  () => {
    escolhida.value = null;
  }
);
const linhaSemBase = computed(
  () => !linha.value || semNumeros(linha.value.serie, linha.value.serieAnterior)
);
// os dias anteriores ao período (contexto), quando a linha os tem
const extrasLinha = computed(() => ({
  leadValues: linha.value?.contexto || [],
  leadLabels: props.journey?.contexto?.rotulos || [],
  leadWeekends: props.journey?.contexto?.fins_de_semana || [],
  weekends: props.journey?.fins_de_semana || [],
  partial: !!props.journey?.parcial,
}));

// ── tempo até agendar (só na gaveta de Agendaram) ──
const tempo = computed(() => props.gaveta?.tempo || null);
const temFaixas = computed(() =>
  (tempo.value?.faixas || []).some(f => f.values[0] > 0)
);
const umaCasa = v =>
  Number(v || 0).toLocaleString('pt-BR', { maximumFractionDigits: 1 });

// as notas das taxas, sem repetir a "conta do período"
const notasAneis = computed(() => {
  const aneis = props.gaveta?.aneis || [];
  const proprias = aneis
    .filter(a => a.dica && a.dica !== NOTA_TAXA)
    .map(a => ({ chave: a.chave, rotulo: a.rotulo, texto: a.dica }));
  const periodo = aneis.some(a => a.dica === NOTA_TAXA)
    ? [{ chave: 'periodo', rotulo: 'Taxas', texto: NOTA_TAXA }]
    : [];
  return [...proprias, ...periodo];
});

// 🧭 item 446: as taxas que o "De onde vieram" abre por fonte (item 451: a
// turma da cirurgia tem as suas, nas chaves novas do servidor)
const taxasOrigem = computed(() => {
  const chaveBloco = props.tile ? props.blocoKey : props.bloco?.key;
  const turma = taxasOrigemTurma(chaveBloco, props.tile?.chave || '');
  if (turma) return turma;
  if (props.tile) return taxasDaGavetaOrigem(props.blocoKey, props.tile.chave);
  return props.bloco ? taxasDoBlocoOrigem(props.bloco.key) : [];
});
const etapaOrigem = computed(() =>
  props.tile ? etapaDaOrigem(props.tile.chave) : ''
);

// "Como é contado": fechado por padrão
const comoAberto = ref(false);
const idComo = `p3g-como-${Math.random().toString(36).slice(2, 8)}`;
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <div class="p3n-det p3g-det">
    <!-- ── UMA ETAPA: o mesmo molde da gaveta do bloco ── -->
    <template v-if="tile">
      <section v-if="gaveta?.colunas.length" class="p3n-det-sec">
        <h3 class="p3g-h">Agora × antes</h3>
        <P3Colunas :rows="gaveta.colunas" :series="SERIES_DUO" />
      </section>

      <section v-if="gaveta?.aneis.length" class="p3n-det-sec">
        <h3 class="p3g-h">As taxas</h3>
        <div class="p3g-aneis">
          <P3Anel
            v-for="a in gaveta.aneis"
            :key="a.chave"
            :pct="a.atual"
            :rotulo="a.rotulo"
            :antes="antesDe(a)"
            :title="a.dica"
            :tamanho="92"
            :espessura="9"
          />
        </div>
      </section>

      <P3Origem
        :origem="origem"
        :carregando="origemCarregando"
        :etapa="etapaOrigem"
        :taxas="taxasOrigem"
      />

      <section class="p3n-det-sec">
        <h3 class="p3g-h">{{ balde }}: agora × {{ rotuloBase }}</h3>
        <div
          v-if="linhasDaVez.length > 1"
          class="p3g-pilulas"
          role="group"
          aria-label="Etapa da linha"
        >
          <button
            v-for="l in linhasDaVez"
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
          v-bind="extrasLinha"
          current-label="agora"
          previous-label="antes"
          base-note=""
          :unit="linha.medida"
          :good-when-up="linha.bomQuandoSobe"
          :axis-headroom="1.5"
          :height="200"
          color="#2563eb"
        />
      </section>

      <!-- Agendaram: quanto tempo leva da chegada até agendar -->
      <section v-if="tempo" class="p3n-det-sec">
        <h3 class="p3g-h">Tempo até agendar</h3>
        <div class="p3g-tempo">
          <p class="p3g-tempo-num">
            <b>{{ formatarDias(tempo.mediana) }}</b>
            <span>metade agenda até aqui</span>
          </p>
          <p class="p3g-tempo-lado">
            <span>média {{ formatarDias(tempo.media) }}</span>
            <span v-if="tempo.medianaAntes !== null">
              antes {{ formatarDias(tempo.medianaAntes) }}
            </span>
            <span v-if="tempo.pessoas !== null">
              {{ n(tempo.pessoas) }}
              {{ tempo.pessoas === 1 ? 'pessoa' : 'pessoas' }}
            </span>
          </p>
        </div>
        <div v-if="temFaixas" class="p3g-tempo-bloco">
          <h4 class="p3g-h4">Quanto demorou</h4>
          <P3Colunas :rows="tempo.faixas" :series="SERIE_UMA" />
        </div>
        <div v-if="tempo.chegada.length" class="p3g-tempo-bloco">
          <h4 class="p3g-h4">Quando chegou</h4>
          <P3Donut
            :slices="tempo.chegada"
            :size="120"
            :thickness="14"
            unit="pessoas"
            empty-text="Sem dados"
          />
        </div>
        <div v-if="tempo.serieMedia.length > 1" class="p3g-tempo-bloco">
          <h4 class="p3g-h4">Média de dias, por dia</h4>
          <CompareLine
            :values="tempo.serieMedia"
            :labels="tempo.rotulosMedia"
            current-label="média"
            base-note=""
            unit="dias"
            :format="umaCasa"
            :good-when-up="false"
            :axis-headroom="1.5"
            :legend="false"
            :height="150"
            color="#7c3aed"
          />
        </div>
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
          <p
            v-for="a in notasAneis"
            :key="`nota-${a.chave}`"
            class="p3n-det-nota"
          >
            <b>{{ a.rotulo }}:</b> {{ a.texto }}
          </p>
          <p v-if="tempo" class="p3n-det-nota">
            <b>Tempo até agendar:</b> dias entre a pessoa chegar (contato
            criado) e entrar na coluna de agendamento, para quem agendou no
            período. Metade agenda até a mediana.
          </p>
          <p class="p3n-det-nota">{{ baseTexto }}</p>
        </div>
      </section>
    </template>

    <!-- ── O BLOCO ── -->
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
            v-for="a in aneisBloco"
            :key="a.chave"
            :pct="a.atual"
            :rotulo="a.rotulo"
            :antes="antesDe(a)"
            :tamanho="92"
            :espessura="9"
          />
        </div>
      </section>

      <P3Origem
        :origem="origem"
        :carregando="origemCarregando"
        :taxas="taxasOrigem"
      />

      <section class="p3n-det-sec">
        <h3 class="p3g-h">{{ balde }}: agora × {{ rotuloBase }}</h3>
        <div
          v-if="linhasDaVez.length > 1"
          class="p3g-pilulas"
          role="group"
          aria-label="Etapa da linha"
        >
          <button
            v-for="l in linhasDaVez"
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
          :axis-headroom="1.5"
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
