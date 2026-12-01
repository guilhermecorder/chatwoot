<script setup>
// ✨ CONVERSAS 2.0 (item 439) — 2ª faixa: "como a IA organizou todo mundo".
// O desenho dele: três colunas de vidro, Novo contato → Orçamento enviado →
// Agendou. Em cada coluna, o que aconteceu com quem está ali, em três
// grupinhos que dizem QUEM cuida (gente, a IA, já resolvido). Linha com zero
// fica apagadinha, mas fica (o mapa não muda de forma). Tocar numa linha
// filtra a lista (que agora fica ACIMA do mapa e a tela sobe até ela).
// Retorno de 30/11 ("as cores são uma ferramenta de orientação"): o mapa diz
// onde ela toca primeiro. VERDE = precisa de gente (toque primeiro, linha
// cheia e número grande); cor da IA (azul-violeta, robô) = a IA está
// cuidando, apagado, com fio AMARELO nas linhas para olhar depois; VERMELHO
// discreto = a IA resolveu (por último); azul da marca = quem agendou.
// Toda cor vem com ícone e palavra (um sócio é daltônico vermelho × verde).
import { computed } from 'vue';
import {
  formatar,
  gruposDaEtapa,
  mesmaLinha,
  numero,
} from 'dashboard/helper/cevicoConversas2';

const props = defineProps({
  etapas: { type: Array, default: () => [] },
  filtro: { type: Object, required: true },
});

const emit = defineEmits(['escolher']);

// ícone do título de cada grupo (a cor vem do `tom` do grupo; cor nunca
// sozinha: ícone + palavra)
const GRUPO_ICONE = {
  gente: 'i-lucide-hand',
  ia: 'i-lucide-bot',
  resolveu: 'i-lucide-circle-check',
  agendou: 'i-lucide-calendar-check',
};

// a legendinha de uma linha no topo do mapa
const LEGENDA = [
  { tom: 'verde', icone: 'i-lucide-hand', texto: 'Verde: toque primeiro' },
  { tom: 'amarelo', icone: 'i-lucide-hourglass', texto: 'Amarelo: depois' },
  {
    tom: 'vermelho',
    icone: 'i-lucide-circle-check',
    texto: 'Vermelho: por último',
  },
  { tom: 'ia', icone: 'i-lucide-bot', texto: 'IA cuidando' },
];

const colunas = computed(() =>
  props.etapas.map(etapa => ({
    key: etapa.key,
    label: etapa.label,
    total: numero(etapa.total),
    grupos: gruposDaEtapa(etapa),
  }))
);
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <section aria-labelledby="c2-mapa-titulo">
    <h2 id="c2-mapa-titulo" class="p3-titulo mb-3">
      Como a IA organizou
      <span class="p3-l2">Comece pelo verde.</span>
    </h2>

    <ul class="c2-legenda" aria-label="O que cada cor quer dizer">
      <li v-for="item in LEGENDA" :key="item.tom" :class="`c2-tom-${item.tom}`">
        <span class="c2-bola" aria-hidden="true" />
        <span :class="item.icone" class="c2-legenda-ic" aria-hidden="true" />
        {{ item.texto }}
      </li>
    </ul>

    <div class="c2-mapa">
      <template v-for="(coluna, i) in colunas" :key="coluna.key">
        <span v-if="i > 0" class="c2-seta" aria-hidden="true">
          <span class="i-lucide-arrow-right c2-seta-lado" />
          <span class="i-lucide-arrow-down c2-seta-baixo" />
        </span>
        <article
          class="p3-vidro c2-coluna"
          :aria-labelledby="`c2-etapa-${coluna.key}`"
        >
          <header class="p3-cq flex items-baseline justify-between gap-3">
            <h3 :id="`c2-etapa-${coluna.key}`" class="p3-h3 m-0">
              {{ coluna.label }}
            </h3>
            <p class="p3-num m-0">{{ formatar(coluna.total) }}</p>
          </header>

          <div
            v-for="grupo in coluna.grupos"
            :key="grupo.key"
            class="c2-grupo"
            :class="`c2-tom-${grupo.tom}`"
          >
            <p class="c2-grupo-titulo">
              <span :class="GRUPO_ICONE[grupo.key]" aria-hidden="true" />
              {{ grupo.titulo }}
            </p>
            <button
              v-for="linha in grupo.linhas"
              :key="`${linha.fila}-${linha.sub || ''}`"
              type="button"
              class="c2-linha"
              :class="{
                'c2-linha-zero': !linha.total,
                'c2-linha-depois': linha.depois,
              }"
              :aria-pressed="mesmaLinha(filtro, linha)"
              @click="emit('escolher', linha)"
            >
              <span
                :class="linha.icone"
                class="c2-linha-ic"
                aria-hidden="true"
              />
              <span class="c2-linha-nome">
                {{ linha.rotulo }}
                <span v-if="linha.depois" class="c2-depois c2-tom-amarelo">
                  depois
                </span>
              </span>
              <strong class="c2-linha-num tabular-nums">
                {{ formatar(linha.total) }}
              </strong>
            </button>
          </div>
        </article>
      </template>
    </div>
  </section>
