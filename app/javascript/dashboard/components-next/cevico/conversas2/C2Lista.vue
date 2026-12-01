<script setup>
// ✨ CONVERSAS 2.0 (item 439) — a lista da 3ª faixa (à esquerda).
// Chavinha das filas (Para você | IA cuidando | Em follow-up | Encerradas |
// Agendaram), "Vistos" e temperatura dentro de "Para você", a pílula do
// recorte que veio do mapa e os cards (P3CardPaciente) numa coluna só.
// Retorno de 30/11 ("a barra de scroll fica muito longa; dentro dessa coluna
// vai girando"): as chavinhas ficam paradas em cima e SÓ os cards rolam, por
// dentro, numa barra fina. A altura vem de quem usa (Conversas2Page).
// Só desenha: quem busca, marca e escolhe é a Conversas2Page.
import { computed } from 'vue';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import P3CardPaciente from 'dashboard/components-next/cevico/painel3/P3CardPaciente.vue';
import C2Crm from 'dashboard/components-next/cevico/conversas2/C2Crm.vue';
import { TEMPERATURAS, TEMP_INFO } from 'dashboard/helper/cevicoPainel3';
import {
  FILAS,
  ehDeTrabalho,
  estaAberta,
  formatar,
  metaDaLinha,
} from 'dashboard/helper/cevicoConversas2';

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
  'mais',
  'tentar',
]);

const trabalho = computed(() => props.aba === 'para_voce');

const textoVazio = computed(() => {
  if (trabalho.value && props.vistos) return 'Nenhuma conversa vista ainda.';
  if (trabalho.value && props.temp !== 'todos') {
    return TEMP_INFO[props.temp].vazio;
  }
  if (trabalho.value) return 'Ninguém esperando você. Bom trabalho.';
  return 'Ninguém nesta fila.';
});

const temperaturaDaLinha = row =>
  TEMPERATURAS.includes(row.temperatura) ? row.temperatura : '';
// "sem atendimento" já ganha o selo "Ninguém respondeu": a pílula
// mostra em que etapa a pessoa está, para não repetir a mesma frase
const ETAPA_CURTA = {
  novo_contato: 'Novo contato',
  orcamento: 'Orçamento enviado',
};
const pilulaDaLinha = row => {
  if (row.fila === 'sem_atendimento') return ETAPA_CURTA[row.etapa] || '';
  if (ehDeTrabalho(row.fila)) return '';
  return row.rotulo || FILAS[row.fila]?.rotulo || '';
};
const metaDe = row =>
  ehDeTrabalho(row.fila) ? '' : metaDaLinha(row, props.agora);

// o menu do botão direito: o mesmo jeito do kit, com as ações desta tela
const menuDe = row => event => [
  {
    label: 'Abrir aqui',
    icon: 'i-lucide-panel-right-open',
    action: () => emit('selecionar', row, event),
  },
  {
    label: 'Abrir em Conversas',
    icon: 'i-lucide-external-link',
    action: () => emit('abrir', row),
  },
  ...(ehDeTrabalho(row.fila)
    ? [
        estaAberta(row)
          ? {
              label: 'Marcar visto',
              icon: 'i-lucide-check',
              action: () => emit('visto', row, event),
            }
          : {
              label: 'Voltar para aberto',
              icon: 'i-lucide-undo-2',
              action: () => emit('aberto', row),
            },
        {
          label: 'Copiar mensagem sugerida',
          icon: 'i-lucide-copy',
          action: () => emit('copiar', row),
        },
      ]
    : []),
];

