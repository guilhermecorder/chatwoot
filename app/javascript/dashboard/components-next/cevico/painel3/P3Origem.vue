<script setup>
// 🧭 item 446 (01/12, ele: "a informação sobre a ORIGEM precisa estar em
// TODOS os indicadores… quem veio de qual caixa de entrada"): o "De onde
// vieram" de cada gaveta do Meu Painel 3.
//   • chavinha Fonte | Caixa (lembrada no navegador);
//   • quadrinho: quantas pessoas de cada fonte/caixa, barra agora × antes,
//     o número e a parte do total (do maior para o menor; zerados apagados);
//   • taxas (anéis da gaveta ou a taxa do bloco): a taxa de cada fonte com
//     "x de y", para ver qual fonte converte mais.
// Sem os dados (endpoint fora, 403, outra lente): a seção não aparece.
// Vive dentro do CvPainelLateral (no <body>, fora do `.p3`): cores do guia
// (--g-*), que já mudam no escuro.
import { computed, ref, watch } from 'vue';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import { formatarTaxa } from 'dashboard/helper/cevicoPainel3Funil';
import {
  montarOrigem,
  montarTaxaOrigem,
  temOrigem,
} from 'dashboard/helper/cevicoOrigem';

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
const parteTexto = l => (l.parte === null ? '' : formatarTaxa(l.parte));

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

const mostrar = computed(
  () =>
    props.carregando ||
    (temOrigem(props.origem) && (!!contagem.value || !!porTaxa.value))
);

const tituloLinha = l =>
  `${l.rotulo}: ${n(l.valor)} agora · ${n(l.anterior)} antes`;
