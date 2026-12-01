<script setup>
// ☀️🚦 CONVERSAS 2.0 da LIFE (01/12/2026) — a lista (à esquerda), no molde
// do C2Lista do item 439 da CEVICO. Chavinha das filas (Para você | IA
// cuidando | Em follow-up | Encerradas | Fecharam), temperatura e "Vistos"
// dentro de "Para você", a pílula do recorte que veio do mapa e os cards
// (L2Card) numa coluna só. As chavinhas ficam paradas em cima e SÓ os cards
// rolam, por dentro. Só desenha: quem busca, marca e escolhe é a
// LifeConversas2Page.
import { computed } from 'vue';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import L2Card from 'dashboard/components-next/cevico/conversas2life/L2Card.vue';
import { TEMPERATURAS, TEMP_INFO } from 'dashboard/helper/lifePainel3';
import { formatar } from 'dashboard/helper/lifeConversas2';

const props = defineProps({
  // [{ key, rotulo, icone, total }]
  abas: { type: Array, required: true },
  aba: { type: String, required: true },
  recorte: { type: String, default: '' },
  vistos: { type: Boolean, default: false },
  totalVistos: { type: Number, default: 0 },
  temp: { type: String, default: 'todos' },
  contagemTemp: {
    type: Object,
    default: () => ({ quente: 0, morno: 0, frio: 0 }),
  },
  linhas: { type: Array, default: () => [] },
  carregando: { type: Boolean, default: false },
  falhou: { type: Boolean, default: false },
  podeMais: { type: Boolean, default: false },
  carregandoMais: { type: Boolean, default: false },
  selecionadaId: { type: [Number, String], default: null },
  ocupadoId: { type: [Number, String], default: null },
  agora: { type: Date, required: true },
  podePessoa: { type: Boolean, default: false },
  nomeDoEspaco: { type: String, default: 'Central do cliente' },
});

const emit = defineEmits([
  'aba',
  'vistos',
  'temp',
  'limparRecorte',
  'selecionar',
  'abrir',
  'visto',
  'aberto',
  'copiar',
  'pessoa',
  'mais',
  'tentar',
]);

const trabalho = computed(() => props.aba === 'para_voce');

const VAZIO_TEMP = {
  quente: 'Nenhum quente agora.',
  morno: 'Nenhum morno agora.',
  frio: 'Nenhum frio agora.',
};
const textoVazio = computed(() => {
  if (trabalho.value && props.vistos) return 'Nenhuma conversa vista ainda.';
  if (trabalho.value && props.temp !== 'todos') return VAZIO_TEMP[props.temp];
  if (trabalho.value) return 'Ninguém esperando você. Bom trabalho.';
  return 'Ninguém nesta fila.';
});

