<script setup>
// ☀️🚦 CONVERSAS 2.0 da LIFE (01/12/2026) — o RESUMO do período em DOIS
// blocos, no molde do item 442 da CEVICO (C2Resumo):
//   Esquerda (vidro de contraste): ATENDIDAS — o anel com a % e "N de M";
//     embaixo, "Como foi atendido" em lista (ícone, palavra, número, barra).
//   Direita (vidro): CLIENTES DA CASA no período (quem já fechou) com "X% só
//     com a IA" e UMA frase curta tirada dos dados.
// Os números vêm de GET crm/life_triage?parte=numeros (régua de período).
import { computed } from 'vue';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import {
  formatar,
  fraseDoAgora,
  numero,
  partesAtendimento,
  pctInteiro,
} from 'dashboard/helper/lifeConversas2';

const props = defineProps({
  // payload de GET crm/triage?parte=numeros
  numeros: { type: Object, default: null },
  carregando: { type: Boolean, default: false },
  falhou: { type: Boolean, default: false },
  // as linhas de trabalho da LISTA (quem espera agora)
  rows: { type: Array, default: () => [] },
});

const emit = defineEmits(['ir', 'tentar']);

const total = computed(() => numero(props.numeros?.total));
const resumo = computed(() => props.numeros?.resumo || {});
const atendidas = computed(() => numero(resumo.value.atendidas));
const pctAtendido = computed(() => pctInteiro(resumo.value.pct_atendido));
const tudoAtendido = computed(
  () => total.value > 0 && numero(resumo.value.sem_atendimento) === 0
);
const partes = computed(() => partesAtendimento(resumo.value));

const fecharam = computed(() => props.numeros?.fecharam || {});
const totalFechou = computed(() => numero(fecharam.value.total));
const pctSoIa = computed(() => pctInteiro(fecharam.value.pct_so_ia));

const insight = computed(() => fraseDoAgora(props.rows));

const cortado = computed(() => props.numeros?.periodo?.cortado === true);
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <div v-if="!numeros && carregando" class="p3-duo" aria-busy="true">
    <SkeletonPiece variant="block" class="h-72" :order="1" />
    <SkeletonPiece variant="block" class="h-72" :order="2" />
  </div>

  <div
    v-else-if="!numeros && falhou"
    class="p3-vidro p3-vidro-pad flex flex-wrap items-center gap-3"
  >
    <p class="p3-sub m-0">Não consegui carregar os números.</p>
    <button type="button" class="p3-botao" @click="emit('tentar')">
      <span class="i-lucide-refresh-cw" aria-hidden="true" />
      Tentar de novo
    </button>
  </div>

  <div
    v-else-if="numeros"
    class="p3-duo l2-resumo"
    :class="{ 'l2-resumo-atualizando': carregando }"
  >
    <!-- esquerda: atendidas + como foi atendido -->
    <section
      class="p3-vidro p3-vidro-fundo p3-vidro-pad flex flex-col gap-6 min-w-0"
      aria-labelledby="l2-atendidas"
    >
      <h2 id="l2-atendidas" class="p3-rotulo l2-rotulo m-0">
        <span class="i-lucide-circle-check-big" aria-hidden="true" />
        Atendidas
      </h2>

      <p v-if="!total" class="p3-sem-base m-0">Sem conversas no período</p>
      <div v-else class="flex flex-wrap items-center gap-5">
        <div
          class="p3-anel l2-anel"
          :style="{ '--p3-p': pctAtendido }"
          role="img"
          :aria-label="`${pctAtendido}% atendidas`"
        >
          <span class="l2-anel-num">{{ pctAtendido }}%</span>
        </div>
        <div class="flex flex-col gap-2 min-w-0">
          <p class="l2-de m-0">
            <strong class="tabular-nums">{{ formatar(atendidas) }}</strong>
            de
            <strong class="tabular-nums">{{ formatar(total) }}</strong>
          </p>
          <p v-if="tudoAtendido" class="l2-selo m-0">
            <span class="i-lucide-badge-check" aria-hidden="true" />
            Tudo atendido
          </p>
        </div>
      </div>

      <div v-if="total" class="flex flex-col gap-3">
        <p class="p3-rotulo m-0">Como foi atendido</p>
        <ul class="l2-jeitos">
          <li v-for="p in partes" :key="p.key">
            <component
              :is="p.fila ? 'button' : 'div'"
              :type="p.fila ? 'button' : undefined"
              class="l2-jeito"
              :class="[p.classe, p.fila ? 'l2-jeito-botao' : '']"
              :title="p.fila ? 'Ver na lista' : undefined"
              @click="p.fila && emit('ir', p.fila)"
            >
              <span class="l2-jeito-linha">
                <span
                  :class="p.icone"
                  class="l2-jeito-icone"
                  aria-hidden="true"
                />
                <span class="l2-jeito-nome">{{ p.rotulo }}</span>
                <strong class="l2-jeito-num tabular-nums">
                  {{ formatar(p.valor) }}
                </strong>
              </span>
              <span class="l2-barrinha" aria-hidden="true">
                <span
                  class="l2-barrinha-cheia"
                  :style="{ width: `${Math.max(p.valor ? 3 : 0, p.pct)}%` }"
                />
              </span>
            </component>
          </li>
        </ul>
      </div>
    </section>

    <!-- direita: clientes da casa + a frase do agora -->
    <section
      class="p3-vidro p3-vidro-pad flex flex-col gap-6 min-w-0"
      aria-labelledby="l2-insight"
    >
      <h2 id="l2-insight" class="p3-h3 l2-rotulo m-0">
        <span class="i-lucide-sparkles" aria-hidden="true" />
        Agora
      </h2>

      <div class="p3-cq flex flex-col gap-2">
        <p class="p3-rotulo l2-rotulo m-0">
          <span class="i-lucide-handshake" aria-hidden="true" />
          Clientes da casa no período
        </p>
        <p class="p3-num p3-num-g m-0">{{ formatar(totalFechou) }}</p>
        <p v-if="totalFechou" class="l2-so-ia m-0">
          <span class="i-lucide-bot" aria-hidden="true" />
          <strong class="tabular-nums">{{ pctSoIa }}%</strong>
          só com a IA
        </p>
      </div>

      <p v-if="insight" class="l2-insight m-0" aria-live="polite">
        <span :class="insight.icone" class="flex-none" aria-hidden="true" />
        <span>{{ insight.texto }}</span>
      </p>
      <p v-if="cortado" class="l2-cortado m-0">
        <span class="i-lucide-scissors" aria-hidden="true" />
        Números dos últimos 92 dias.
      </p>
    </section>
  </div>