</template>

<style scoped>
/* ── as cores de orientação (cada uma com ícone e palavra na tela) ── */
.c2-tom-verde {
  --c2-rgb: 13 148 136;
  --c2-letra: #0f766e;
}
.c2-tom-amarelo {
  --c2-rgb: 212 165 12;
  --c2-letra: #8a6a00;
}
.c2-tom-vermelho {
  --c2-rgb: 220 38 38;
  --c2-letra: #b91c1c;
}
.c2-tom-ia {
  --c2-rgb: 99 102 241;
  --c2-letra: #4338ca;
}
.c2-tom-marca {
  --c2-rgb: 37 99 235;
  --c2-letra: #1e40af;
}
:global(.dark .c2-tom-verde) {
  --c2-rgb: 20 184 166;
  --c2-letra: #5eead4;
}
:global(.dark .c2-tom-amarelo) {
  --c2-rgb: 232 190 22;
  --c2-letra: #fde68a;
}
:global(.dark .c2-tom-vermelho) {
  --c2-rgb: 239 68 68;
  --c2-letra: #fca5a5;
}
:global(.dark .c2-tom-ia) {
  --c2-rgb: 129 140 248;
  --c2-letra: #c7d2fe;
}
:global(.dark .c2-tom-marca) {
  --c2-rgb: 96 165 250;
  --c2-letra: #bfdbfe;
}

/* ── a legendinha (uma linha; quebra só se não couber) ── */
.c2-legenda {
  display: flex;
  flex-wrap: wrap;
  gap: 6px 16px;
  margin: 0 0 16px;
  padding: 0;
  list-style: none;
}
.c2-legenda li {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  font-size: 0.8rem;
  font-weight: 700;
  color: var(--c2-letra);
}
.c2-bola {
  width: 10px;
  height: 10px;
  border-radius: 9999px;
  background: rgb(var(--c2-rgb));
  box-shadow: 0 0 0 3px rgb(var(--c2-rgb) / 0.2);
}

/* empilhado no celular; três colunas com setas no computador */
.c2-mapa {
  display: grid;
  gap: 12px;
  grid-template-columns: minmax(0, 1fr);
  align-items: stretch;
}
@container p3 (min-width: 920px) {
  .c2-mapa {
    /* as colunas têm min-width: 0, então 1fr não estoura */
    grid-template-columns: 1fr auto 1fr auto 1fr;
    gap: 14px;
  }
}
.c2-seta {
  display: grid;
  place-items: center;
  font-size: 1.3rem;
  color: var(--p3-tinta-2);
}
.c2-seta-lado {
  display: none;
}
@container p3 (min-width: 920px) {
  .c2-seta-lado {
    display: inline-block;
  }
  .c2-seta-baixo {
    display: none;
  }
}
.c2-coluna {
  min-width: 0;
  display: flex;
  flex-direction: column;
  gap: 18px;
  padding: 22px;
}
.c2-grupo {
  display: flex;
  flex-direction: column;
  gap: 2px;
}
.c2-grupo-titulo {
  display: flex;
  align-items: center;
  gap: 6px;
  margin: 0 0 4px;
  font-size: 0.72rem;
  font-weight: 800;
  letter-spacing: 0.04em;
  text-transform: uppercase;
  color: var(--c2-letra);
}

