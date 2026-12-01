<script setup>
// ☀️🚦 CONVERSAS 2.0 da LIFE (01/12/2026) — "como a IA organizou todo mundo".
// O mapa do item 439 da CEVICO com as etapas da venda de energia solar:
// Novo contato → Orçamento enviado → Vistoria e proposta → Fechou. Em cada
// coluna, o que aconteceu com quem está ali, em grupos que dizem QUEM cuida
// (gente, a IA, já resolvido). Linha com zero fica apagada, mas fica (o mapa
// não muda de forma). Tocar numa linha filtra a lista, que fica acima.
// As cores dizem onde tocar primeiro, no padrão da temperatura da LIFE
// (01/12): VERMELHO = precisa de gente; cor da IA = a IA está cuidando;
// CINZA = já resolvido; azul = cliente da casa. Toda cor vem com ícone e
// palavra.
import { computed } from 'vue';
import {
  formatar,
  gruposDaEtapa,
  mesmaLinha,
  numero,
} from 'dashboard/helper/lifeConversas2';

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
  fechou: 'i-lucide-handshake',
};

// a legendinha de uma linha no topo do mapa
const LEGENDA = [
  {
    tom: 'primeiro',
    icone: 'i-lucide-hand',
    texto: 'Vermelho: toque primeiro',
  },
  { tom: 'amarelo', icone: 'i-lucide-hourglass', texto: 'Amarelo: depois' },
  { tom: 'ultimo', icone: 'i-lucide-circle-check', texto: 'Cinza: por último' },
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
  <section aria-labelledby="l2-mapa-titulo">
    <h2 id="l2-mapa-titulo" class="p3-titulo mb-3">
      Como a IA organizou
      <span class="p3-l2">Comece pelo vermelho.</span>
    </h2>

    <ul class="l2-legenda" aria-label="O que cada cor quer dizer">
      <li v-for="item in LEGENDA" :key="item.tom" :class="`l2-tom-${item.tom}`">
        <span class="l2-bola" aria-hidden="true" />
        <span :class="item.icone" class="l2-legenda-ic" aria-hidden="true" />
        {{ item.texto }}
      </li>
    </ul>

    <div class="l2-mapa">
      <template v-for="(coluna, i) in colunas" :key="coluna.key">
        <span v-if="i > 0" class="l2-seta" aria-hidden="true">
          <span class="i-lucide-arrow-right l2-seta-lado" />
          <span class="i-lucide-arrow-down l2-seta-baixo" />
        </span>
        <article
          class="p3-vidro l2-coluna"
          :aria-labelledby="`l2-etapa-${coluna.key}`"
        >
          <header class="p3-cq flex items-baseline justify-between gap-3">
            <h3 :id="`l2-etapa-${coluna.key}`" class="p3-h3 m-0">
              {{ coluna.label }}
            </h3>
            <p class="p3-num m-0">{{ formatar(coluna.total) }}</p>
          </header>

          <div
            v-for="grupo in coluna.grupos"
            :key="grupo.key"
            class="l2-grupo"
            :class="`l2-tom-${grupo.tom}`"
          >
            <p class="l2-grupo-titulo">
              <span :class="GRUPO_ICONE[grupo.key]" aria-hidden="true" />
              {{ grupo.titulo }}
            </p>
            <button
              v-for="linha in grupo.linhas"
              :key="`${linha.fila}-${linha.sub || ''}`"
              type="button"
              class="l2-linha"
              :class="{
                'l2-linha-zero': !linha.total,
                'l2-linha-depois': linha.depois,
              }"
              :aria-pressed="mesmaLinha(filtro, linha)"
              @click="emit('escolher', linha)"
            >
              <span
                :class="linha.icone"
                class="l2-linha-ic"
                aria-hidden="true"
              />
              <span class="l2-linha-nome">
                {{ linha.rotulo }}
                <span v-if="linha.depois" class="l2-depois l2-tom-amarelo">
                  depois
                </span>
              </span>
              <strong class="l2-linha-num tabular-nums">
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
.l2-tom-primeiro {
  --l2-rgb: 220 38 38;
  --l2-letra: #b91c1c;
}
.l2-tom-amarelo {
  --l2-rgb: 212 165 12;
  --l2-letra: #8a6a00;
}
.l2-tom-ultimo {
  --l2-rgb: 100 116 139;
  --l2-letra: #475569;
}
.l2-tom-ia {
  --l2-rgb: 99 102 241;
  --l2-letra: #4338ca;
}
.l2-tom-marca {
  --l2-rgb: 37 99 235;
  --l2-letra: #1e40af;
}
:global(.dark .l2-tom-primeiro) {
  --l2-rgb: 239 68 68;
  --l2-letra: #fca5a5;
}
:global(.dark .l2-tom-amarelo) {
  --l2-rgb: 232 190 22;
  --l2-letra: #fde68a;
}
:global(.dark .l2-tom-ultimo) {
  --l2-rgb: 148 163 184;
  --l2-letra: #cbd5e1;
}
:global(.dark .l2-tom-ia) {
  --l2-rgb: 129 140 248;
  --l2-letra: #c7d2fe;
}
:global(.dark .l2-tom-marca) {
  --l2-rgb: 96 165 250;
  --l2-letra: #bfdbfe;
}

/* ── a legendinha (uma linha; quebra só se não couber) ── */
.l2-legenda {
  display: flex;
  flex-wrap: wrap;
  gap: 6px 16px;
  margin: 0 0 16px;
  padding: 0;
  list-style: none;
}
.l2-legenda li {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  font-size: 0.8rem;
  font-weight: 700;
  color: var(--l2-letra);
}
.l2-bola {
  width: 10px;
  height: 10px;
  border-radius: 9999px;
  background: rgb(var(--l2-rgb));
  box-shadow: 0 0 0 3px rgb(var(--l2-rgb) / 0.2);
}

