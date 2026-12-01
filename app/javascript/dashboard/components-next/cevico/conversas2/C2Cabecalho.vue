<script setup>
// ✨ CONVERSAS 2.0 (item 439) — o topo.
// 🔥 Item 445 (01/12/2026, ele: "prefiro um cabeçalho mais parecido com esse
// [o do Meu Painel 3]… na esquerda um tipo de informação, na direita outro";
// "coloque os números principais e bem pouca informação no cabeçalho";
// "comece primeiro pelos mais quentes"). Molde: P3Cabecalho, dois vidros.
//   Esquerda (vidro azul de contraste): o título, "Comece pelos mais
//     quentes." e os três números de AGORA (quentes · mornos · frios
//     esperando você). Cada número é um botão: filtra a lista por ele.
//   Direita (vidro claro):
//     • quem tem "Painel completo": a RÉGUA de período (a mesma do Meu
//       Painel, vestida de pílula do Painel 3) e três números do período
//       (conversas, atendidas, agendaram). A régua manda também nos números
//       lá de baixo;
//     • a equipe: o dia dela, sem período (vistos, esperando, sem resposta).
// Quando a triagem não carrega, a linha calma que a tela manda no slot.
import { computed } from 'vue';
import PeriodRuler from 'dashboard/components-next/cevico/PeriodRuler.vue';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import { TEMPERATURAS, TEMP_INFO } from 'dashboard/helper/cevicoPainel3';
import {
  PERIODO_EXTRAS,
  filaPorChave,
  formatar,
  numero,
  pctInteiro,
} from 'dashboard/helper/cevicoConversas2';

const props = defineProps({
  triagem: { type: Object, default: null },
  // { quente, morno, frio } das conversas em aberto esperando você
  contagemTemp: {
    type: Object,
    default: () => ({ quente: 0, morno: 0, frio: 0 }),
  },
  // 'todos' | 'quente' | 'morno' | 'frio' (o filtro da lista)
  temp: { type: String, default: 'todos' },
  painelCompleto: { type: Boolean, default: false },
  periodo: { type: Object, default: null },
  // payload de GET crm/triage?parte=numeros
  numeros: { type: Object, default: null },
  numCarregando: { type: Boolean, default: false },
  totalAbertos: { type: Number, default: 0 },
  totalVistos: { type: Number, default: 0 },
});

const emit = defineEmits(['temp', 'update:periodo']);

const iaDesligada = computed(() => props.triagem?.config?.ia_ligada === false);

const AGORA = computed(() =>
  TEMPERATURAS.map(t => ({
    key: t,
    rotulo: TEMP_INFO[t].plural,
    icone: TEMP_INFO[t].icone,
    classe: TEMP_INFO[t].classe,
    valor: formatar(props.contagemTemp?.[t]),
  }))
);
// tocar no número filtra; tocar de novo tira o filtro
const tocarTemp = key => emit('temp', props.temp === key ? 'todos' : key);

const semCarga = computed(() => props.numCarregando && !props.numeros);
const DIREITA = computed(() => {
  if (props.painelCompleto) {
    const n = props.numeros || {};
    return [
      {
        key: 'conversas',
        rotulo: 'Conversas',
        icone: 'i-lucide-messages-square',
        valor: formatar(numero(n.total)),
        titulo: 'Conversas da clínica CEVICO no período da régua.',
      },
      {
        key: 'atendidas',
        rotulo: 'Atendidas',
        icone: 'i-lucide-circle-check',
        valor: `${pctInteiro(n.resumo?.pct_atendido)}%`,
        titulo: 'Quantas tiveram resposta, da IA ou de uma pessoa.',
      },
      {
        key: 'agendaram',
        rotulo: 'Agendaram',
        icone: 'i-lucide-calendar-check',
        valor: formatar(numero(n.agendaram?.total)),
        titulo: 'Pessoas dessas conversas que marcaram a avaliação.',
      },
    ];
  }
  const filas = props.triagem?.filas || [];
  return [
    {
      key: 'vistos',
      rotulo: 'Vistos',
      icone: 'i-lucide-eye',
      valor: formatar(props.totalVistos),
      titulo: 'Conversas que você já marcou como vistas.',
    },
    {
      key: 'esperando',
      rotulo: 'Esperando',
      icone: 'i-lucide-hourglass',
      valor: formatar(props.totalAbertos),
      titulo: 'Conversas em aberto esperando você agora.',
    },
    {
      key: 'ninguem',
      rotulo: 'Sem resposta',
      icone: 'i-lucide-triangle-alert',
      valor: formatar(numero(filaPorChave(filas, 'sem_atendimento'))),
      titulo: 'Conversas em que ninguém respondeu ainda.',
    },
  ];
});
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <header aria-labelledby="c2-titulo">
    <div class="p3-duo c2-cab">
      <!-- esquerda: título + quentes · mornos · frios de agora -->
      <section class="p3-vidro p3-vidro-fundo p3-vidro-pad flex flex-col gap-6">
        <h1 id="c2-titulo" class="p3-titulo m-0">
          Conversas 2.0
          <span class="p3-l2">Comece pelos mais quentes.</span>
        </h1>
        <div class="flex flex-col gap-3 mt-auto">
          <p class="p3-rotulo m-0">Agora</p>
          <div v-if="!triagem" class="p3-tres">
            <SkeletonPiece
              v-for="i in 3"
              :key="i"
              variant="block"
              class="h-24"
              :order="i"
            />
          </div>
          <div v-else class="p3-tres">
            <button
              v-for="n in AGORA"
              :key="n.key"
              type="button"
              class="p3-lente c2-cab-temp flex flex-col gap-2"
              :class="n.classe"
              :aria-pressed="temp === n.key"
              :title="
                temp === n.key ? 'Mostrar todos' : `Mostrar só os ${n.rotulo}`
              "
              @click="tocarTemp(n.key)"
            >
              <span class="p3-rotulo inline-flex items-center gap-1.5">
                <span class="c2-cab-bola" aria-hidden="true">
                  <span :class="n.icone" />
                </span>
                {{ n.rotulo }}
              </span>
              <span class="p3-num">{{ n.valor }}</span>
            </button>
          </div>
        </div>
      </section>

      <!-- direita: régua + números do período (completo) ou o dia dela -->
      <section class="p3-vidro p3-vidro-pad flex flex-col gap-5">
        <div class="flex flex-col items-start gap-3">
          <h2 class="p3-h3 m-0">
            {{ painelCompleto ? 'No período' : 'Seu dia' }}
          </h2>
          <PeriodRuler
            v-if="painelCompleto"
            class="c2-cab-regua"
            :model-value="periodo"
            :extra-presets="PERIODO_EXTRAS"
            glass
            @update:model-value="v => emit('update:periodo', v)"
          />
        </div>
        <div class="p3-tres mt-auto">
          <div
            v-for="n in DIREITA"
            :key="n.key"
            class="c2-cab-num flex flex-col gap-2"
            :title="n.titulo"
          >
            <span class="p3-rotulo inline-flex items-center gap-1.5">
              <span :class="n.icone" class="c2-cab-num-ic" aria-hidden="true" />
              {{ n.rotulo }}
            </span>
            <SkeletonPiece
              v-if="painelCompleto && semCarga"
              variant="line"
              class="!h-8 w-16"
            />
            <span v-else class="p3-num c2-cab-valor">{{ n.valor }}</span>
          </div>
        </div>
      </section>
    </div>

    <slot v-if="!triagem" />
    <p v-if="iaDesligada" class="p3-dica mt-4">
      <span class="i-lucide-bot-off text-lg flex-none" aria-hidden="true" />
      A IA que atende está desligada. As conversas novas esperam por você.
    </p>
  </header>