const tituloTaxa = l =>
  `${l.rotulo}: ${formatarTaxa(l.atual)} (${n(l.para)} de ${n(l.de)}) · antes ${formatarTaxa(l.anterior)}`;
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
      <SkeletonPiece v-for="i in 5" :key="i" variant="line" :order="i" />
    </div>

    <template v-else>
      <!-- quantas pessoas de cada fonte/caixa -->
      <div v-if="contagem" class="p3o-bloco">
        <p class="p3o-legenda" aria-hidden="true">
          <span class="p3o-leg"><i class="p3o-leg-agora" />agora</span>
          <span class="p3o-leg"><i class="p3o-leg-antes" />antes</span>
        </p>
        <p v-if="contagem.vazio" class="p3o-vazio" role="status">
          Ninguém no período
        </p>
        <ul class="p3o-linhas">
          <li
            v-for="l in contagem.linhas"
            :key="l.key"
            class="p3o-linha"
            :class="{ 'p3o-zero': l.zero }"
            :title="tituloLinha(l)"
          >
            <span class="p3o-rot">
              <span
                class="p3o-ico"
                :class="l.icone"
                :style="{ color: l.cor }"
                aria-hidden="true"
              />
              <span class="p3o-nome">{{ l.rotulo }}</span>
            </span>
            <span class="p3o-barras" aria-hidden="true">
              <span class="p3o-calha">
                <span
                  class="p3o-barra"
                  :style="{ width: `${l.largura}%`, background: l.gradiente }"
                />
              </span>
              <span class="p3o-calha p3o-calha-antes">
                <span
                  class="p3o-barra p3o-barra-antes"
                  :style="{ width: `${l.larguraAntes}%` }"
                />
              </span>
            </span>
            <span class="p3o-num">
              <b>{{ n(l.valor) }}</b>
              <small>{{ parteTexto(l) }}</small>
            </span>
            <span class="sr-only">antes {{ n(l.anterior) }}</span>
          </li>
        </ul>
      </div>

      <!-- a taxa de cada fonte/caixa -->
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
        <ul class="p3o-linhas">
          <li
            v-for="l in porTaxa.linhas"
            :key="l.key"
            class="p3o-linha"
            :class="{ 'p3o-zero': l.semBase }"
            :title="tituloTaxa(l)"
          >
            <span class="p3o-rot">
              <span
                class="p3o-ico"
                :class="l.icone"
                :style="{ color: l.cor }"
                aria-hidden="true"
              />
              <span class="p3o-nome">{{ l.rotulo }}</span>
            </span>
            <span class="p3o-barras" aria-hidden="true">
              <span class="p3o-calha">
                <span
                  class="p3o-barra"
                  :style="{ width: `${l.largura}%`, background: l.gradiente }"
                />
              </span>
              <span class="p3o-calha p3o-calha-antes">
                <span
                  class="p3o-barra p3o-barra-antes"
                  :style="{ width: `${l.larguraAntes}%` }"
                />
              </span>
            </span>
            <span class="p3o-num">
              <b>{{ l.semBase ? '—' : formatarTaxa(l.atual) }}</b>
              <small>{{ n(l.para) }} de {{ n(l.de) }}</small>
            </span>
            <span class="sr-only">antes {{ formatarTaxa(l.anterior) }}</span>
          </li>
        </ul>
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
  margin-bottom: 14px;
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
.p3o-bloco + .p3o-bloco {
  margin-top: 22px;
}
.p3o .p3o-bloco .p3o-h4 {
  margin-bottom: 10px;
}
.p3o-taxa-nome {
  margin: 0 0 10px;
  font-size: 12px;
  font-weight: 600;
  color: var(--g-texto-2, #4b5563);
}
/* legenda: a barra grossa é agora, a fina cinza é antes */
.p3o-legenda {
  display: flex;
  gap: 14px;
  margin: 0 0 8px;
  font-size: 11px;
  color: var(--g-texto-3, #6b7280);
}
.p3o-leg {
  display: inline-flex;
  align-items: center;
  gap: 6px;
}
.p3o-leg i {
  display: inline-block;
  width: 16px;
  border-radius: 9999px;
}
.p3o-leg-agora {
  height: 8px;
  background: linear-gradient(90deg, #2563eb, #7c3aed, #db2777);
}
.p3o-leg-antes {
  height: 4px;
  background: linear-gradient(90deg, #e2e8f0, #94a3b8);
}
.p3o-vazio {
  margin: 0 0 6px;
  font-size: 12px;
  font-weight: 600;
  color: var(--g-texto-3, #6b7280);
}
.p3o-linhas {
  display: flex;
  flex-direction: column;
  gap: 4px;
  margin: 0;
  padding: 0;
  list-style: none;
}
/* uma linha: ícone + nome | barras | número */
.p3o-linha {
  display: grid;
  grid-template-columns: minmax(0, 9.5rem) minmax(0, 1fr) auto;
  align-items: center;
  gap: 4px 12px;
  padding: 6px 8px;
  border-radius: 12px;
  transition:
    background 0.15s ease,
    opacity 0.15s ease;
}
.p3o-linha:hover {
  background: rgb(37 99 235 / 0.06);
}
.p3o-zero {
  opacity: 0.45;
}
.p3o-rot {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  min-width: 0;
}
.p3o-ico {
  flex: none;
  font-size: 15px;
}
.p3o-nome {
  min-width: 0;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
  font-size: 12.5px;
  font-weight: 600;
  color: var(--g-texto, #111827);
}
.p3o-barras {
  display: flex;
  flex-direction: column;
  gap: 3px;
  min-width: 0;
}
.p3o-calha {
  display: block;
  height: 10px;
  border-radius: 9999px;
  background: rgb(37 99 235 / 0.07);
  overflow: hidden;
}
.p3o-calha-antes {
  height: 5px;
  background: rgb(100 116 139 / 0.08);
}
.p3o-barra {
  display: block;
  height: 100%;
  border-radius: 9999px;
  box-shadow: inset 0 1px 0 rgb(255 255 255 / 0.45);
  transition: width 0.35s ease;
}
.p3o-barra-antes {
  background: linear-gradient(90deg, #e2e8f0, #94a3b8);
  box-shadow: none;
}
.p3o-num {
  display: flex;
  flex-direction: column;
  align-items: flex-end;
  min-width: 3.6rem;
  font-variant-numeric: tabular-nums;
  line-height: 1.15;
}
.p3o-num b {
  font-size: 15px;
  font-weight: 800;
  color: var(--g-texto, #111827);
}
.p3o-num small {
  font-size: 11px;
  font-weight: 600;
  white-space: nowrap;
  color: var(--g-texto-3, #6b7280);
}
/* gaveta estreita (celular): nome em cima, barras e número embaixo */
@container (max-width: 360px) {
  .p3o-linha {
    grid-template-columns: minmax(0, 1fr) auto;
  }
  .p3o-rot {
    grid-column: 1 / -1;
  }
}
/* escuro */
:global(.dark) .p3o-seg {
  background: rgb(255 255 255 / 0.06);
  border-color: rgb(255 255 255 / 0.12);
}
:global(.dark) .p3o-seg-item[aria-pressed='true'] {
  color: #fff;
  background: rgb(255 255 255 / 0.16);
  box-shadow: none;
}
:global(.dark) .p3o-linha:hover {
  background: rgb(255 255 255 / 0.05);
}
:global(.dark) .p3o-calha {
  background: rgb(255 255 255 / 0.07);
}
:global(.dark) .p3o-calha-antes {
  background: rgb(255 255 255 / 0.05);
}
:global(.dark) .p3o-barra {
  box-shadow: inset 0 1px 0 rgb(255 255 255 / 0.2);
}
:global(.dark) .p3o-barra-antes {
  background: linear-gradient(90deg, #475569, #94a3b8);
}
@media (prefers-reduced-motion: reduce) {
  .p3o-seg-item,
  .p3o-linha,
  .p3o-barra {
    transition: none;
  }
}
</style>
