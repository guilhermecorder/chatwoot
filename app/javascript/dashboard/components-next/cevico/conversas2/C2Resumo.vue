<script setup>
// ✨ CONVERSAS 2.0 — o RESUMO em DOIS blocos (ajuste 442, retorno dele de
// 30/11 noite: "quero que fique parecido com o do meu painel 3, dividido em
// dois… uma informação por bloco; e se for ter duas, é uma embaixo da outra").
// Molde: o cabeçalho do Meu Painel 3 (P3Cabecalho), lado a lado no
// computador e um embaixo do outro no celular.
//   Esquerda (vidro azul de contraste): ATENDIDAS — o anel grande com a % e
//     "N de M"; embaixo, "Como foi atendido" em LISTA (ícone, palavra,
//     número e barrinha), uma linha por jeito.
//   Direita (vidro): INSIGHT DO DIA — "Agendaram N" grande com "X% só com a
//     IA" e UMA frase curta tirada dos dados (insightDoDia).
// Os números vêm do pedido dos números (régua de período, só CEVICO); a frase
// também olha a lista (o que está esperando AGORA).
import { computed } from 'vue';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import {
  formatar,
  insightDoDia,
  numero,
  partesAtendimento,
  pctInteiro,
} from 'dashboard/helper/cevicoConversas2';

