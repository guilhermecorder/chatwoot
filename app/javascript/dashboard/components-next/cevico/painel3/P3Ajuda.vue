<script setup>
// 🧊 MEU PAINEL 3 (item 438) — a metade de AJUDA ao lado dos cards: quatro
// painéis curtos.
//   1. Termômetro: quentes · mornos · frios em aberto (cada trecho e cada
//      item da legenda é um filtro, o mesmo da barra dos cards);
//   2. Jogo do dia de TODOS os casos (retorno dele de 30/11): o anel grande
//      com o % geral e três anéis pequenos, um por temperatura, que também
//      filtram os cards (regra em progressoDoDia, helper/cevicoPainel3.js);
//   3. Orientações (retorno dele de 30/11: "2 ou mais orientações"): como
//      responder, por temperatura e, com um card em foco, para este caso;
//   4. Dois donuts lado a lado: motivos em aberto (era barra; retorno dele
//      de 30/11: "pizza ou donut") e quem agendou nos últimos 7 dias
//      (IA × equipe, pelo booked_breakdown.by_source do Meu Painel).
// Princípio dele (30/11): "o mínimo do mínimo de texto possível".
import { ref, computed, watch, onMounted } from 'vue';
import CrmAPI from 'dashboard/api/crm';
import DonutChart from 'dashboard/components-next/cevico/DonutChart.vue';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import {
  ORIENTACAO_TEMP,
  TEMPERATURAS,
  TEMP_INFO,
  dicaCurta,
  fatiasDosMotivos,
  rotuloCurto,
  temperaturaDe,
} from 'dashboard/helper/cevicoPainel3';

const props = defineProps({
  // { quente, morno, frio } dos casos EM ABERTO
  contagem: { type: Object, required: true },
  // 'todos' | 'quente' | 'morno' | 'frio'
  filtro: { type: String, default: 'todos' },
  // progressoDoDia: { feitos, faltam, pct, total: {…}, porTemp: {…} }
  progresso: { type: Object, required: true },
  // linha do card em foco (passou o mouse, focou ou abriu o "ver mais")
  foco: { type: Object, default: null },
  // [{ label, values: [n] }] motivos dos casos em aberto
  motivos: { type: Array, default: () => [] },
  source: { type: String, default: 'cevico' },
  // home de "últimos 7 dias · Agendamento" que o Meu Painel já carregou
  homeSemana: { type: Object, default: null },
});

const emit = defineEmits(['filtrar']);

// ── 1. termômetro ──
const totalAbertos = computed(() =>
  TEMPERATURAS.reduce((s, t) => s + (props.contagem[t] || 0), 0)
);
const apagado = t => props.filtro !== 'todos' && props.filtro !== t;

// ── 2. jogo do dia (todos os casos) ──
const ZERO = { feitos: 0, faltam: 0, pct: 0 };
const geral = computed(() => props.progresso.total || ZERO);
const daTemp = t => props.progresso.porTemp?.[t] || ZERO;
const casosDe = p => p.feitos + p.faltam;
const classeJogo = t => [
  TEMP_INFO[t].classe,
  apagado(t) ? 'p3a-jogo-apagado' : '',
];
const rotuloJogo = t =>
  `${TEMP_INFO[t].plural}: ${daTemp(t).feitos} de ${casosDe(daTemp(t))} feitos hoje`;
const linhaJogo = computed(() => {
  const { feitos, faltam } = geral.value;
  if (faltam === 1) return `Falta 1 de ${feitos + faltam}`;
  if (faltam > 1) return `Faltam ${faltam} de ${feitos + faltam}`;
  return feitos ? 'Tudo feito hoje' : 'Ninguém na fila';
});

// ── 3. orientações ──
const tempFoco = computed(() =>
  props.foco ? temperaturaDe(props.foco) : null
);
const PASSOS = [
  { icone: 'i-lucide-message-circle', texto: 'Balão' },
  { icone: 'i-lucide-pencil', texto: 'Ajuste' },
  { icone: 'i-lucide-send', texto: 'Envie' },
];

// ── 4a. motivos em aberto (donut) ──
const fatiasMotivos = computed(() => fatiasDosMotivos(props.motivos));

// ── 4b. quem agendou (7 dias) ──
const semana = ref(null);
const semanaCarregando = ref(false);
const semanaFalhou = ref(false);
const lerQuebra = payload =>
  payload?.booked_breakdown ?? payload?.panel_data?.booked_breakdown ?? null;
