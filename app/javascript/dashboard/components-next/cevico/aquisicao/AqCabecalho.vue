<script setup>
// 🧭 item 446 — MEU PAINEL · AQUISIÇÃO, o topo (molde P3Cabecalho: dois
// vidros lado a lado).
//   Esquerda (vidro azul de contraste): "Meu Painel" / "Aquisição" e os três
//     números do período (investido · agendamentos · custo por
//     agendamento), cada um com o "antes" (período anterior de mesmo
//     tamanho).
//   Direita: a régua de período (vestida de pílula do Painel 3) e "O que
//     importa observar": 3 a 5 linhas de GARGALO e OPORTUNIDADE tiradas dos
//     números (observacoes, helper/cevicoAquisicao.js), cada uma com ícone
//     + palavra + número (o Dr. Henrique é daltônico: nunca só a cor).
import { computed } from 'vue';
import PeriodRuler from 'dashboard/components-next/cevico/PeriodRuler.vue';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import {
  formatarDinheiro,
  formatarNumero,
  observacoes,
} from 'dashboard/helper/cevicoAquisicao';

const props = defineProps({
  board: { type: Object, default: null },
  carregando: { type: Boolean, default: false },
  periodo: { type: Object, default: null },
});

const emit = defineEmits(['update:periodo']);

const semCarga = computed(() => props.carregando && !props.board);

const NUMEROS = computed(() => {
  const t = props.board?.colunas?.total || {};
  const ag = t.etapas?.agendaram || {};
  return [
    {
      key: 'investido',
      rotulo: 'Investido',
      icone: 'i-lucide-wallet',
      valor: formatarDinheiro(t.investimento),
      antes: formatarDinheiro(t.investimento_anterior),
      titulo: 'Soma do que foi gasto em anúncios (Google e Meta) no período.',
    },
    {
      key: 'agendamentos',
      rotulo: 'Agendamentos',
      icone: 'i-lucide-calendar-check',
      valor: formatarNumero(ag.valor),
      antes: formatarNumero(ag.anterior),
      titulo:
        'Pessoas que agendaram a avaliação no período, de todas as fontes.',
    },
    {
      key: 'custo',
      rotulo: 'Custo/agend.',
      icone: 'i-lucide-target',
      valor: formatarDinheiro(t.custo_por?.agendaram),
      antes: null,
      titulo:
        'Quanto custou, em média, cada agendamento (investido ÷ agendamentos).',
    },
  ];
});

const linhas = computed(() => observacoes(props.board));
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <header class="p3-duo aq-cab" aria-labelledby="aq-titulo">
    <!-- esquerda: título + os três números do período -->
    <section class="p3-vidro p3-vidro-fundo p3-vidro-pad flex flex-col gap-6">
      <div class="flex flex-wrap items-start justify-between gap-4">
        <h1 id="aq-titulo" class="p3-titulo m-0 min-w-0 flex-1 basis-52">
          Meu Painel
          <span class="p3-l2">Aquisição</span>
        </h1>
        <router-link
          :to="{ name: 'inicio_home' }"
          class="p3-botao"
          title="Voltar ao Meu Painel"
        >
          <span class="i-lucide-arrow-left" aria-hidden="true" />
          Meu Painel
        </router-link>
      </div>
      <div class="flex flex-col gap-3 mt-auto">
        <p class="p3-rotulo m-0">No período</p>
        <div class="p3-tres">
          <div
            v-for="n in NUMEROS"
            :key="n.key"
            class="p3-lente flex flex-col gap-2"
            :title="n.titulo"
          >
            <span class="p3-rotulo inline-flex items-center gap-1.5">
              <span :class="n.icone" aria-hidden="true" />
              {{ n.rotulo }}
            </span>
            <SkeletonPiece v-if="semCarga" variant="line" class="!h-8 w-20" />
            <span v-else class="p3-num aq-cab-num">{{ n.valor }}</span>
            <span v-if="n.antes !== null" class="aq-cab-antes">
              antes {{ n.antes }}
            </span>
          </div>
        </div>
      </div>
    </section>

    <!-- direita: régua + o que importa observar -->
    <section class="p3-vidro p3-vidro-pad flex flex-col gap-5">
      <div class="flex flex-col items-start gap-3">
        <h2 class="p3-h3 m-0">O que importa observar</h2>
        <PeriodRuler
          class="aq-cab-regua"
          :model-value="periodo"
          glass
          @update:model-value="v => emit('update:periodo', v)"
        />
      </div>
      <div v-if="semCarga" class="flex flex-col gap-3">
        <SkeletonPiece
          v-for="i in 4"
          :key="i"
          variant="block"
          class="h-11"
          :order="i"
        />
      </div>
      <p v-else-if="!linhas.length" class="p3-sub m-0">
        Nada fora do normal no período.
      </p>
      <ul v-else class="aq-obs" aria-live="polite">
        <li
          v-for="o in linhas"
          :key="o.key"
          class="aq-obs-linha"
          :class="o.classe"
        >
          <span class="aq-obs-tipo">
            <span :class="o.icone" aria-hidden="true" />
            {{ o.palavra }}
          </span>
          <b class="aq-obs-num">{{ o.numero }}</b>
          <span class="aq-obs-texto">
            <span
              v-if="o.fonte"
              class="aq-obs-fonte"
              :style="{ background: o.fonte.cor }"
              :title="o.fonte.label"
              aria-hidden="true"
            >
              <span :class="o.fonte.icone" />
            </span>
            {{ o.texto }}
          </span>
        </li>
      </ul>
    </section>
  </header>
