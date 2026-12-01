<script setup>
// 🧊 item 438 — um BLOCO DA JORNADA do Meu Painel 3 ("três grandes telas
// para cobrir a jornada do paciente"): quatro números numerados à esquerda,
// o cartão das conversões "de um lugar para o outro" à direita. Tocar num
// número ou no cartão abre o detalhe no painel lateral; Esc fecha e o foco
// volta para quem abriu. O bloco chega pronto de montarBloco()
// (helper/cevicoPainel3Funil.js).
// 💎 item 442 (30/11 noite, ele: "esses gráficos ficaram muito largos… muito
// horizontalizado"): no cartão, o número fica à esquerda e a linha ao lado,
// com ~metade da largura e mais altura (empilha quando o cartão é estreito).
// A gaveta de cada número segue o molde da gaveta da taxa (montarGaveta).
// 🧭 item 446: o "origin" (de onde vieram) desce do P3Numeros até a gaveta.
import { ref, computed, nextTick } from 'vue';
import CompareLine from 'dashboard/components-next/cevico/CompareLine.vue';
import CvPainelLateral from 'dashboard/components-next/cevico/guia/CvPainelLateral.vue';
import {
  formatarTaxa,
  montarGaveta,
  textoVariacao,
} from 'dashboard/helper/cevicoPainel3Funil';
import P3Detalhe from './P3Detalhe.vue';

const props = defineProps({
  bloco: { type: Object, required: true },
  journey: { type: Object, default: null },
  // linha discreta embaixo dos números (ex.: mensagens enviadas no WhatsApp)
  rodape: { type: String, default: '' },
  // 🧭 item 446: resposta de crm/acquisition/origin (ou null) e se carrega
  origem: { type: Object, default: null },
  origemCarregando: { type: Boolean, default: false },
});

// cores do painel lateral (ele vai para o body, fora do .p3)
const VARS_PAINEL = {
  '--cv': '#2563eb',
  '--cv-rgb': '37 99 235',
  '--cv-destaque': '#1d4ed8',
};

const n = v =>
  v === null || v === undefined ? '—' : Number(v).toLocaleString('pt-BR');
const tv = v => textoVariacao(v);

const idTitulo = computed(() => `p3n-bloco-${props.bloco.key}`);
const extras = t => ({
  leadValues: t.contexto || [],
  leadLabels: props.journey?.contexto?.rotulos || [],
  leadWeekends: props.journey?.contexto?.fins_de_semana || [],
  weekends: props.journey?.fins_de_semana || [],
  partial: !!props.journey?.parcial,
});