let seq = 0;
const carregarSemana = async () => {
  if (props.homeSemana) return;
  seq += 1;
  const meu = seq;
  semanaCarregando.value = true;
  try {
    const { data } = await CrmAPI.getHome({
      preset: 'last7',
      panel: 'agendamento',
      source: props.source,
    });
    if (meu !== seq) return;
    // sem nenhuma consulta no período o servidor manda a quebra vazia (null)
    semana.value = lerQuebra(data) || { by_source: { ia: 0, equipe: 0 } };
    semanaFalhou.value = false;
  } catch {
    if (meu !== seq) return;
    semanaFalhou.value = !semana.value;
  } finally {
    if (meu === seq) semanaCarregando.value = false;
  }
};
onMounted(carregarSemana);
// trocou a fonte, ou o Meu Painel deixou de estar em "7 dias · Agendamento"
watch(() => [props.source, !!props.homeSemana], carregarSemana);

const quebra = computed(() =>
  props.homeSemana
    ? lerQuebra(props.homeSemana) || { by_source: { ia: 0, equipe: 0 } }
    : semana.value
);
const fatias = computed(() => {
  const porFonte = quebra.value?.by_source || {};
  return [
    { key: 'ia', label: 'IA', value: porFonte.ia || 0, color: '#2563eb' },
    {
      key: 'equipe',
      label: 'Equipe',
      value: porFonte.equipe || 0,
      color: '#7e22ce',
    },
  ];
});
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <aside class="flex flex-col gap-5 min-w-0" aria-label="Ajuda e jogo do dia">
    <!-- 1. TERMÔMETRO -->
    <section class="p3-vidro p3a-painel">
      <h3 class="p3-h3 m-0">Termômetro</h3>
      <div class="p3-termo">
        <template v-if="totalAbertos">
          <template v-for="t in TEMPERATURAS" :key="t">
            <button
              v-if="contagem[t]"
              type="button"
              class="p3-termo-trecho"
              :class="[TEMP_INFO[t].classe, apagado(t) ? 'p3-apagado' : '']"
              :style="{ flexGrow: contagem[t] }"
              :title="`${TEMP_INFO[t].plural}: ${contagem[t]}`"
              :aria-label="`${TEMP_INFO[t].plural}: ${contagem[t]}`"
              :aria-pressed="filtro === t"
              @click="emit('filtrar', t)"
            />
          </template>
        </template>
        <span v-else class="p3-termo-vazio" />
      </div>
      <div class="flex flex-wrap gap-2">
        <button
          v-for="t in TEMPERATURAS"
          :key="t"
          type="button"
          class="p3-seg-item p3a-legenda"
          :class="TEMP_INFO[t].classe"
          :aria-pressed="filtro === t"
          @click="emit('filtrar', t)"
        >
          <span :class="TEMP_INFO[t].icone" class="p3a-ic" aria-hidden="true" />
          {{ TEMP_INFO[t].plural }}
          <b class="tabular-nums">{{ contagem[t] || 0 }}</b>
        </button>
      </div>
      <p class="p3-sub m-0">Comece pela chama.</p>
    </section>

    <!-- 2. JOGO DO DIA (todos os casos) -->
    <section class="p3-vidro p3a-painel">
      <h3 class="p3-h3 m-0">Jogo do dia</h3>
      <div class="p3a-jogo">
        <div
          class="p3-anel"
          :style="{ '--p3-p': geral.pct }"
          role="img"
          :aria-label="`${geral.pct}% feito hoje`"
        >
          <span class="p3a-anel-num">{{ geral.pct }}%</span>
        </div>
        <div class="p3a-jogo-temps" role="group" aria-label="Por temperatura">
          <button
            v-for="t in TEMPERATURAS"
            :key="t"
            type="button"
            class="p3a-jogo-temp"
            :class="classeJogo(t)"
            :aria-pressed="filtro === t"
            :title="rotuloJogo(t)"
            :aria-label="rotuloJogo(t)"
            @click="emit('filtrar', t)"
          >
            <span
              class="p3-anel p3-anel-p p3-anel-temp"
              :style="{ '--p3-p': daTemp(t).pct }"
              aria-hidden="true"
            >
              <span :class="TEMP_INFO[t].icone" class="p3a-ic text-lg" />
            </span>
            <span class="p3a-jogo-conta" aria-hidden="true">
              {{ daTemp(t).feitos }} de {{ casosDe(daTemp(t)) }}
            </span>
          </button>
        </div>
      </div>
      <p
        class="p3-sub m-0"
        title="Feito = alguém marcou como visto hoje ou o caso fechou hoje (consulta gravada ou equipe assumiu)"
      >
        {{ linhaJogo }}
      </p>
    </section>

    <!-- 3. ORIENTAÇÕES (sempre pelo menos duas) -->
    <section class="p3-vidro p3a-painel">
      <h3 class="p3-h3 m-0">Orientações</h3>
      <div class="p3a-orients">
        <div class="p3a-orient">
          <p class="p3a-orient-tit">
            <span
              class="i-lucide-message-circle p3a-orient-ic"
              aria-hidden="true"
            />
            Como responder
          </p>
          <ol class="p3a-passos">
            <li v-for="(p, i) in PASSOS" :key="p.texto">
              <span class="p3a-passo-bola" aria-hidden="true">
                <span :class="p.icone" />
                <span class="p3a-passo-n">{{ i + 1 }}</span>
              </span>
              {{ p.texto }}
            </li>
          </ol>
        </div>

        <div class="p3a-orient">
          <p class="p3a-orient-tit">
            <span
              class="i-lucide-thermometer p3a-orient-ic"
              aria-hidden="true"
            />
            Por temperatura
          </p>
          <ul class="p3a-temps">
            <li v-for="t in TEMPERATURAS" :key="t" :class="TEMP_INFO[t].classe">
              <span class="p3-conta p3-conta-p" aria-hidden="true">
                <span :class="TEMP_INFO[t].icone" />
              </span>
              <span class="min-w-0">
                <b>{{ TEMP_INFO[t].rotulo }}:</b>
                {{ ORIENTACAO_TEMP[t] }}
              </span>
            </li>
          </ul>
        </div>

        <div
          class="p3a-orient p3a-orient-caso"
          :class="foco ? TEMP_INFO[tempFoco].classe : ''"
          aria-live="polite"
        >
          <p class="p3a-orient-tit">
            <span class="i-lucide-lightbulb p3a-orient-ic" aria-hidden="true" />
            Para este caso
          </p>
          <template v-if="foco">
            <span class="p3-pilula p3-pilula-temp self-start">
              <span :class="TEMP_INFO[tempFoco].icone" aria-hidden="true" />
              {{ rotuloCurto(foco) }}
            </span>
            <p class="p3a-orient-linha">{{ dicaCurta(foco) }}</p>
          </template>
          <p v-else class="p3a-orient-linha p3a-orient-vazio">
            Passe o mouse ou toque num card.
          </p>
        </div>
      </div>
    </section>

    <!-- 4. DOIS DONUTS lado a lado (empilhados no celular) -->
    <section class="p3-vidro p3a-painel p3a-graf">
      <div class="p3a-graf-grade">
        <div class="p3a-graf-col">
          <h3 class="p3-h3 m-0">Motivos em aberto</h3>
          <DonutChart
            v-if="fatiasMotivos.length"
            :slices="fatiasMotivos"
            :size="128"
            :thickness="18"
            unit="em aberto"
          />
          <p v-else class="p3-sub m-0">Ninguém em aberto.</p>
        </div>
        <div class="p3a-graf-col">
          <h3 class="p3-h3 m-0">Quem agendou · 7 dias</h3>
          <SkeletonPiece
            v-if="semanaCarregando && !quebra"
            variant="circle"
            class="w-32 h-32"
          />
          <p v-else-if="semanaFalhou && !quebra" class="p3-sub m-0">
            Não consegui carregar.
          </p>
          <DonutChart
            v-else
            :slices="fatias"
            :size="128"
            :thickness="18"
            unit="agendamentos"
            empty-text="Nenhum agendamento"
          />
          <p
            class="p3-rotulo m-0"
            title="Conta quem gravou a consulta na Agenda (a IA ou uma pessoa da equipe), nos últimos 7 dias."
          >
            Quem gravou a consulta
          </p>
        </div>
      </div>
    </section>
  </aside>
