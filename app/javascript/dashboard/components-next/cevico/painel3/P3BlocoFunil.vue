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
// 🔗 item 451 (02/12, ele: "subiu X% / caiu X%… isso não me interessa"; sobre
// este layout: "bonito, clean, organizado finalmente… não queria piorar
// isso"): o layout fica. Sai o selo subiu/caiu do canto de cada quadro e
// entram até duas pílulas com a CONVERSÃO daquela etapa ("61% dos
// contatos"); no cartão azul, o período anterior só como "antes 69%". No
// bloco da cirurgia, embaixo dos quadros, a faixa "Aconteceu no período"
// (atividade de qualquer turma, fora da conversão).
import { ref, computed, nextTick } from 'vue';
import CompareLine from 'dashboard/components-next/cevico/CompareLine.vue';
import CvPainelLateral from 'dashboard/components-next/cevico/guia/CvPainelLateral.vue';
import {
  formatarTaxa,
  montarGaveta,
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
const antesPrincipal = computed(() =>
  props.bloco.principal.anterior === null
    ? ''
    : `antes ${formatarTaxa(props.bloco.principal.anterior)}`
);
const temAtividade = computed(() => (props.bloco.atividade || []).length > 0);
const painelSub = computed(() => {
  if (!aberto.value) return '';
  const t = tileAberto.value;
  if (t) {
    if (t.ausente) return 'sem dados';
    return [t.medida, t.anterior === null ? '' : `antes ${n(t.anterior)}`]
      .filter(Boolean)
      .join(' · ');
  }
  return [props.bloco.principal.frase, antesPrincipal.value]
    .filter(Boolean)
    .join(' · ');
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
              <span v-if="t.pilulas.length" class="p3n-pilulas">
                <span v-for="p in t.pilulas" :key="p.chave" class="p3-taxa">
                  {{ p.texto }}
                </span>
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
        <span v-if="antesPrincipal" class="p3n-conv-antes">
          {{ antesPrincipal }}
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

    <!-- item 451: o que aconteceu no período, fora da conversão -->
    <div
      v-if="temAtividade"
      class="p3n-ativ"
      role="group"
      :aria-labelledby="`${idTitulo}-ativ`"
    >
      <p :id="`${idTitulo}-ativ`" class="p3n-ativ-titulo">
        <span class="i-lucide-calendar-check" aria-hidden="true" />
        Aconteceu no período
        <small>fora da conversão</small>
      </p>
      <div class="p3n-ativ-grade">
        <div
          v-for="a in bloco.atividade"
          :key="a.chave"
          class="p3n-ativ-item"
          :title="a.formula"
        >
          <span class="p3n-ativ-rot">{{ a.rotulo }}</span>
          <span class="p3n-ativ-corpo">
            <b class="p3n-ativ-num">{{ n(a.valor) }}</b>
            <span v-if="a.serie.length" class="p3n-ativ-spark">
              <CompareLine
                :values="a.serie"
                :prev-values="a.serieAnterior"
                :labels="journey?.rotulos || []"
                :prev-labels="journey?.rotulos_anterior || []"
                :weekends="journey?.fins_de_semana || []"
                :partial="!!journey?.parcial"
                :height="40"
                :legend="false"
                :axis-headroom="1.1"
                color="#3b82f6"
                bare
              />
            </span>
          </span>
          <small v-if="a.anterior !== null" class="p3n-ativ-antes">
            antes {{ n(a.anterior) }}
          </small>
        </div>
      </div>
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
  gap: 16px;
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
  align-items: flex-start;
  justify-content: space-between;
  gap: 6px;
  min-width: 0;
}
/* item 451: as pílulas de conversão (até duas), à direita do número */
.p3n-pilulas {
  display: flex;
  /* ocupa o resto da linha do número: duas pílulas empilham ao lado dele,
     sem empurrar o nome do quadro para baixo */
  flex: 1 1 0;
  flex-wrap: wrap;
  justify-content: flex-end;
  gap: 4px;
  min-width: 0;
}
/* quadro estreito (celular): a pílula quebra a linha em vez de estourar */
@container (max-width: 190px) {
  .p3n-pilulas {
    justify-content: flex-start;
  }
  .p3n-etapa .p3n-pilulas .p3-taxa {
    white-space: normal;
  }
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
  font-variant-numeric: tabular-nums;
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
/* item 451: "Aconteceu no período", uma faixa discreta separada por um fio:
   número + mini-linha por dia, sem cartão azul (não é conversão) */
.p3n-ativ {
  display: flex;
  flex-direction: column;
  gap: 14px;
  min-width: 0;
  margin-top: 24px;
  padding-top: 20px;
  border-top: 1px dashed rgb(var(--p3-azul-rgb, 37 99 235) / 0.22);
}
.p3n-ativ-titulo {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 4px 8px;
  margin: 0;
  font-size: 0.82rem;
  font-weight: 700;
  color: var(--p3-tinta);
}
.p3n-ativ-titulo small {
  font-size: 0.72rem;
  font-weight: 600;
  color: var(--p3-tinta-2);
}
.p3n-ativ-grade {
  display: grid;
  gap: 16px;
  grid-template-columns: repeat(auto-fit, minmax(min(100%, 180px), 1fr));
}
.p3n-ativ-item {
  display: flex;
  flex-direction: column;
  gap: 6px;
  min-width: 0;
  padding: 12px 14px;
  border-radius: 16px;
  background: rgb(var(--p3-azul-rgb, 37 99 235) / 0.04);
  border: 1px solid rgb(var(--p3-azul-rgb, 37 99 235) / 0.1);
}
.p3n-ativ-rot {
  font-size: 0.74rem;
  font-weight: 600;
  line-height: 1.25;
  color: var(--p3-tinta-2);
}
.p3n-ativ-corpo {
  display: flex;
  align-items: center;
  gap: 10px;
  min-width: 0;
}
.p3n-ativ-num {
  flex: none;
  font-size: 1.35rem;
  font-weight: 800;
  line-height: 1;
  letter-spacing: -0.02em;
  white-space: nowrap;
  font-variant-numeric: tabular-nums;
  color: var(--p3-tinta);
}
.p3n-ativ-spark {
  flex: 1 1 auto;
  min-width: 0;
  overflow: hidden;
}
.p3n-ativ-antes {
  font-size: 0.7rem;
  font-weight: 600;
  font-variant-numeric: tabular-nums;
  color: var(--p3-tinta-2);
}
:global(.dark .p3n-ativ) {
  border-top-color: rgb(255 255 255 / 0.14);
}
:global(.dark .p3n-ativ-item) {
  background: rgb(255 255 255 / 0.03);
  border-color: rgb(255 255 255 / 0.1);
}
/* cabeçalho do painel lateral (fora do .p3: cores do guia) */
.p3n-painel-sub {
  margin: 4px 0 0;
  font-size: 13px;
  line-height: 18px;
  color: var(--g-texto-3, #6b7280);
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
