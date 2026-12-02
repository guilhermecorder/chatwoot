<script setup>
// 🧭 item 446 (01/12, ele: "a informação sobre a ORIGEM precisa estar em
// TODOS os indicadores… quem veio de qual caixa de entrada"): o "De onde
// vieram" de cada gaveta do Meu Painel 3.
//   • chavinha Fonte | Caixa (lembrada no navegador);
//   • quantas pessoas de cada fonte/caixa e a parte do total;
//   • taxas (anéis da gaveta ou a taxa do bloco): a taxa de cada fonte com
//     "x de y", para ver qual fonte converte mais.
// Sem os dados (endpoint fora, 403, outra lente): a seção não aparece.
// Vive dentro do CvPainelLateral (no <body>, fora do `.p3`): cores do guia
// (--g-*), que já mudam no escuro.
// 🔗 item 451 (02/12, ele: barra horizontal "eu odeio"): as barras deitadas
// por fonte viraram uma ROSCA por fonte (P3Donut: número e % na legenda) e a
// taxa de cada fonte virou COLUNAS EM PÉ agora × antes (P3Colunas). As fontes
// são as que o servidor mandar (6 agora: entrou "Parceiros e indicação",
// verde-azulado com aperto de mão; "Outros" virou "Sem origem", cinza). Em
// "Sem origem" aparecem os MOTIVOS (lista curta), quando o servidor manda.
import { computed, ref, watch } from 'vue';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import { formatarTaxa } from 'dashboard/helper/cevicoPainel3Funil';
import {
  chaveOrigem,
  montarOrigem,
  montarTaxaOrigem,
  temOrigem,
} from 'dashboard/helper/cevicoOrigem';
import P3Colunas from './P3Colunas.vue';
import P3Donut from './P3Donut.vue';

const props = defineProps({
  // resposta de crm/acquisition/origin (ou null)
  origem: { type: Object, default: null },
  carregando: { type: Boolean, default: false },
  // chave do quadrinho aberto ('' na gaveta do bloco)
  etapa: { type: String, default: '' },
  // [{ chave, rotulo, de, para }] (taxasDaGavetaOrigem / taxasDoBlocoOrigem)
  taxas: { type: Array, default: () => [] },
});

const n = v =>
  v === null || v === undefined ? '—' : Number(v).toLocaleString('pt-BR');

// item 451: cor e ícone das fontes novas (o cevicoOrigem ainda não as tem)
const FONTE_P3 = {
  parceiros: { cor: '#0d9488', icone: 'i-lucide-handshake' },
  outros: { cor: '#94a3b8', icone: 'i-lucide-circle-help' },
};
const vestir = l => ({ ...l, ...(FONTE_P3[l.key] || {}) });

// ── a chavinha Fonte | Caixa, lembrada no navegador ──
const MODO_STORE = 'cevico_p3_origem_modo';
const lerModo = () => {
  try {
    return window.localStorage.getItem(MODO_STORE) === 'caixa'
      ? 'caixa'
      : 'fonte';
  } catch {
    return 'fonte';
  }
};
const modo = ref(lerModo());
const trocarModo = m => {
  modo.value = m;
  try {
    window.localStorage.setItem(MODO_STORE, m);
  } catch {
    // sem armazenamento: vale só nesta visita
  }
};
const MODOS = [
  { key: 'fonte', rotulo: 'Fonte', icone: 'i-lucide-radar' },
  { key: 'caixa', rotulo: 'Caixa', icone: 'i-lucide-inbox' },
];

// ── quantas pessoas de cada fonte ──
const contagem = computed(() =>
  props.etapa && temOrigem(props.origem)
    ? montarOrigem(props.origem, props.etapa, modo.value)
    : null
);
const fatias = computed(() =>
  (contagem.value?.linhas || []).map(vestir).map(l => ({
    key: l.key,
    label: l.rotulo,
    value: l.valor,
    color: l.cor,
  }))
);

// ── "Sem origem": por que ficou sem fonte (só na visão por fonte) ──
const motivos = computed(() => {
  if (modo.value !== 'fonte' || !props.etapa || !temOrigem(props.origem))
    return [];
  const e = props.origem.etapas[chaveOrigem(props.etapa) || props.etapa];
  return (Array.isArray(e?.motivos) ? e.motivos : [])
    .map(m => ({
      key: m.key,
      rotulo: m.label || m.key,
      valor: Number(m.valor) || 0,
    }))
    .filter(m => m.valor > 0)
    .sort((x, y) => y.valor - x.valor)
    .slice(0, 6);
});
const rotuloSemOrigem = computed(
  () =>
    (props.origem?.fontes || []).find(f => f?.key === 'outros')?.label ||
    'Sem origem'
);

