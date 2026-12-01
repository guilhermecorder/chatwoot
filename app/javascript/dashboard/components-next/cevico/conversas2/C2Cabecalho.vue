<script setup>
// ✨ CONVERSAS 2.0 (item 439) — 1ª faixa: "todo mundo foi atendido?".
// Título em duas cores, a chavinha do período e um vidro de contraste com
// três zonas: o anel (quantos foram atendidos), "Como foi atendido" (só a
// IA, com uma pessoa, esperando você, sem atendimento) e "Agendaram" (quantos
// só com a IA). Embaixo, uma linha calma sobre o que ficou de fora.
// Sem números ainda: peças de carregamento; sem números de vez (erro), o
// que a tela mandar no slot (uma linha calma).
import { computed } from 'vue';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import {
  PERIODOS,
  formatar,
  numero,
  partesAtendimento,
  pctInteiro,
} from 'dashboard/helper/cevicoConversas2';

const props = defineProps({
  triagem: { type: Object, default: null },
  periodo: { type: String, required: true },
  carregando: { type: Boolean, default: false },
  // 🎛️ item 442: equipe sem "Painel completo" = sem o quadro de números; as
  // conversas sobem para logo abaixo do título
  enxuto: { type: Boolean, default: false },
});

const emit = defineEmits(['periodo', 'ir']);

const total = computed(() => numero(props.triagem?.total));
const resumo = computed(() => props.triagem?.resumo || {});
const atendidas = computed(() => numero(resumo.value.atendidas));
const semAtendimento = computed(() => numero(resumo.value.sem_atendimento));
const pctAtendido = computed(() => pctInteiro(resumo.value.pct_atendido));
const tudoAtendido = computed(
  () => total.value > 0 && semAtendimento.value === 0
);
const partes = computed(() => partesAtendimento(resumo.value));
const comBarra = computed(() => partes.value.some(p => p.valor > 0));

const agendaram = computed(() => props.triagem?.agendaram || {});
const totalAgendou = computed(() => numero(agendaram.value.total));
const pctSoIa = computed(() => pctInteiro(agendaram.value.pct_so_ia));

const foraOutraFase = computed(() => numero(props.triagem?.fora?.outra_fase));
const iaDesligada = computed(() => props.triagem?.config?.ia_ligada === false);
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <header aria-labelledby="c2-titulo">
    <div class="flex flex-wrap items-end justify-between gap-4 mb-4">
      <h1 id="c2-titulo" class="p3-titulo m-0">
        Conversas 2.0
        <span class="p3-l2">Todo mundo atendido.</span>
        <span class="p3-l2">Você só no que importa.</span>
      </h1>
      <div class="p3-seg" role="group" aria-label="Período">
        <button
          v-for="p in PERIODOS"
          :key="p.key"
          type="button"
          class="p3-seg-item"
          :aria-pressed="periodo === p.key"
          @click="emit('periodo', p.key)"
        >
          {{ p.rotulo }}
        </button>
      </div>
    </div>

    <div v-if="!triagem && carregando" class="c2-zonas" aria-busy="true">
      <SkeletonPiece
        v-for="i in 3"
        :key="i"
        variant="block"
        class="h-36"
        :order="i"
      />
    </div>
    <slot v-else-if="!triagem" />
    <section
      v-else-if="!enxuto"
      class="p3-vidro p3-vidro-fundo p3-vidro-pad c2-zonas"
      aria-label="Resumo do período"
    >
      <!-- 1. o anel: quantos foram atendidos -->
      <div class="flex items-center gap-5 min-w-0">
        <p v-if="!total" class="p3-sem-base m-0">Sem conversas no período</p>
        <template v-else>
          <div
            class="p3-anel c2-anel"
            :style="{ '--p3-p': pctAtendido }"
            role="img"
            :aria-label="`${pctAtendido}% atendidas`"
          >
            <span class="c2-anel-num">{{ pctAtendido }}%</span>
          </div>
          <div class="flex flex-col gap-2 min-w-0">
            <p class="p3-rotulo m-0">Atendidas</p>
            <p class="c2-frase m-0">
              <strong class="tabular-nums">{{ formatar(atendidas) }}</strong>
              de
              <strong class="tabular-nums">{{ formatar(total) }}</strong>
              conversas atendidas
            </p>
            <p v-if="tudoAtendido" class="c2-selo m-0">
              <span class="i-lucide-badge-check" aria-hidden="true" />
              Tudo atendido
            </p>
          </div>
        </template>
      </div>

      <!-- 2. como foi atendido -->
      <div class="flex flex-col gap-3 min-w-0">
        <p class="p3-rotulo m-0">Como foi atendido</p>
        <div v-if="comBarra" class="c2-barra" aria-hidden="true">
          <span
            v-for="p in partes"
            v-show="p.valor > 0"
            :key="p.key"
            class="c2-barra-parte"
            :class="p.classe"
            :style="{ flexGrow: p.valor }"
          />
        </div>
        <ul class="c2-legenda">
          <li v-for="p in partes" :key="p.key">
            <component
              :is="p.fila ? 'button' : 'span'"
              :type="p.fila ? 'button' : undefined"
              class="c2-legenda-item"
              :class="[p.classe, p.fila ? 'c2-legenda-botao' : '']"
              :title="p.fila ? 'Ver na lista' : undefined"
              @click="p.fila && emit('ir', p.fila)"
            >
              <span class="c2-ponto" aria-hidden="true" />
              <span :class="p.icone" aria-hidden="true" />
              <span>{{ p.rotulo }}</span>
              <strong class="tabular-nums">{{ formatar(p.valor) }}</strong>
            </component>
          </li>
        </ul>
      </div>

      <!-- 3. agendaram -->
      <div class="p3-lente p3-cq flex flex-col gap-2 min-w-0">
        <p class="p3-rotulo m-0">
          <span class="i-lucide-calendar-check" aria-hidden="true" />
          Agendaram
        </p>
        <p class="p3-num m-0">{{ formatar(totalAgendou) }}</p>
        <template v-if="totalAgendou">
          <p class="c2-frase m-0">
            <strong class="tabular-nums">{{ pctSoIa }}%</strong>
            só com a IA
          </p>
          <p class="c2-miudo m-0">
            <span class="i-lucide-bot" aria-hidden="true" />
            {{ formatar(numero(agendaram.so_ia)) }} só a IA
            <span aria-hidden="true">·</span>
            <span class="i-lucide-user-round" aria-hidden="true" />
            {{ formatar(numero(agendaram.com_pessoa)) }} com uma pessoa
          </p>
        </template>
      </div>
    </section>

    <p v-if="foraOutraFase && !enxuto" class="p3-sub c2-fora">
      {{ formatar(foraOutraFase) }}
      {{ foraOutraFase === 1 ? 'conversa' : 'conversas' }} de outras fases não
      entram aqui.
    </p>
    <p v-if="iaDesligada" class="p3-dica mt-4">
      <span class="i-lucide-bot-off text-lg flex-none" aria-hidden="true" />
      A IA que atende está desligada. As conversas novas esperam por você.
    </p>
  </header>