const props = defineProps({
  // payload de GET crm/triage?parte=numeros
  numeros: { type: Object, default: null },
  carregando: { type: Boolean, default: false },
  falhou: { type: Boolean, default: false },
  // as filas da LISTA (agora) e quantos esperam você agora
  filas: { type: Array, default: () => [] },
  esperando: { type: Number, default: 0 },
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

const agendaram = computed(() => props.numeros?.agendaram || {});
const totalAgendou = computed(() => numero(agendaram.value.total));
const pctSoIa = computed(() => pctInteiro(agendaram.value.pct_so_ia));

const insight = computed(() =>
  insightDoDia({
    filas: props.filas,
    resumo: props.numeros?.resumo,
    esperando: props.esperando,
  })
);

const cortado = computed(() => props.numeros?.periodo?.cortado === true);
const foraOutraFase = computed(() => numero(props.numeros?.fora?.outra_fase));
const tituloTotal = computed(() =>
  foraOutraFase.value
    ? `${formatar(foraOutraFase.value)} de outras fases não entram aqui.`
    : undefined
);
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
    class="p3-duo c2-resumo"
    :class="{ 'c2-resumo-atualizando': carregando }"
  >
    <!-- esquerda: atendidas + como foi atendido -->
    <section
      class="p3-vidro p3-vidro-fundo p3-vidro-pad flex flex-col gap-6 min-w-0"
      aria-labelledby="c2-atendidas"
    >
      <h2 id="c2-atendidas" class="p3-rotulo c2-rotulo m-0">
        <span class="i-lucide-circle-check-big" aria-hidden="true" />
        Atendidas
      </h2>

      <p v-if="!total" class="p3-sem-base m-0">Sem conversas no período</p>
      <div v-else class="flex flex-wrap items-center gap-5">
        <div
          class="p3-anel c2-anel"
          :style="{ '--p3-p': pctAtendido }"
          role="img"
          :aria-label="`${pctAtendido}% atendidas`"
        >
          <span class="c2-anel-num">{{ pctAtendido }}%</span>
        </div>
        <div class="flex flex-col gap-2 min-w-0">
          <p class="c2-de m-0" :title="tituloTotal">
            <strong class="tabular-nums">{{ formatar(atendidas) }}</strong>
            de
            <strong class="tabular-nums">{{ formatar(total) }}</strong>
          </p>
          <p v-if="tudoAtendido" class="c2-selo m-0">
            <span class="i-lucide-badge-check" aria-hidden="true" />
            Tudo atendido
          </p>
        </div>
      </div>

      <div v-if="total" class="flex flex-col gap-3">
        <p class="p3-rotulo m-0">Como foi atendido</p>
        <ul class="c2-jeitos">
          <li v-for="p in partes" :key="p.key">
            <component
              :is="p.fila ? 'button' : 'div'"
              :type="p.fila ? 'button' : undefined"
              class="c2-jeito"
              :class="[p.classe, p.fila ? 'c2-jeito-botao' : '']"
              :title="p.fila ? 'Ver na lista' : undefined"
              @click="p.fila && emit('ir', p.fila)"
            >
              <span class="c2-jeito-linha">
                <span
                  :class="p.icone"
                  class="c2-jeito-icone"
                  aria-hidden="true"
                />
                <span class="c2-jeito-nome">{{ p.rotulo }}</span>
                <strong class="c2-jeito-num tabular-nums">
                  {{ formatar(p.valor) }}
                </strong>
              </span>
              <span class="c2-barrinha" aria-hidden="true">
                <span
                  class="c2-barrinha-cheia"
                  :style="{ width: `${Math.max(p.valor ? 3 : 0, p.pct)}%` }"
                />
              </span>
            </component>
          </li>
        </ul>
      </div>
    </section>

    <!-- direita: insight do dia -->
    <section
      class="p3-vidro p3-vidro-pad flex flex-col gap-6 min-w-0"
      aria-labelledby="c2-insight"
    >
      <h2 id="c2-insight" class="p3-h3 c2-rotulo m-0">
        <span class="i-lucide-sparkles" aria-hidden="true" />
        Insight do dia
      </h2>

      <div class="p3-cq flex flex-col gap-2">
        <p class="p3-rotulo c2-rotulo m-0">
          <span class="i-lucide-calendar-check" aria-hidden="true" />
          Agendaram
        </p>
        <p class="p3-num p3-num-g m-0">{{ formatar(totalAgendou) }}</p>
        <p v-if="totalAgendou" class="c2-so-ia m-0">
          <span class="i-lucide-bot" aria-hidden="true" />
          <strong class="tabular-nums">{{ pctSoIa }}%</strong>
          só com a IA
        </p>
      </div>

      <p v-if="insight" class="c2-insight m-0" aria-live="polite">
        <span :class="insight.icone" class="flex-none" aria-hidden="true" />
        <span>{{ insight.texto }}</span>
      </p>
      <p v-if="cortado" class="c2-cortado m-0">
        <span class="i-lucide-scissors" aria-hidden="true" />
        Números dos últimos 92 dias.
      </p>
    </section>
  </div>
</template>

<style scoped>
.c2-resumo {
  transition: opacity 0.2s ease;
}
.c2-resumo-atualizando {
  opacity: 0.7;
}
.c2-rotulo {
  display: inline-flex;
  align-items: center;
  gap: 8px;
}

/* o anel grande, com o fio azul-claro no vidro de contraste */
:global(.cv-page.p3 .c2-anel.p3-anel) {
  width: 136px;
  height: 136px;
  --p3-anel-cor: #7dd3fc;
}
:global(.cv-page.p3 .c2-anel.p3-anel::before) {
  inset: 13px;
}
.c2-anel-num {
  font-size: 2rem;
  font-weight: 800;
  letter-spacing: -0.03em;
  font-variant-numeric: tabular-nums;
  color: #0b1a40;
}
:global(.dark .c2-anel-num) {
  color: #fff;
}
.c2-de {
  font-size: 1.35rem;
  line-height: 1.2;
  font-weight: 500;
}
.c2-selo {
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
   azul, roxo, amarelo e laranja (nada de vermelho × verde; o Dr. Henrique é
   daltônico) e cada uma com o SEU ícone e a palavra. O vidro de contraste é
   o mesmo marinho no claro e no escuro, por isso as cores não mudam. */
.c2-parte-ia {
  --c2-cor: #7dd3fc;
}
.c2-parte-gente {
  --c2-cor: #d8b4fe;
}
.c2-parte-espera {
  --c2-cor: #fde047;
}
.c2-parte-sem {
  --c2-cor: #fb923c;
}
.c2-jeitos {
  display: flex;
  flex-direction: column;
  gap: 6px;
  margin: 0;
  padding: 0;
  list-style: none;
}
.c2-jeito {
  display: flex;
  flex-direction: column;
  gap: 6px;
  width: 100%;
  padding: 8px 10px;
  border-radius: 14px;
  text-align: left;
  color: inherit;
}
.c2-jeito-linha {
  display: flex;
  align-items: center;
  gap: 8px;
  font-size: 0.92rem;
}
.c2-jeito-icone {
  flex: none;
  color: var(--c2-cor);
}
.c2-jeito-nome {
  min-width: 0;
}
.c2-jeito-num {
  margin-left: auto;
  padding-left: 8px;
  white-space: nowrap;
}
.c2-barrinha {
  display: block;
  height: 6px;
  border-radius: 9999px;
  background: rgba(255, 255, 255, 0.14);
  overflow: hidden;
}
.c2-barrinha-cheia {
  display: block;
  height: 100%;
  border-radius: inherit;
  background-color: var(--c2-cor);
}
/* "Sem atendimento" ainda leva listras, para não depender da cor */
.c2-parte-sem .c2-barrinha-cheia {
  background-image: repeating-linear-gradient(
    135deg,
    rgba(11, 26, 64, 0.35) 0 3px,
    transparent 3px 6px
  );
}
.c2-jeito-botao {
  cursor: pointer;
}
.c2-jeito-botao .c2-jeito-nome {
  text-decoration: underline;
  text-decoration-color: rgba(255, 255, 255, 0.35);
  text-underline-offset: 3px;
}
.c2-jeito-botao:hover {
  background: rgba(255, 255, 255, 0.1);
}
.c2-jeito-botao:focus-visible {
  outline: 2px solid #fff;
  outline-offset: 1px;
}

/* insight do dia (vidro claro no claro, escuro no escuro) */
.c2-so-ia {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  font-size: 0.95rem;
  color: #1e40af;
}
:global(.dark .c2-so-ia) {
  color: #bfdbfe;
}
.c2-insight {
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
:global(.dark .c2-insight) {
  background: rgba(255, 255, 255, 0.05);
  border-color: rgba(255, 255, 255, 0.12);
}
.c2-cortado {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  font-size: 0.78rem;
  color: var(--p3-tinta-2);
}
</style>