// ── a taxa de cada fonte ──
const taxasOk = computed(() =>
  temOrigem(props.origem)
    ? props.taxas.filter(
        t => montarTaxaOrigem(props.origem, t.de, t.para) !== null
      )
    : []
);
const escolhida = ref(null);
watch(
  () => [props.etapa, props.taxas.map(t => t.chave).join('|')],
  () => {
    escolhida.value = null;
  }
);
const taxaDaVez = computed(
  () =>
    taxasOk.value.find(t => t.chave === escolhida.value) ||
    taxasOk.value[0] ||
    null
);
const porTaxa = computed(() =>
  taxaDaVez.value
    ? montarTaxaOrigem(
        props.origem,
        taxaDaVez.value.de,
        taxaDaVez.value.para,
        modo.value
      )
    : null
);
const SERIES_TAXA = [{ label: 'Agora' }, { label: 'Antes' }];
const colunasTaxa = computed(() =>
  (porTaxa.value?.linhas || []).map(vestir).map(l => ({
    key: l.key,
    label: l.rotulo,
    values: [l.atual, l.anterior],
    color: l.cor,
    icon: l.icone,
    sub: `${n(l.para)} de ${n(l.de)}`,
    hint: `${l.rotulo}: ${formatarTaxa(l.atual)} (${n(l.para)} de ${n(
      l.de
    )}) · antes ${formatarTaxa(l.anterior)}`,
  }))
);

const mostrar = computed(
  () =>
    props.carregando ||
    (temOrigem(props.origem) && (!!contagem.value || !!porTaxa.value))
);
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <section v-if="mostrar" class="p3n-det-sec p3o" :aria-busy="carregando">
    <div class="p3o-topo">
      <h3 class="p3g-h p3o-h">De onde vieram</h3>
      <div class="p3-seg p3o-seg" role="group" aria-label="Ver por">
        <button
          v-for="m in MODOS"
          :key="m.key"
          type="button"
          class="p3-seg-item p3o-seg-item"
          :aria-pressed="modo === m.key"
          @click="trocarModo(m.key)"
        >
          <span :class="m.icone" aria-hidden="true" />
          {{ m.rotulo }}
        </button>
      </div>
    </div>

    <div v-if="carregando" class="p3o-esqueleto">
      <SkeletonPiece variant="block" class="p3o-esqueleto-roda" />
      <SkeletonPiece v-for="i in 3" :key="i" variant="line" :order="i" />
    </div>

    <template v-else>
      <!-- quantas pessoas de cada fonte/caixa: a rosca -->
      <div v-if="contagem" class="p3o-bloco">
        <P3Donut
          :slices="fatias"
          :size="132"
          :thickness="15"
          unit="pessoas"
          empty-text="Ninguém no período"
        />
        <p v-if="contagem.anterior !== null" class="p3o-antes">
          antes {{ n(contagem.anterior) }} pessoas
        </p>

        <!-- por que ficou sem origem -->
        <div v-if="motivos.length" class="p3o-motivos">
          <h4 class="p3g-h4 p3o-h4">
            <span class="i-lucide-circle-help" aria-hidden="true" />
            {{ rotuloSemOrigem }}: por quê
          </h4>
          <ul class="p3o-motivos-lista">
            <li v-for="m in motivos" :key="m.key">
              <span>{{ m.rotulo }}</span>
              <b>{{ n(m.valor) }}</b>
            </li>
          </ul>
        </div>
      </div>

      <!-- a taxa de cada fonte/caixa: colunas em pé -->
      <div v-if="porTaxa" class="p3o-bloco">
        <h4 class="p3g-h4 p3o-h4">Quem converte mais</h4>
        <div
          v-if="taxasOk.length > 1"
          class="p3g-pilulas"
          role="group"
          aria-label="Taxa"
        >
          <button
            v-for="t in taxasOk"
            :key="t.chave"
            type="button"
            class="p3g-pilula"
            :aria-pressed="taxaDaVez?.chave === t.chave"
            @click="escolhida = t.chave"
          >
            {{ t.rotulo }}
          </button>
        </div>
        <p v-else class="p3o-taxa-nome">{{ taxaDaVez.rotulo }}</p>
        <div class="p3o-colunas">
          <P3Colunas
            :rows="colunasTaxa"
            :series="SERIES_TAXA"
            :format="formatarTaxa"
            :height="140"
            empty-text="Sem base no período"
          />
        </div>
      </div>
    </template>
  </section>