</template>

<style scoped>
/* as três zonas: empilhadas no celular, lado a lado no computador */
.c2-zonas {
  display: grid;
  gap: 28px;
  grid-template-columns: minmax(0, 1fr);
  align-items: center;
}
@container p3 (min-width: 920px) {
  .c2-zonas {
    grid-template-columns: minmax(0, 1fr) minmax(0, 1.35fr) minmax(0, 0.9fr);
    gap: 36px;
  }
}

/* o anel maior que o do kit, com o fio azul-claro no vidro escuro */
:global(.cv-page.p3 .c2-anel.p3-anel) {
  width: 128px;
  height: 128px;
  --p3-anel-cor: #7dd3fc;
}
:global(.cv-page.p3 .c2-anel.p3-anel::before) {
  inset: 12px;
}
.c2-anel-num {
  font-size: 1.9rem;
  font-weight: 800;
  letter-spacing: -0.03em;
  font-variant-numeric: tabular-nums;
  color: #0b1a40;
}
:global(.dark .c2-anel-num) {
  color: #fff;
}

.c2-frase {
  font-size: 0.95rem;
  line-height: 1.4;
}
.c2-miudo {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 4px 6px;
  font-size: 0.78rem;
  opacity: 0.85;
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

/* as quatro partes: azul, roxo, amarelo e laranja (nada de vermelho ×
   verde) e cada uma com o seu ícone na legenda. O vidro de contraste é o
   mesmo marinho no claro e no escuro, por isso as cores não mudam no
   escuro. "Sem atendimento" ainda leva listras, para não depender da cor. */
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
.c2-barra {
  display: flex;
  gap: 2px;
  height: 16px;
  border-radius: 9999px;
  overflow: hidden;
  background: rgba(255, 255, 255, 0.12);
}
.c2-barra-parte {
  flex-basis: 0;
  min-width: 6px;
  background: var(--c2-cor);
}
.c2-barra-parte.c2-parte-sem,
.c2-parte-sem .c2-ponto {
  background-image: repeating-linear-gradient(
    135deg,
    rgba(11, 26, 64, 0.35) 0 3px,
    transparent 3px 6px
  );
}
.c2-legenda {
  display: grid;
  gap: 6px 16px;
  grid-template-columns: repeat(auto-fit, minmax(min(100%, 190px), 1fr));
  margin: 0;
  padding: 0;
  list-style: none;
}
.c2-legenda-item {
  display: flex;
  align-items: center;
  gap: 7px;
  width: 100%;
  padding: 4px 6px;
  border-radius: 10px;
  font-size: 0.84rem;
  text-align: left;
  color: inherit;
}
.c2-legenda-item strong {
  margin-left: auto;
  padding-left: 8px;
  white-space: nowrap;
}
.c2-legenda-botao {
  cursor: pointer;
  text-decoration: underline;
  text-decoration-color: rgba(255, 255, 255, 0.35);
  text-underline-offset: 3px;
}
.c2-legenda-botao:hover {
  background: rgba(255, 255, 255, 0.12);
}
.c2-legenda-botao:focus-visible {
  outline: 2px solid #fff;
  outline-offset: 1px;
}
.c2-ponto {
  flex: none;
  width: 12px;
  height: 12px;
  border-radius: 4px;
  background-color: var(--c2-cor);
}
.c2-fora {
  margin: 14px 4px 0;
  font-size: 0.85rem;
}
</style>