</template>

<style scoped>
.cv-page.p3 .aq-cab .p3-tres {
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 8px;
}
@media (max-width: 639px) {
  .cv-page.p3 .aq-cab .p3-lente {
    padding: 12px 10px;
    border-radius: 16px;
  }
  .cv-page.p3 .aq-cab .p3-rotulo {
    font-size: 0.68rem;
  }
}
.cv-page.p3 .aq-cab-num {
  font-size: clamp(1.15rem, 15cqi, 2.1rem);
  white-space: nowrap;
}
.aq-cab-antes {
  font-size: 0.72rem;
  font-variant-numeric: tabular-nums;
  color: rgba(255, 255, 255, 0.8);
}

/* ── O que importa observar: uma linha = tipo · número · frase curta ── */
.aq-obs {
  display: flex;
  flex-direction: column;
  gap: 8px;
  margin: 0;
  padding: 0;
  list-style: none;
}
.aq-obs-linha {
  --aq-o: #1d4ed8;
  --aq-o-rgb: 37 99 235;
  display: grid;
  grid-template-columns: auto auto minmax(0, 1fr);
  align-items: center;
  gap: 4px 12px;
  padding: 10px 12px;
  border-radius: 16px;
  background: rgb(var(--aq-o-rgb) / 0.07);
  border: 1px solid rgb(var(--aq-o-rgb) / 0.2);
}
.aq-obs-linha.aq-gargalo {
  --aq-o: #c2410c;
  --aq-o-rgb: 234 88 12;
}
.aq-obs-tipo {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  padding: 3px 9px;
  border-radius: 9999px;
  font-size: 0.68rem;
  font-weight: 800;
  color: #fff;
  background: var(--aq-o);
}
.aq-obs-num {
  font-size: 1.15rem;
  font-weight: 800;
  letter-spacing: -0.015em;
  font-variant-numeric: tabular-nums;
  white-space: nowrap;
  color: var(--aq-o);
}
.aq-obs-texto {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  min-width: 0;
  font-size: 0.84rem;
  font-weight: 600;
  line-height: 1.3;
  color: var(--p3-tinta);
}
.aq-obs-fonte {
  display: inline-grid;
  flex: none;
  place-items: center;
  width: 20px;
  height: 20px;
  border-radius: 9999px;
  font-size: 0.7rem;
  color: #fff;
}
@media (max-width: 479px) {
  .aq-obs-linha {
    grid-template-columns: auto minmax(0, 1fr);
  }
  .aq-obs-texto {
    grid-column: 1 / -1;
  }
}
:global(.dark .aq-obs-linha.aq-gargalo) {
  --aq-o: #fb923c;
}
:global(.dark .aq-obs-linha:not(.aq-gargalo)) {
  --aq-o: #60a5fa;
}
:global(.dark .aq-obs-tipo) {
  color: #0b1a40;
}

/* a régua do Meu Painel vestida de pílula do Painel 3 (o mesmo .p3-seg) */
.aq-cab-regua:deep(.cv-seg) {
  gap: 4px;
  padding: 4px;
  border-radius: 18px;
  background: rgb(var(--p3-azul-rgb) / 0.08);
  border: 1px solid rgb(var(--p3-azul-rgb) / 0.16);
  box-shadow: none;
}
.aq-cab-regua:deep(.cv-seg-item) {
  height: 30px;
  padding: 0 12px;
  border-radius: 9999px;
  font-size: 0.76rem;
  font-weight: 700;
  color: var(--p3-tinta-2);
  background: transparent;
  box-shadow: none;
}
.aq-cab-regua:deep(.cv-seg-item:hover) {
  color: var(--p3-tinta);
}
.aq-cab-regua:deep(.cv-seg-item.cv-seg-on) {
  color: var(--p3-tinta);
  background: #fff;
  box-shadow:
    0 1px 2px rgba(11, 26, 64, 0.12),
    0 6px 12px -8px rgba(11, 26, 64, 0.4);
}
:global(.dark .aq-cab-regua .cv-seg) {
  background: rgba(255, 255, 255, 0.06) !important;
  border-color: rgba(255, 255, 255, 0.12) !important;
}
:global(.dark .aq-cab-regua .cv-seg-item.cv-seg-on) {
  color: #fff !important;
  background: rgba(255, 255, 255, 0.16) !important;
  box-shadow: none !important;
}
</style>