/* ── a linha (base) ── */
.c2-linha {
  display: flex;
  align-items: center;
  gap: 10px;
  width: 100%;
  min-height: 40px;
  padding: 8px 10px;
  border-radius: 12px;
  border: 1px solid transparent;
  font-size: 0.88rem;
  text-align: left;
  color: var(--p3-tinta-2);
  cursor: pointer;
  transition:
    background 0.15s ease,
    border-color 0.15s ease,
    box-shadow 0.15s ease,
    transform 0.15s ease;
}
.c2-linha:hover {
  background: rgb(var(--c2-rgb) / 0.1);
}
.c2-linha-ic {
  flex: none;
  color: var(--c2-letra);
}
.c2-linha-nome {
  display: inline-flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 6px;
  min-width: 0;
  overflow-wrap: anywhere;
}
.c2-linha-num {
  margin-left: auto;
  padding-left: 8px;
  white-space: nowrap;
  font-size: 0.95rem;
  font-weight: 700;
}

/* VERDE (precisa de gente): o convite para tocar primeiro */
.c2-tom-verde {
  gap: 6px;
}
.c2-tom-verde .c2-linha {
  min-height: 52px;
  padding: 8px 12px;
  border: 1.5px solid rgb(var(--c2-rgb) / 0.55);
  background: rgb(var(--c2-rgb) / 0.12);
  color: var(--p3-tinta);
  font-weight: 700;
}
.c2-tom-verde .c2-linha:hover {
  background: rgb(var(--c2-rgb) / 0.2);
  border-color: rgb(var(--c2-rgb) / 0.9);
  transform: translateY(-1px);
  box-shadow: 0 10px 20px -14px rgb(var(--c2-rgb) / 0.9);
}
.c2-tom-verde .c2-linha-ic {
  display: grid;
  place-items: center;
  width: 30px;
  height: 30px;
  border-radius: 10px;
  color: #fff;
  background: rgb(var(--c2-rgb));
}
.c2-tom-verde .c2-linha-num {
  font-size: 1.6rem;
  font-weight: 800;
  line-height: 1;
  color: var(--c2-letra);
}
.c2-tom-verde .c2-linha-zero {
  border-style: dashed;
  background: rgb(var(--c2-rgb) / 0.04);
}

/* COR DA IA (a IA está cuidando): mais apagado, ela não precisa tocar */
.c2-tom-ia .c2-linha-ic {
  opacity: 0.85;
}
/* fio AMARELO: follow-up que talvez peça um olhar depois */
.c2-linha-depois {
  box-shadow: inset 3px 0 0 #e8be16;
  padding-left: 12px;
}
.c2-depois {
  padding: 1px 7px;
  border-radius: 9999px;
  font-size: 0.68rem;
  font-weight: 800;
  color: var(--c2-letra);
  background: rgb(var(--c2-rgb) / 0.18);
}

/* VERMELHO discreto (a IA resolveu): por último */
.c2-tom-vermelho .c2-linha {
  background: rgb(var(--c2-rgb) / 0.04);
}
.c2-tom-vermelho .c2-linha:hover {
  background: rgb(var(--c2-rgb) / 0.1);
}
.c2-tom-vermelho .c2-linha-num {
  color: var(--c2-letra);
}

/* AZUL DA MARCA (quem agendou): só para ver */
.c2-tom-marca .c2-linha {
  background: rgb(var(--c2-rgb) / 0.07);
}
.c2-tom-marca .c2-linha-num {
  font-size: 1.15rem;
  font-weight: 800;
  color: var(--c2-letra);
}

/* linha com 0: apagada (mas fica, o mapa não muda de forma) */
.c2-linha-zero {
  opacity: 0.45;
}

/* linha escolhida: contorno forte da própria cor */
.c2-linha[aria-pressed='true'] {
  opacity: 1;
  color: var(--p3-tinta);
  font-weight: 800;
  background: rgb(var(--c2-rgb) / 0.2);
  border-color: rgb(var(--c2-rgb));
  box-shadow:
    0 0 0 2px rgb(var(--c2-rgb)),
    0 10px 20px -14px rgb(var(--c2-rgb) / 0.9);
}
.c2-linha-depois[aria-pressed='true'] {
  box-shadow:
    inset 3px 0 0 #e8be16,
    0 0 0 2px rgb(var(--c2-rgb)),
    0 10px 20px -14px rgb(var(--c2-rgb) / 0.9);
}
@media (prefers-reduced-motion: reduce) {
  .c2-linha {
    transition: none;
  }
  .c2-tom-verde .c2-linha:hover {
    transform: none;
  }
}
</style>