// ── o detalhe: { tipo: 'etapa', chave } | { tipo: 'bloco' } ──
const aberto = ref(null);
let gatilho = null;
const abrir = (alvo, ev) => {
  gatilho = ev?.currentTarget || null;
  aberto.value = alvo;
};
const fechar = async () => {
  aberto.value = null;
  await nextTick();
  gatilho?.focus();
  gatilho = null;
};
const tileAberto = computed(() =>
  aberto.value?.tipo === 'etapa'
    ? props.bloco.tiles.find(t => t.chave === aberto.value.chave) || null
    : null
);
const gaveta = computed(() =>
  tileAberto.value
    ? montarGaveta(props.journey, props.bloco, tileAberto.value.chave)
    : null
);
const painelTitulo = computed(() =>
  tileAberto.value
    ? tileAberto.value.rotulo
    : `${props.bloco.de} → ${props.bloco.para}`
);
const painelValor = computed(() => {
  if (!aberto.value) return '';
  return tileAberto.value
    ? n(tileAberto.value.valor)
    : formatarTaxa(props.bloco.principal.atual);
});
const painelVar = computed(() => {
  if (!aberto.value) return null;
  return tileAberto.value
    ? tileAberto.value.variacao
    : props.bloco.principal.variacao;
});
const painelSub = computed(() => {
  if (!aberto.value) return '';
  const t = tileAberto.value;
  if (t)
    return t.ausente ? 'sem dados' : `${t.medida} · antes ${n(t.anterior)}`;
  return `${props.bloco.principal.frase} · antes ${formatarTaxa(
    props.bloco.principal.anterior
  )}`;
});
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <section class="p3-vidro p3-vidro-pad p3n-bloco" :aria-labelledby="idTitulo">
    <h3 :id="idTitulo" class="p3n-bloco-titulo">
      <span>{{ bloco.de }}</span>
      <span class="i-lucide-arrow-right p3n-bloco-seta" aria-hidden="true" />
      <span class="sr-only">até</span>
      <span>{{ bloco.para }}</span>
    </h3>

    <div class="p3-duo p3-duo-3-2">
      <div class="p3n-esq">
        <div class="p3-quatro">
          <button
            v-for="t in bloco.tiles"
            :key="t.chave"
            type="button"
            class="p3-etapa p3n-etapa"
            :class="{
              'p3-etapa-on':
                aberto?.tipo === 'etapa' && aberto.chave === t.chave,
            }"
            :title="t.formula"
            @click="abrir({ tipo: 'etapa', chave: t.chave }, $event)"
          >
            <span class="p3n-etapa-topo">
              <span class="p3-etapa-n">{{ t.n }}</span>
              <span
                v-if="!t.ausente"
                class="p3-var"
                :class="tv(t.variacao).classe"
              >
                <span :class="tv(t.variacao).icone" aria-hidden="true" />
                {{ tv(t.variacao).texto }}
              </span>
            </span>
            <span class="p3n-etapa-rotulo">{{ t.rotulo }}</span>
            <span class="p3n-etapa-corpo">
              <span class="p3n-etapa-numero">
                <span class="p3-num p3n-etapa-num">{{ n(t.valor) }}</span>
                <span class="p3n-etapa-medida">
                  {{ t.ausente ? 'sem dados' : t.medida }}
                </span>
              </span>
              <span v-if="!t.ausente && t.serie.length" class="p3n-spark">
                <CompareLine
                  :values="t.serie"
                  :prev-values="t.serieAnterior"
                  :labels="journey?.rotulos || []"
                  :prev-labels="journey?.rotulos_anterior || []"
                  v-bind="extras(t)"
                  :height="64"
                  :legend="false"
                  :good-when-up="t.bomQuandoSobe"
                  :axis-headroom="1.1"
                  color="#3b82f6"
                  bare
                />
              </span>
            </span>
          </button>
        </div>
        <p v-if="rodape" class="p3n-rodape">{{ rodape }}</p>
      </div>

      <button
        type="button"
        class="p3-conv p3n-conv"
        :title="bloco.nota"
        @click="abrir({ tipo: 'bloco' }, $event)"
      >
        <span class="p3n-conv-rotulo">Conversão do bloco</span>
        <span v-if="bloco.principal.atual === null" class="p3-sem-base">
          Sem base ainda
        </span>
        <span v-else class="p3-num p3-num-g">
          {{ formatarTaxa(bloco.principal.atual) }}
        </span>
        <span class="p3n-conv-frase">{{ bloco.principal.frase }}</span>
        <span class="p3n-conv-antes">
          <span>antes {{ formatarTaxa(bloco.principal.anterior) }}</span>
          <span class="p3-var" :class="tv(bloco.principal.variacao).classe">
            <span
              :class="tv(bloco.principal.variacao).icone"
              aria-hidden="true"
            />
            {{ tv(bloco.principal.variacao).texto }}
          </span>
        </span>
        <span class="p3n-conv-passos">
          <span
            v-for="p in bloco.passos"
            :key="`${p.de}-${p.para}`"
            class="p3-conv-linha"
          >
            <span>{{ p.rotulo }}</span>
            <strong>{{ formatarTaxa(p.atual) }}</strong>
          </span>
        </span>
        <span class="p3n-conv-abrir">
          Ver o funil
          <span class="i-lucide-chevron-right" aria-hidden="true" />
        </span>
      </button>
    </div>

    <CvPainelLateral
      :aberto="!!aberto"
      :titulo="painelTitulo"
      :valor="painelValor"
      :vars="VARS_PAINEL"
      :largura="560"
      @fechar="fechar"
    >
      <template #cabecalho>
        <p v-if="painelSub" class="p3n-painel-sub">{{ painelSub }}</p>
        <span
          v-if="painelVar"
          class="p3n-painel-var"
          :class="`p3n-painel-var-${painelVar.sentido}`"
        >
          <span :class="tv(painelVar).icone" aria-hidden="true" />
          {{ tv(painelVar).texto }}
        </span>
      </template>
      <P3Detalhe
        v-if="aberto"
        :journey="journey"
        :tile="tileAberto"
        :gaveta="gaveta"
        :bloco="tileAberto ? null : bloco"
        :bloco-key="bloco.key"
        :origem="origem"
        :origem-carregando="origemCarregando"
      />
    </CvPainelLateral>
  </section>
</template>