</template>

<style scoped>
.p3o {
  container-type: inline-size;
  min-width: 0;
}
.p3o-topo {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 8px 12px;
  margin-bottom: 16px;
}
.p3o .p3o-topo .p3o-h {
  margin: 0;
}
/* a chavinha de vidro (mesmo desenho da .p3-seg da página, com as cores do
   guia: a gaveta mora fora do .p3) */
.p3o-seg {
  display: inline-flex;
  gap: 4px;
  padding: 3px;
  border-radius: 9999px;
  background: rgb(37 99 235 / 0.07);
  border: 1px solid rgb(37 99 235 / 0.16);
}
.p3o-seg-item {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  height: 28px;
  padding: 0 12px;
  border-radius: 9999px;
  font: inherit;
  font-size: 12px;
  font-weight: 700;
  white-space: nowrap;
  color: var(--g-texto-2, #4b5563);
  background: transparent;
  border: 0;
  cursor: pointer;
  transition:
    background 0.15s ease,
    color 0.15s ease;
}
.p3o-seg-item:hover {
  color: var(--g-texto, #111827);
}
.p3o-seg-item[aria-pressed='true'] {
  color: var(--g-texto, #111827);
  background: #fff;
  box-shadow:
    0 1px 2px rgb(11 26 64 / 0.12),
    0 6px 12px -8px rgb(11 26 64 / 0.4);
}
.p3o-seg-item:focus-visible {
  outline: 2px solid #2563eb;
  outline-offset: 2px;
}
.p3o-esqueleto {
  display: flex;
  flex-direction: column;
  gap: 12px;
}
.p3o-esqueleto-roda {
  width: 132px;
  height: 132px;
  border-radius: 9999px;
}
.p3o-bloco {
  display: flex;
  flex-direction: column;
  gap: 12px;
  min-width: 0;
}
.p3o-bloco + .p3o-bloco {
  margin-top: 26px;
}
.p3o .p3o-bloco .p3o-h4 {
  display: flex;
  align-items: center;
  gap: 6px;
  margin: 0;
}
.p3o-taxa-nome {
  margin: 0;
  font-size: 12px;
  font-weight: 600;
  color: var(--g-texto-2, #4b5563);
}
.p3o-antes {
  margin: 0;
  font-size: 12px;
  font-weight: 600;
  font-variant-numeric: tabular-nums;
  color: var(--g-texto-3, #6b7280);
}
.p3o-colunas {
  overflow-x: auto;
}
/* "Sem origem: por quê": lista curta com o número à direita */
.p3o-motivos {
  display: flex;
  flex-direction: column;
  gap: 8px;
  padding: 12px 14px;
  border-radius: 16px;
  background: rgb(100 116 139 / 0.07);
  border: 1px solid rgb(100 116 139 / 0.16);
}
.p3o-motivos-lista {
  display: flex;
  flex-direction: column;
  gap: 6px;
  margin: 0;
  padding: 0;
  list-style: none;
}
.p3o-motivos-lista li {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  gap: 12px;
  font-size: 12.5px;
  line-height: 1.3;
  color: var(--g-texto, #111827);
}
.p3o-motivos-lista span {
  min-width: 0;
  overflow-wrap: anywhere;
}
.p3o-motivos-lista b {
  font-weight: 800;
  white-space: nowrap;
  font-variant-numeric: tabular-nums;
}
/* escuro */
:global(.dark .p3o-seg) {
  background: rgb(255 255 255 / 0.06);
  border-color: rgb(255 255 255 / 0.12);
}
:global(.dark .p3o-seg-item[aria-pressed='true']) {
  color: #fff;
  background: rgb(255 255 255 / 0.16);
  box-shadow: none;
}
:global(.dark .p3o-motivos) {
  background: rgb(255 255 255 / 0.04);
  border-color: rgb(255 255 255 / 0.1);
}
@media (prefers-reduced-motion: reduce) {
  .p3o-seg-item {
    transition: none;
  }
}
</style>