</template>

<style scoped>
.p3a-painel {
  display: flex;
  flex-direction: column;
  gap: 14px;
  padding: 20px;
}
@media (min-width: 640px) {
  .p3a-painel {
    padding: 24px;
  }
}
.p3a-legenda {
  border: 1px solid rgb(var(--p3-t-rgb) / 0.32);
}
.p3a-ic {
  color: var(--p3-t-letra);
}
.p3a-anel-num {
  font-size: 1.35rem;
  font-weight: 800;
  font-variant-numeric: tabular-nums;
  letter-spacing: -0.02em;
}

/* ── jogo do dia: anel grande + três pequenos (quebram para baixo no celular) ── */
.p3a-jogo {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 16px 20px;
}
.p3a-jogo-temps {
  flex: 1 1 200px;
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 8px;
}
.p3a-jogo-temp {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 6px;
  padding: 6px 2px;
  border-radius: 16px;
  cursor: pointer;
  transition:
    background 0.15s ease,
    opacity 0.15s ease;
}
.p3a-jogo-temp:hover {
  background: rgb(var(--p3-t-rgb) / 0.08);
}
.p3a-jogo-temp[aria-pressed='true'] {
  background: rgb(var(--p3-t-rgb) / 0.12);
  box-shadow: inset 0 0 0 1px rgb(var(--p3-t-borda) / 0.5);
}
.p3a-jogo-apagado {
  opacity: 0.45;
}
.p3a-jogo-conta {
  font-size: 0.82rem;
  font-weight: 700;
  font-variant-numeric: tabular-nums;
  white-space: nowrap;
  color: var(--p3-tinta);
}

