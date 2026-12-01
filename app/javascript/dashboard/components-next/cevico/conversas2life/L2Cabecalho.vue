<script setup>
// ☀️🚦 CONVERSAS 2.0 da LIFE (01/12/2026) — o CABEÇALHO em dois blocos, no
// molde do cabeçalho do Meu Painel 3. Pedido do Guilherme: "prefiro um
// cabeçalho mais parecido com esse… na esquerda um tipo de informação, na
// direita outro… Conversas 2.0, comece primeiro pelos mais quentes".
//   Esquerda (vidro de contraste): o título e QUEM ESPERA AGORA em três
//     lentes (quentes, mornos, frios). Tocar numa lente filtra a lista.
//   Direita (vidro): OS FILTROS que garantem o mais importante primeiro —
//     a etapa da venda e as chaves (perto de fechar, cliente escreveu por
//     último, a IA chamou, ninguém respondeu). Para quem tem o painel
//     completo, a régua de período (a mesma do Meu Painel) fica aqui em cima
//     e manda nos números lá de baixo.
// A lista NÃO tem filtro de data de propósito: quem espera há mais tempo não
// pode sumir da tela. A data já está na temperatura (quem esfriou é frio).
// Só desenha: quem filtra é a LifeConversas2Page.
import PeriodRuler from 'dashboard/components-next/cevico/PeriodRuler.vue';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import { TEMPERATURAS, TEMP_INFO } from 'dashboard/helper/lifePainel3';
import {
  ETAPAS_FILTRO,
  FILTROS_EXTRAS,
  formatar,
} from 'dashboard/helper/lifeConversas2';

defineProps({
  carregando: { type: Boolean, default: false },
  // { total, temperatura: { quente, morno, frio }, etapa: {…}, extras: {…} }
  contagem: { type: Object, default: null },
  temp: { type: String, default: 'todos' },
  etapa: { type: String, default: '' },
  extras: { type: Array, default: () => [] },
  temFiltro: { type: Boolean, default: false },
  iaDesligada: { type: Boolean, default: false },
  // a régua de período dos números (só para o painel completo)
  mostraPeriodo: { type: Boolean, default: false },
});

const emit = defineEmits(['temp', 'etapa', 'extra', 'limpar']);

const periodo = defineModel('periodo', { type: Object, default: null });

const ORDEM = {
  quente: 'toque primeiro',
  morno: 'depois',
  frio: 'por último',
};
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <header class="p3-duo l2-cab" aria-labelledby="l2-titulo">
    <!-- esquerda: o título e quem espera agora -->
    <section class="p3-vidro p3-vidro-fundo p3-vidro-pad flex flex-col gap-6">
      <h1 id="l2-titulo" class="p3-titulo m-0">
        Conversas 2.0
        <span class="p3-l2">Comece primeiro pelos mais quentes.</span>
      </h1>

      <slot />

      <div v-if="contagem || carregando" class="flex flex-col gap-3">
        <p class="p3-rotulo m-0">
          Esperando você agora
          <b v-if="contagem" class="tabular-nums">
            · {{ formatar(contagem.total) }}
          </b>
        </p>
        <div class="p3-tres">
          <button
            v-for="t in TEMPERATURAS"
            :key="t"
            type="button"
            class="p3-lente l2-lente flex flex-col gap-2"
            :class="TEMP_INFO[t].classe"
            :aria-pressed="temp === t"
            :title="`Ver só os ${TEMP_INFO[t].plural.toLowerCase()}`"
            @click="emit('temp', temp === t ? 'todos' : t)"
          >
            <span class="p3-rotulo inline-flex items-center gap-1.5">
              <span class="l2-lente-ic" aria-hidden="true">
                <span :class="TEMP_INFO[t].icone" />
              </span>
              {{ TEMP_INFO[t].plural }}
            </span>
            <SkeletonPiece v-if="!contagem" variant="line" class="!h-8 w-16" />
            <span v-else class="p3-num">
              {{ formatar(contagem.temperatura[t]) }}
            </span>
            <span class="l2-ordem">{{ ORDEM[t] }}</span>
          </button>
        </div>
      </div>

      <p v-if="iaDesligada" class="l2-aviso m-0">
        <span class="i-lucide-bot-off flex-none" aria-hidden="true" />
        A IA que atende está desligada agora. As conversas novas esperam por
        você.
      </p>
    </section>

    <!-- direita: os filtros (e a régua dos números) -->
    <section class="p3-vidro p3-vidro-pad flex flex-col gap-5">
      <div class="flex flex-wrap items-center justify-between gap-3">
        <h2 class="p3-h3 m-0">Filtros</h2>
        <button
          v-if="temFiltro"
          type="button"
          class="p3-botao"
          @click="emit('limpar')"
        >
          <span class="i-lucide-x" aria-hidden="true" />
          Limpar filtros
        </button>
      </div>

      <div class="flex flex-col gap-2">
        <p class="p3-rotulo m-0">Etapa da venda</p>
        <div class="p3-seg" role="group" aria-label="Etapa da venda">
          <button
            v-for="e in ETAPAS_FILTRO"
            :key="e.key || 'todas'"
            type="button"
            class="p3-seg-item"
            :aria-pressed="etapa === e.key"
            @click="emit('etapa', e.key)"
          >
            {{ e.rotulo }}
            <b v-if="contagem" class="tabular-nums">
              {{ formatar(contagem.etapa[e.key] || 0) }}
            </b>
          </button>
        </div>
      </div>

      <div class="flex flex-col gap-2">
        <p class="p3-rotulo m-0">Só quem</p>
        <div class="l2-chaves">
          <button
            v-for="f in FILTROS_EXTRAS"
            :key="f.key"
            type="button"
            class="p3-seg-item l2-chave"
            :title="f.dica"
            :aria-pressed="extras.includes(f.key)"
            @click="emit('extra', f.key)"
          >
            <span :class="f.icone" aria-hidden="true" />
            {{ f.rotulo }}
            <b v-if="contagem" class="tabular-nums">
              {{ formatar(contagem.extras[f.key] || 0) }}
            </b>
          </button>
        </div>
      </div>

      <div v-if="mostraPeriodo" class="cv-blue flex flex-col gap-2 mt-auto">
        <p class="p3-rotulo m-0">Período dos números</p>
        <PeriodRuler v-model="periodo" glass />
      </div>
    </section>
  </header>
