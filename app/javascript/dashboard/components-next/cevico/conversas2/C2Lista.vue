<script setup>
// ✨ CONVERSAS 2.0 (item 439) — a lista da 3ª faixa (à esquerda).
// Chavinha das filas (Para você | IA cuidando | Em follow-up | Encerradas |
// Agendaram), "Vistos" e temperatura dentro de "Para você", a pílula do
// recorte que veio do mapa e os cards (P3CardPaciente) numa coluna só.
// Só desenha: quem busca, marca e escolhe é a Conversas2Page.
import { computed } from 'vue';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import P3CardPaciente from 'dashboard/components-next/cevico/painel3/P3CardPaciente.vue';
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
    return `Nenhum ${TEMP_INFO[props.temp].rotulo.toLowerCase()} aqui.`;
  }
  if (trabalho.value) return 'Ninguém esperando você. Bom trabalho.';
  return 'Ninguém nesta fila.';
});

const temperaturaDaLinha = row =>
  TEMPERATURAS.includes(row.temperatura) ? row.temperatura : '';
// "sem atendimento" já ganha o selo laranja "Ninguém respondeu": a pílula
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
  <div class="flex flex-col gap-4 min-w-0">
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
          <template v-if="row.fila === 'sem_atendimento'" #selo>
            <span class="p3-pilula p3-pilula-temp p3-quente self-start">
              <span class="i-lucide-triangle-alert" aria-hidden="true" />
              Ninguém respondeu
            </span>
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
</template>

<style scoped>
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