</template>

<style scoped>
/* sempre três lado a lado (no celular também), sem sobrar um embaixo */
.cv-page.p3 .c2-cab .p3-tres {
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 8px;
}
@media (max-width: 639px) {
  .cv-page.p3 .c2-cab .p3-lente,
  .c2-cab-num {
    padding: 12px 10px;
    border-radius: 16px;
  }
  .cv-page.p3 .c2-cab .p3-rotulo {
    font-size: 0.68rem;
  }
  /* no celular a palavra basta nos números da direita (cabe inteira) */
  .c2-cab-num-ic {
    display: none;
  }
}
/* o ícone da temperatura numa bolinha branca: a cor (sempre com ícone e
   palavra) aparece mesmo em cima do azul */
.c2-cab-bola {
  display: inline-grid;
  place-items: center;
  width: 22px;
  height: 22px;
  border-radius: 9999px;
  font-size: 0.8rem;
  color: var(--p3-t);
  background: #fff;
}
/* a lente escolhida fica clara: é o filtro ligado */
.cv-page.p3 button.p3-lente.c2-cab-temp[aria-pressed='true'] {
  background: rgba(255, 255, 255, 0.95);
  border-color: #fff;
}
.cv-page.p3 .c2-cab-temp[aria-pressed='true'] .p3-rotulo,
.cv-page.p3 .c2-cab-temp[aria-pressed='true'] .p3-num {
  color: var(--p3-t-letra);
}
.cv-page.p3 .c2-cab-temp[aria-pressed='true'] .c2-cab-bola {
  color: #fff;
  background: var(--p3-t);
}
/* os números da direita: lente clara no vidro claro */
.c2-cab-num {
  border-radius: 20px;
  padding: 16px 18px;
  background: rgb(var(--p3-azul-rgb) / 0.06);
  border: 1px solid rgb(var(--p3-azul-rgb) / 0.14);
  container-type: inline-size;
}
:global(.dark .c2-cab-num) {
  background: rgba(255, 255, 255, 0.05);
  border-color: rgba(255, 255, 255, 0.12);
}
.c2-cab-valor {
  color: var(--p3-tinta);
}
/* a régua do Meu Painel vestida de pílula do Painel 3 (o mesmo .p3-seg) */
.c2-cab-regua:deep(.cv-seg) {
  gap: 4px;
  padding: 4px;
  border-radius: 18px;
  background: rgb(var(--p3-azul-rgb) / 0.08);
  border: 1px solid rgb(var(--p3-azul-rgb) / 0.16);
  box-shadow: none;
}
.c2-cab-regua:deep(.cv-seg-item) {
  height: 30px;
  padding: 0 12px;
  border-radius: 9999px;
  font-size: 0.76rem;
  font-weight: 700;
  color: var(--p3-tinta-2);
  background: transparent;
  box-shadow: none;
}
.c2-cab-regua:deep(.cv-seg-item:hover) {
  color: var(--p3-tinta);
}
.c2-cab-regua:deep(.cv-seg-item.cv-seg-on) {
  color: var(--p3-tinta);
  background: #fff;
  box-shadow:
    0 1px 2px rgba(11, 26, 64, 0.12),
    0 6px 12px -8px rgba(11, 26, 64, 0.4);
}
:global(.dark .c2-cab-regua .cv-seg) {
  background: rgba(255, 255, 255, 0.06) !important;
  border-color: rgba(255, 255, 255, 0.12) !important;
}
:global(.dark .c2-cab-regua .cv-seg-item.cv-seg-on) {
  color: #fff !important;
  background: rgba(255, 255, 255, 0.16) !important;
  box-shadow: none !important;
}
</style>