</template>

<style scoped>
/* as lentes viram botões: a mesma lente do Meu Painel 3, com a cor da
   temperatura no ícone e contorno forte quando é o filtro ligado */
.cv-page.p3 .l2-lente {
  text-align: left;
  cursor: pointer;
  transition:
    transform 0.15s ease,
    box-shadow 0.15s ease,
    border-color 0.15s ease;
}
.cv-page.p3 .l2-lente:hover {
  transform: translateY(-1px);
}
.cv-page.p3 .l2-lente[aria-pressed='true'] {
  border-color: #fff;
  box-shadow:
    0 0 0 2px rgb(var(--p3-t-rgb)),
    inset 0 1px 0 rgba(255, 255, 255, 0.3);
}
.cv-page.p3 .l2-lente:focus-visible {
  outline: 2px solid #fff;
  outline-offset: 2px;
}
.l2-lente-ic {
  display: inline-grid;
  place-items: center;
  width: 22px;
  height: 22px;
  border-radius: 7px;
  color: #fff;
  background: rgb(var(--p3-t-rgb));
}
/* a xícara amarela precisa de letra escura para dar contraste */
.p3-morno .l2-lente-ic {
  color: #3a2a00;
}
.l2-ordem {
  font-size: 0.72rem;
  color: rgba(255, 255, 255, 0.8);
}
.l2-aviso {
  display: flex;
  align-items: flex-start;
  gap: 8px;
  font-size: 0.84rem;
  line-height: 1.35;
  color: rgba(255, 255, 255, 0.9);
}
/* as chaves de ligar e desligar: cada uma é um botão solto, na mesma
   aparência dos itens da chavinha de vidro */
.l2-chaves {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
}
.cv-page.p3 .l2-chaves .l2-chave {
  border: 1px solid rgb(var(--p3-azul-rgb) / 0.2);
  background: rgb(var(--p3-azul-rgb) / 0.05);
}
:global(.dark .cv-page.p3 .l2-chaves .l2-chave) {
  border-color: rgba(255, 255, 255, 0.14);
  background: rgba(255, 255, 255, 0.05);
}
@media (prefers-reduced-motion: reduce) {
  .cv-page.p3 .l2-lente {
    transition: none;
  }
  .cv-page.p3 .l2-lente:hover {
    transform: none;
  }
}
</style>
