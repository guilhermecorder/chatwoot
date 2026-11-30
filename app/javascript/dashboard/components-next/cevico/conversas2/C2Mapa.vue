<script setup>
// ✨ CONVERSAS 2.0 (item 439) — 2ª faixa: "como a IA organizou todo mundo".
// O desenho dele: três colunas de vidro, Novo contato → Orçamento enviado →
// Agendou. Em cada coluna, o que aconteceu com quem está ali, em três
// grupinhos que dizem QUEM cuida (gente, a IA, já resolvido). Linha com zero
// fica apagadinha, mas fica (o mapa não muda de forma). Tocar numa linha
// filtra a lista lá embaixo.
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

// ícone e cor do título de cada grupo (cor nunca sozinha: ícone + palavra)
const GRUPO_INFO = {
  gente: { icone: 'i-lucide-user-round', classe: 'p3-gente' },
  ia: { icone: 'i-lucide-bot', classe: 'p3-ia' },
  resolveu: { icone: 'i-lucide-circle-check', classe: '' },
  agendou: { icone: 'i-lucide-calendar-check', classe: 'p3-ia' },
};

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
    <h2 id="c2-mapa-titulo" class="p3-titulo mb-4">
      Como a IA organizou
      <span class="p3-l2">Toque numa linha para ver quem está ali.</span>
    </h2>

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
            :class="GRUPO_INFO[grupo.key]?.classe"
          >
            <p class="c2-grupo-titulo">
              <span :class="GRUPO_INFO[grupo.key]?.icone" aria-hidden="true" />
              {{ grupo.titulo }}
            </p>
            <button
              v-for="linha in grupo.linhas"
              :key="`${linha.fila}-${linha.sub || ''}`"
              type="button"
              class="c2-linha"
              :class="{ 'c2-linha-zero': !linha.total }"
              :aria-pressed="mesmaLinha(filtro, linha)"
              @click="emit('escolher', linha)"
            >
              <span
                :class="linha.icone"
                class="c2-linha-ic"
                aria-hidden="true"
              />
              <span class="c2-linha-nome">{{ linha.rotulo }}</span>
              <strong class="tabular-nums">{{ formatar(linha.total) }}</strong>
            </button>
          </div>
        </article>
      </template>
    </div>
  </section>
</template>

<style scoped>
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
  letter-spacing: 0.02em;
  color: var(--p3-m-letra, var(--p3-tinta-2));
}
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
  color: var(--p3-tinta);
  cursor: pointer;
  transition:
    background 0.15s ease,
    border-color 0.15s ease;
}
.c2-linha:hover {
  background: rgb(var(--p3-azul-rgb) / 0.08);
}
.c2-linha[aria-pressed='true'] {
  background: rgb(var(--p3-azul-rgb) / 0.12);
  border-color: var(--p3-azul);
  font-weight: 700;
}
:global(.dark .c2-linha:hover) {
  background: rgba(255, 255, 255, 0.07);
}
:global(.dark .c2-linha[aria-pressed='true']) {
  background: rgba(255, 255, 255, 0.12);
  border-color: #93c5fd;
}
.c2-linha-ic {
  flex: none;
  color: var(--p3-tinta-2);
}
.c2-linha-nome {
  min-width: 0;
  overflow-wrap: anywhere;
}
.c2-linha strong {
  margin-left: auto;
  padding-left: 8px;
  white-space: nowrap;
}
.c2-linha-zero {
  opacity: 0.5;
}
@media (prefers-reduced-motion: reduce) {
  .c2-linha {
    transition: none;
  }
}
</style>