/* empilhado no celular; quatro colunas com setas no computador */
.l2-mapa {
  display: grid;
  gap: 12px;
  grid-template-columns: minmax(0, 1fr);
  align-items: stretch;
}
@container p3 (min-width: 1080px) {
  .l2-mapa {
    /* as colunas têm min-width: 0, então 1fr não estoura */
    grid-template-columns: 1fr auto 1fr auto 1fr auto 1fr;
    gap: 14px;
  }
}
.l2-seta {
  display: grid;
  place-items: center;
  font-size: 1.3rem;
  color: var(--p3-tinta-2);
}
.l2-seta-lado {
  display: none;
}
@container p3 (min-width: 1080px) {
  .l2-seta-lado {
    display: inline-block;
  }
  .l2-seta-baixo {
    display: none;
  }
}
.l2-coluna {
  min-width: 0;
  display: flex;
  flex-direction: column;
  gap: 18px;
  padding: 20px;
}
.l2-grupo {
  display: flex;
  flex-direction: column;
  gap: 2px;
}
.l2-grupo-titulo {
  display: flex;
  align-items: center;
  gap: 6px;
  margin: 0 0 4px;
  font-size: 0.72rem;
  font-weight: 800;
  letter-spacing: 0.04em;
  text-transform: uppercase;
  color: var(--l2-letra);
}

/* ── a linha (base) ── */
.l2-linha {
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
.l2-linha:hover {
  background: rgb(var(--l2-rgb) / 0.1);
}
.l2-linha-ic {
  flex: none;
  color: var(--l2-letra);
}
.l2-linha-nome {
  display: inline-flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 6px;
  min-width: 0;
  overflow-wrap: anywhere;
}
.l2-linha-num {
  margin-left: auto;
  padding-left: 8px;
  white-space: nowrap;
  font-size: 0.95rem;
  font-weight: 700;
}

/* VERMELHO (precisa de gente): o convite para tocar primeiro */
.l2-tom-primeiro {
  gap: 6px;
}
.l2-tom-primeiro .l2-linha {
  min-height: 52px;
  padding: 8px 12px;
  border: 1.5px solid rgb(var(--l2-rgb) / 0.55);
  background: rgb(var(--l2-rgb) / 0.12);
  color: var(--p3-tinta);
  font-weight: 700;
}
.l2-tom-primeiro .l2-linha:hover {
  background: rgb(var(--l2-rgb) / 0.2);
  border-color: rgb(var(--l2-rgb) / 0.9);
  transform: translateY(-1px);
  box-shadow: 0 10px 20px -14px rgb(var(--l2-rgb) / 0.9);
}
.l2-tom-primeiro .l2-linha-ic {
  display: grid;
  place-items: center;
  width: 30px;
  height: 30px;
  border-radius: 10px;
  color: #fff;
  background: rgb(var(--l2-rgb));
}
.l2-tom-primeiro .l2-linha-num {
  font-size: 1.6rem;
  font-weight: 800;
  line-height: 1;
  color: var(--l2-letra);
}
.l2-tom-primeiro .l2-linha-zero {
  border-style: dashed;
  background: rgb(var(--l2-rgb) / 0.04);
}

/* COR DA IA (a IA está cuidando): mais apagado, ela não precisa tocar */
.l2-tom-ia .l2-linha-ic {
  opacity: 0.85;
}
/* fio AMARELO: follow-up que talvez peça um olhar depois */
.l2-linha-depois {
  box-shadow: inset 3px 0 0 #e8be16;
  padding-left: 12px;
}
.l2-depois {
  padding: 1px 7px;
  border-radius: 9999px;
  font-size: 0.68rem;
  font-weight: 800;
  color: var(--l2-letra);
  background: rgb(var(--l2-rgb) / 0.18);
}

/* CINZA (já resolvido): por último */
.l2-tom-ultimo .l2-linha {
  background: rgb(var(--l2-rgb) / 0.04);
}
.l2-tom-ultimo .l2-linha:hover {
  background: rgb(var(--l2-rgb) / 0.1);
}
.l2-tom-ultimo .l2-linha-num {
  color: var(--l2-letra);
}

/* AZUL DA MARCA (cliente da casa): só para ver */
.l2-tom-marca .l2-linha {
  background: rgb(var(--l2-rgb) / 0.07);
}
.l2-tom-marca .l2-linha-num {
  font-size: 1.15rem;
  font-weight: 800;
  color: var(--l2-letra);
}

/* linha com 0: apagada (mas fica, o mapa não muda de forma) */
.l2-linha-zero {
  opacity: 0.45;
}

/* linha escolhida: contorno forte da própria cor */
.l2-linha[aria-pressed='true'] {
  opacity: 1;
  color: var(--p3-tinta);
  font-weight: 800;
  background: rgb(var(--l2-rgb) / 0.2);
  border-color: rgb(var(--l2-rgb));
  box-shadow:
    0 0 0 2px rgb(var(--l2-rgb)),
    0 10px 20px -14px rgb(var(--l2-rgb) / 0.9);
}
.l2-linha-depois[aria-pressed='true'] {
  box-shadow:
    inset 3px 0 0 #e8be16,
    0 0 0 2px rgb(var(--l2-rgb)),
    0 10px 20px -14px rgb(var(--l2-rgb) / 0.9);
}
@media (prefers-reduced-motion: reduce) {
  .l2-linha {
    transition: none;
  }
  .l2-tom-primeiro .l2-linha:hover {
    transform: none;
  }
}
</style>