// clique no corpo do card abre a conversa ao lado (os botões fazem o seu)
const cliqueNoCard = (row, event) => {
  if (event.target?.closest?.('button, a, [role="button"]')) return;
  emit('selecionar', row, event);
};
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <div class="l2-lista-raiz">
    <div class="p3-seg l2-abas" role="group" aria-label="Fila">
      <button
        v-for="a in abas"
        :key="a.key"
        type="button"
        class="p3-seg-item"
        :aria-pressed="aba === a.key"
        @click="emit('aba', a.key)"
      >
        <span :class="a.icone" aria-hidden="true" />
        {{ a.rotulo }}
        <b class="tabular-nums">{{ formatar(a.total) }}</b>
      </button>
    </div>

    <div v-if="trabalho" class="flex flex-wrap items-center gap-2">
      <div class="p3-seg" role="group" aria-label="Temperatura">
        <button
          type="button"
          class="p3-seg-item"
          :aria-pressed="temp === 'todos'"
          @click="emit('temp', 'todos')"
        >
          Todos
        </button>
        <button
          v-for="t in TEMPERATURAS"
          :key="t"
          type="button"
          class="p3-seg-item"
          :class="TEMP_INFO[t].classe"
          :aria-pressed="temp === t"
          @click="emit('temp', t)"
        >
          <span
            :class="TEMP_INFO[t].icone"
            class="l2-temp-ic"
            aria-hidden="true"
          />
          {{ TEMP_INFO[t].plural }}
          <b class="tabular-nums">{{ contagemTemp[t] }}</b>
        </button>
      </div>
      <div class="p3-seg">
        <button
          type="button"
          class="p3-seg-item"
          :aria-pressed="vistos"
          @click="emit('vistos', !vistos)"
        >
          <span class="i-lucide-eye" aria-hidden="true" />
          Vistos
          <b class="tabular-nums">{{ formatar(totalVistos) }}</b>
        </button>
      </div>
    </div>

    <p v-if="recorte" class="m-0">
      <button
        type="button"
        class="p3-pilula p3-ia l2-recorte"
        :aria-label="`Tirar o filtro ${recorte}`"
        @click="emit('limparRecorte')"
      >
        <span class="i-lucide-filter" aria-hidden="true" />
        {{ recorte }}
        <span class="i-lucide-x" aria-hidden="true" />
      </button>
    </p>

    <div class="l2-rolar">
      <div v-if="carregando" class="l2-cards" aria-busy="true">
        <SkeletonPiece
          v-for="i in 4"
          :key="i"
          variant="block"
          class="h-32"
          :order="i"
        />
      </div>
      <div v-else-if="falhou" class="l2-vazio">
        <p class="m-0">Não consegui carregar esta fila.</p>
        <button type="button" class="p3-botao" @click="emit('tentar')">
          <span class="i-lucide-refresh-cw" aria-hidden="true" />
          Tentar de novo
        </button>
      </div>
      <div v-else-if="!linhas.length" class="l2-vazio">
        <span class="i-lucide-badge-check text-3xl" aria-hidden="true" />
        <p class="m-0">{{ textoVazio }}</p>
      </div>
      <div v-else class="l2-cards">
        <div
          v-for="row in linhas"
          :key="row.conversation_id"
          class="l2-item"
          @click="cliqueNoCard(row, $event)"
        >
          <L2Card
            :row="row"
            :selecionado="selecionadaId === row.conversation_id"
            :ocupado="ocupadoId === row.conversation_id"
            :agora="agora"
            :pode-pessoa="podePessoa"
            :nome-do-espaco="nomeDoEspaco"
            @pessoa="emit('pessoa', row)"
            @responder="event => emit('selecionar', row, event)"
            @abrir="emit('abrir', row)"
            @visto="event => emit('visto', row, event)"
            @aberto="emit('aberto', row)"
            @copiar="emit('copiar', row)"
          />
        </div>

        <button
          v-if="podeMais"
          type="button"
          class="p3-botao self-center"
          :disabled="carregandoMais"
          @click="emit('mais')"
        >
          <span class="i-lucide-chevrons-down" aria-hidden="true" />
          Carregar mais
        </button>
      </div>
    </div>
  </div>
</template>

<style scoped>
/* coluna inteira: as chavinhas em cima, os cards rolando embaixo */
.l2-lista-raiz {
  display: flex;
  flex-direction: column;
  gap: 16px;
  min-width: 0;
  height: 100%;
  min-height: 0;
}
.l2-lista-raiz > :not(.l2-rolar) {
  flex: none;
}
/* só aqui rola; folga de 4 px para o contorno e a sombra dos cards não
   cortarem, e a barra fina e discreta (só aparece mais forte no mouse) */
.l2-rolar {
  flex: 1 1 auto;
  min-height: 0;
  overflow-y: auto;
  margin: -4px -10px -4px -4px;
  padding: 4px 10px 8px 4px;
  scrollbar-width: thin;
  scrollbar-color: rgb(var(--p3-azul-rgb) / 0.28) transparent;
}
.l2-rolar::-webkit-scrollbar {
  width: 6px;
}
.l2-rolar::-webkit-scrollbar-track {
  background: transparent;
}
.l2-rolar::-webkit-scrollbar-thumb {
  border-radius: 9999px;
  background: rgb(var(--p3-azul-rgb) / 0.24);
}
.l2-rolar:hover::-webkit-scrollbar-thumb {
  background: rgb(var(--p3-azul-rgb) / 0.45);
}
:global(.dark .l2-rolar) {
  scrollbar-color: rgba(255, 255, 255, 0.22) transparent;
}
:global(.dark .l2-rolar::-webkit-scrollbar-thumb) {
  background: rgba(255, 255, 255, 0.18);
}
:global(.dark .l2-rolar:hover::-webkit-scrollbar-thumb) {
  background: rgba(255, 255, 255, 0.36);
}
.l2-abas {
  align-self: flex-start;
}
.l2-temp-ic {
  color: var(--p3-t-letra);
}
/* uma coluna só: o card cabe inteiro, nome e número nunca cortam */
.l2-cards {
  display: grid;
  gap: 12px;
  grid-template-columns: minmax(0, 1fr);
}
.l2-item {
  cursor: pointer;
}
.l2-recorte {
  cursor: pointer;
  white-space: normal;
  text-align: left;
}
.l2-vazio {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 10px;
  padding: 40px 16px;
  text-align: center;
  font-size: 0.95rem;
  font-weight: 600;
  color: var(--p3-tinta-2);
}
</style>