/* ── orientações: cartõezinhos lado a lado, empilhados em tela estreita ── */
.p3a-orients {
  display: grid;
  gap: 12px;
  grid-template-columns: repeat(auto-fit, minmax(min(100%, 180px), 1fr));
}
.p3a-orient {
  display: flex;
  flex-direction: column;
  gap: 10px;
  min-width: 0;
  padding: 14px;
  border-radius: 18px;
  background: rgb(var(--p3-azul-rgb) / 0.05);
  border: 1px solid rgb(var(--p3-azul-rgb) / 0.14);
}
/* "para este caso" ocupa a linha inteira e ganha a cor da temperatura */
.p3a-orient-caso {
  grid-column: 1 / -1;
}
.p3a-orient-caso:is(.p3-quente, .p3-morno, .p3-frio) {
  background: rgb(var(--p3-t-rgb) / 0.08);
  border-color: rgb(var(--p3-t-borda) / 0.5);
}
.p3a-orient-tit {
  display: flex;
  align-items: center;
  gap: 8px;
  margin: 0;
  font-size: 0.9rem;
  font-weight: 700;
  line-height: 1.25;
  color: var(--p3-tinta);
}
.p3a-orient-ic {
  flex: none;
  font-size: 1.05rem;
  color: var(--p3-azul);
}
.p3a-orient-caso:is(.p3-quente, .p3-morno, .p3-frio) .p3a-orient-ic {
  color: var(--p3-t-letra);
}
.p3a-orient-linha {
  margin: 0;
  font-size: 0.86rem;
  font-weight: 600;
  line-height: 1.4;
  color: var(--p3-tinta);
}
.p3a-orient-vazio {
  font-weight: 500;
  color: var(--p3-tinta-2);
}
.p3a-passos {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 6px;
  margin: 0;
  padding: 0;
  list-style: none;
}
.p3a-passos li {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 6px;
  font-size: 0.78rem;
  font-weight: 700;
  text-align: center;
}
.p3a-passo-bola {
  position: relative;
  display: inline-grid;
  place-items: center;
  width: 38px;
  height: 38px;
  border-radius: 12px;
  font-size: 1.1rem;
  color: var(--p3-azul);
  background: rgb(var(--p3-azul-rgb) / 0.12);
}
.p3a-passo-n {
  position: absolute;
  top: -6px;
  right: -6px;
  display: inline-grid;
  place-items: center;
  width: 18px;
  height: 18px;
  border-radius: 9999px;
  font-size: 0.65rem;
  font-weight: 800;
  color: #fff;
  background: linear-gradient(135deg, #1d4ed8, #3b82f6);
}
.p3a-temps {
  display: flex;
  flex-direction: column;
  gap: 8px;
  margin: 0;
  padding: 0;
  list-style: none;
}
.p3a-temps li {
  display: flex;
  align-items: flex-start;
  gap: 8px;
  font-size: 0.8rem;
  line-height: 1.35;
}
.p3a-temps b {
  color: var(--p3-t-letra);
}

/* ── os dois donuts: lado a lado quando o painel tem largura ── */
.p3a-graf {
  container-type: inline-size;
}
.p3a-graf-grade {
  display: grid;
  gap: 24px;
  grid-template-columns: minmax(0, 1fr);
}
@container (min-width: 400px) {
  .p3a-graf-grade {
    grid-template-columns: minmax(0, 1fr) minmax(0, 1fr);
  }
}
.p3a-graf-col {
  display: flex;
  flex-direction: column;
  gap: 14px;
  min-width: 0;
}
@media (prefers-reduced-motion: reduce) {
  .p3a-jogo-temp {
    transition: none;
  }
}
</style>