<style scoped>
.p3n-bloco-titulo {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 4px 10px;
  margin: 0 0 24px;
  font-size: clamp(1.15rem, 1rem + 0.6vw, 1.45rem);
  line-height: 1.2;
  font-weight: 700;
  letter-spacing: -0.015em;
  color: var(--p3-tinta);
}
.p3n-bloco-seta {
  flex: none;
  font-size: 1.1em;
  color: var(--p3-azul);
}
.p3n-esq {
  display: flex;
  flex-direction: column;
  gap: 14px;
  min-width: 0;
}
.p3n-etapa {
  min-width: 0;
  font: inherit;
  color: inherit;
}
.p3n-etapa-topo {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 6px;
}
.p3n-etapa-rotulo {
  font-size: 0.82rem;
  font-weight: 600;
  line-height: 1.3;
  color: var(--p3-tinta-2);
  overflow-wrap: anywhere;
}
.p3n-etapa-medida {
  font-size: 0.72rem;
  line-height: 1.3;
  color: var(--p3-tinta-2);
}
/* número + linha: empilhados no cartão estreito; lado a lado (a linha com
   ~metade da largura e 64px de altura) quando cabe */
.p3n-etapa-corpo {
  display: flex;
  flex-direction: column;
  gap: 8px;
  min-width: 0;
}
.p3n-etapa-numero {
  display: flex;
  flex-direction: column;
  gap: 6px;
  min-width: 0;
}
.p3n-spark {
  display: block;
  min-width: 0;
  overflow: hidden;
}
@container (min-width: 230px) {
  .p3n-etapa-corpo {
    flex-direction: row;
    align-items: center;
    gap: 12px;
  }
  .p3n-etapa-numero {
    flex: 1 0 auto;
  }
  .p3n-spark {
    flex: 0 1 52%;
    min-width: 96px;
  }
  /* o número divide o cartão com a linha: encolhe um pouco, nunca corta */
  .p3-raiz .p3n-etapa-num.p3-num {
    font-size: clamp(1.4rem, 13cqi, 2.3rem);
  }
}
.p3n-spark :deep(svg) {
  max-width: 100%;
}
.p3n-rodape {
  margin: 0;
  font-size: 0.82rem;
  line-height: 1.4;
  color: var(--p3-tinta-2);
}
/* o cartão das conversões: um botão do tamanho da coluna */
.p3n-conv {
  width: 100%;
  height: 100%;
  min-width: 0;
  font: inherit;
  text-align: left;
  cursor: pointer;
  transition: transform 0.15s ease;
}
.p3n-conv:hover {
  transform: translateY(-2px);
}
.p3-raiz .p3n-conv.p3-conv:focus-visible {
  outline: 2px solid #fff;
  outline-offset: 3px;
}
.p3n-conv-rotulo,
.p3n-conv-antes,
.p3n-conv-abrir {
  font-size: 0.8rem;
  font-weight: 600;
  color: rgba(255, 255, 255, 0.82);
}
.p3n-conv-frase {
  margin-top: -6px;
  font-size: 0.95rem;
  font-weight: 600;
  line-height: 1.3;
  overflow-wrap: anywhere;
}
.p3n-conv-antes {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 4px 12px;
}
.p3-conv.p3n-conv .p3-var.p3-var-igual {
  color: rgba(255, 255, 255, 0.82);
}
.p3n-conv-passos {
  display: flex;
  flex-direction: column;
  gap: 10px;
}
.p3n-conv-passos .p3-conv-linha > span {
  min-width: 0;
  overflow-wrap: anywhere;
}
.p3n-conv-abrir {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  margin-top: auto;
}
/* cabeçalho do painel lateral (fora do .p3: cores do guia) */
.p3n-painel-sub {
  margin: 4px 0 0;
  font-size: 13px;
  line-height: 18px;
  color: var(--g-texto-3, #6b7280);
}
.p3n-painel-var {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  margin-top: 6px;
  font-size: 13px;
  font-weight: 700;
  color: var(--g-texto-3, #6b7280);
}
.p3n-painel-var-sobe {
  color: #1d4ed8;
}
.p3n-painel-var-desce {
  color: #c2410c;
}
:global(.dark .p3n-painel-var-sobe) {
  color: #93c5fd;
}
:global(.dark .p3n-painel-var-desce) {
  color: #fdba74;
}
@media (prefers-reduced-motion: reduce) {
  .p3n-conv {
    transition: none;
  }
  .p3n-conv:hover {
    transform: none;
  }
}
</style>