</template>

<style scoped>
.l2-resumo {
  transition: opacity 0.2s ease;
}
.l2-resumo-atualizando {
  opacity: 0.7;
}
.l2-rotulo {
  display: inline-flex;
  align-items: center;
  gap: 8px;
}

/* o anel grande, com o fio azul-claro no vidro de contraste */
:global(.cv-page.p3 .l2-anel.p3-anel) {
  width: 136px;
  height: 136px;
  --p3-anel-cor: #7dd3fc;
}
:global(.cv-page.p3 .l2-anel.p3-anel::before) {
  inset: 13px;
}
.l2-anel-num {
  font-size: 2rem;
  font-weight: 800;
  letter-spacing: -0.03em;
  font-variant-numeric: tabular-nums;
  color: #1c1410;
}
:global(.dark .l2-anel-num) {
  color: #fff;
}
.l2-de {
  font-size: 1.35rem;
  line-height: 1.2;
  font-weight: 500;
}
.l2-selo {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  align-self: flex-start;
  padding: 3px 10px;
  border-radius: 9999px;
  font-size: 0.78rem;
  font-weight: 700;
  background: rgba(255, 255, 255, 0.16);
  border: 1px solid rgba(255, 255, 255, 0.34);
}

/* "Como foi atendido": uma linha por jeito, um embaixo do outro. Cores:
   azul, roxo, amarelo e laranja (nada de vermelho × verde) e cada uma com o SEU ícone e a palavra. O vidro de contraste é
   o mesmo marinho no claro e no escuro, por isso as cores não mudam. */
.l2-parte-ia {
  --l2-cor: #7dd3fc;
}
.l2-parte-gente {
  --l2-cor: #d8b4fe;
}
.l2-parte-espera {
  --l2-cor: #fde047;
}
.l2-parte-sem {
  --l2-cor: #fb923c;
}
.l2-jeitos {
  display: flex;
  flex-direction: column;
  gap: 6px;
  margin: 0;
  padding: 0;
  list-style: none;
}
.l2-jeito {
  display: flex;
  flex-direction: column;
  gap: 6px;
  width: 100%;
  padding: 8px 10px;
  border-radius: 14px;
  text-align: left;
  color: inherit;
}
.l2-jeito-linha {
  display: flex;
  align-items: center;
  gap: 8px;
  font-size: 0.92rem;
}
.l2-jeito-icone {
  flex: none;
  color: var(--l2-cor);
}
.l2-jeito-nome {
  min-width: 0;
}
.l2-jeito-num {
  margin-left: auto;
  padding-left: 8px;
  white-space: nowrap;
}
.l2-barrinha {
  display: block;
  height: 6px;
  border-radius: 9999px;
  background: rgba(255, 255, 255, 0.14);
  overflow: hidden;
}
.l2-barrinha-cheia {
  display: block;
  height: 100%;
  border-radius: inherit;
  background-color: var(--l2-cor);
}
/* "Sem atendimento" ainda leva listras, para não depender da cor */
.l2-parte-sem .l2-barrinha-cheia {
  background-image: repeating-linear-gradient(
    135deg,
    rgba(11, 26, 64, 0.35) 0 3px,
    transparent 3px 6px
  );
}
.l2-jeito-botao {
  cursor: pointer;
}
.l2-jeito-botao .l2-jeito-nome {
  text-decoration: underline;
  text-decoration-color: rgba(255, 255, 255, 0.35);
  text-underline-offset: 3px;
}
.l2-jeito-botao:hover {
  background: rgba(255, 255, 255, 0.1);
}
.l2-jeito-botao:focus-visible {
  outline: 2px solid #fff;
  outline-offset: 1px;
}

/* a frase do agora (vidro claro no claro, escuro no escuro) */
.l2-so-ia {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  font-size: 0.95rem;
  color: #1e40af;
}
:global(.dark .l2-so-ia) {
  color: #bfdbfe;
}
.l2-insight {
  display: flex;
  align-items: center;
  gap: 10px;
  margin-top: auto;
  padding: 12px 14px;
  border-radius: 16px;
  font-size: 1rem;
  font-weight: 600;
  line-height: 1.35;
  color: var(--p3-tinta);
  background: rgb(var(--p3-azul-rgb) / 0.07);
  border: 1px solid rgb(var(--p3-azul-rgb) / 0.16);
}
:global(.dark .l2-insight) {
  background: rgba(255, 255, 255, 0.05);
  border-color: rgba(255, 255, 255, 0.12);
}
.l2-cortado {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  font-size: 0.78rem;
  color: var(--p3-tinta-2);
}
</style>