// clique no corpo do card abre a conversa ao lado (os botões fazem o seu)
const cliqueNoCard = (row, event) => {
  if (event.target?.closest?.('button, a, [role="button"]')) return;
  emit('selecionar', row, event);
};
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <div class="c2-lista-raiz">
    <div class="p3-seg c2-abas" role="group" aria-label="Fila">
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
            class="c2-temp-ic"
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
        class="p3-pilula p3-ia c2-recorte"
        :aria-label="`Tirar o filtro ${recorte}`"
        @click="emit('limparRecorte')"
      >
        <span class="i-lucide-filter" aria-hidden="true" />
        {{ recorte }}
        <span class="i-lucide-x" aria-hidden="true" />
      </button>
    </p>

    <div class="c2-rolar">
      <div v-if="carregando" class="c2-cards" aria-busy="true">
        <SkeletonPiece
          v-for="i in 4"
          :key="i"
          variant="block"
          class="h-32"
          :order="i"
        />
      </div>
      <div v-else-if="falhou" class="c2-vazio">
        <p class="m-0">Não consegui carregar esta fila.</p>
        <button type="button" class="p3-botao" @click="emit('tentar')">
          <span class="i-lucide-refresh-cw" aria-hidden="true" />
          Tentar de novo
        </button>
      </div>
      <div v-else-if="!linhas.length" class="c2-vazio">
        <span class="i-lucide-badge-check text-3xl" aria-hidden="true" />
        <p class="m-0">{{ textoVazio }}</p>
      </div>
      <div v-else class="c2-cards">
        <div
          v-for="row in linhas"
          :key="row.conversation_id"
          class="c2-item"
          @click="cliqueNoCard(row, $event)"
        >
          <P3CardPaciente
            :row="row"
            :temperatura="temperaturaDaLinha(row)"
            :ocupado="ocupadoId === row.conversation_id"
            :somente-leitura="!ehDeTrabalho(row.fila)"
            :selecionado="selecionadaId === row.conversation_id"
            :pilula="pilulaDaLinha(row)"
            :meta-texto="metaDe(row)"
            rotulo-principal="Abrir aqui"
            :menu-itens="menuDe(row)"
            @responder="event => emit('selecionar', row, event)"
            @abrir="emit('abrir', row)"
            @visto="event => emit('visto', row, event)"
            @copiar="emit('copiar', row)"
          >
            <!-- retorno de 30/11: a pílula vermelha dentro do card verde
                 confundia; agora é neutra e de alto contraste (escura no
                 claro, clara no escuro), com ícone de alerta -->
            <!-- item 445: a coluna do CRM e o responsável, sempre -->
            <template #selo>
              <span
                v-if="row.fila === 'sem_atendimento'"
                class="c2-alerta self-start"
              >
                <span class="i-lucide-triangle-alert" aria-hidden="true" />
                Ninguém respondeu
              </span>
              <C2Crm :row="row" />
            </template>
          </P3CardPaciente>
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
.c2-lista-raiz {
  display: flex;
  flex-direction: column;
  gap: 16px;
  min-width: 0;
  height: 100%;
  min-height: 0;
}
.c2-lista-raiz > :not(.c2-rolar) {
  flex: none;
}
/* só aqui rola; folga de 4 px para o contorno e a sombra dos cards não
   cortarem, e a barra fina e discreta (só aparece mais forte no mouse) */
.c2-rolar {
  flex: 1 1 auto;
  min-height: 0;
  overflow-y: auto;
  margin: -4px -10px -4px -4px;
  padding: 4px 10px 8px 4px;
  scrollbar-width: thin;
  scrollbar-color: rgb(var(--p3-azul-rgb) / 0.28) transparent;
}
.c2-rolar::-webkit-scrollbar {
  width: 6px;
}
.c2-rolar::-webkit-scrollbar-track {
  background: transparent;
}
.c2-rolar::-webkit-scrollbar-thumb {
  border-radius: 9999px;
  background: rgb(var(--p3-azul-rgb) / 0.24);
}
.c2-rolar:hover::-webkit-scrollbar-thumb {
  background: rgb(var(--p3-azul-rgb) / 0.45);
}
:global(.dark .c2-rolar) {
  scrollbar-color: rgba(255, 255, 255, 0.22) transparent;
}
:global(.dark .c2-rolar::-webkit-scrollbar-thumb) {
  background: rgba(255, 255, 255, 0.18);
}
:global(.dark .c2-rolar:hover::-webkit-scrollbar-thumb) {
  background: rgba(255, 255, 255, 0.36);
}
/* "Ninguém respondeu": neutra e forte, não briga com a cor do card */
.c2-alerta {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 4px 10px;
  border-radius: 9999px;
  font-size: 0.75rem;
  font-weight: 800;
  line-height: 1.2;
  color: #fff;
  background: var(--p3-tinta);
  box-shadow: 0 4px 10px -6px rgba(11, 26, 64, 0.7);
}
:global(.dark .c2-alerta) {
  color: #0b1a40;
  background: #f8fafc;
  box-shadow: none;
}
.c2-abas {
  align-self: flex-start;
}
.c2-temp-ic {
  color: var(--p3-t-letra);
}
/* uma coluna só: o card cabe inteiro, nome e número nunca cortam */
.c2-cards {
  display: grid;
  gap: 12px;
  grid-template-columns: minmax(0, 1fr);
}
.c2-item {
  cursor: pointer;
}
.c2-recorte {
  cursor: pointer;
  white-space: normal;
  text-align: left;
}
.c2-vazio {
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
