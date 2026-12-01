<script setup>
// ☀️🧊 MEU PAINEL 3 da LIFE — a metade de AJUDA ao lado dos cards, igual ao
// P3Ajuda da CEVICO depois do item 442 (30/11 noite): cor = ORDEM DE TOQUE
// (vermelho = quente = 1º, amarelo = morno = 2º, cinza = frio = 3º; 01/12).
//   1. Termômetro: quentes · mornos · frios em aberto (cada trecho filtra);
//   2. Jogo do dia: o anel grande = pedidos de gente de HOJE já respondidos;
//      os três pequenos = quanto de cada temperatura há na fila agora;
//   3. Orientações em grade: como responder, a ordem de toque e a dica para
//      o caso em foco (pela etapa da venda);
//   4. Dois donuts: motivos em aberto e tempo de resposta (90 dias).
// O estilo dos p3a-* é o mesmo do P3Ajuda da CEVICO (copiado no fim).
import { computed } from 'vue';
import P3Anel from 'dashboard/components-next/cevico/painel3/P3Anel.vue';
import P3Donut from 'dashboard/components-next/cevico/painel3/P3Donut.vue';
import { ORDEM_TOQUE, fatiasDosMotivos } from 'dashboard/helper/cevicoPainel3';
import {
  ORIENTACAO_LIFE,
  TEMPERATURAS,
  TEMP_INFO,
  dicaLife,
  temperaturaLife,
} from 'dashboard/helper/lifePainel3';

const props = defineProps({
  // { quente, morno, frio } dos casos EM ABERTO
  contagem: { type: Object, required: true },
  // 'todos' | 'quente' | 'morno' | 'frio'
  filtro: { type: String, default: 'todos' },
  // { pct, feitos, total } dos pedidos de gente de hoje
  jogo: { type: Object, required: true },
  // o card em foco (mouse, foco ou "ver mais")
  foco: { type: Object, default: null },
  // [{ label, values: [n] }] motivos dos casos em aberto
  motivos: { type: Array, default: () => [] },
  // economics.requests de 90 dias (tempo de resposta)
  radar: { type: Object, default: null },
});

const emit = defineEmits(['filtrar']);

// ── 1. termômetro ──
const totalAbertos = computed(() =>
  TEMPERATURAS.reduce((s, t) => s + (props.contagem[t] || 0), 0)
);
const apagado = t => props.filtro !== 'todos' && props.filtro !== t;

// ── 2. jogo do dia ──
const parte = t =>
  totalAbertos.value
    ? Math.round(((props.contagem[t] || 0) * 100) / totalAbertos.value)
    : 0;
const classeJogo = t => [
  TEMP_INFO[t].classe,
  apagado(t) ? 'p3a-jogo-apagado' : '',
];
const rotuloJogo = t =>
  `${TEMP_INFO[t].plural}: ${props.contagem[t] || 0} em aberto`;
const linhaJogo = computed(() => {
  const { feitos, total } = props.jogo;
  const faltam = Math.max(0, total - feitos);
  if (faltam === 1) return `Falta 1 de ${total} pedidos de hoje`;
  if (faltam > 1) return `Faltam ${faltam} de ${total} pedidos de hoje`;
  return feitos ? 'Tudo respondido hoje' : 'Ninguém pediu gente hoje';
});

// ── 3. orientações ──
const tempFoco = computed(() =>
  props.foco ? temperaturaLife(props.foco) : null
);
const PASSOS = [
  { icone: 'i-lucide-message-circle', texto: 'Balão' },
  { icone: 'i-lucide-pencil', texto: 'Ajuste' },
  { icone: 'i-lucide-send', texto: 'Envie' },
];

// ── 4. donuts ──
const fatiasMotivos = computed(() => fatiasDosMotivos(props.motivos));
const fatiasTempo = computed(() => {
  const r = props.radar || {};
  const rapido = r.ate_30_min || 0;
  const depois = Math.max(0, (r.answered || 0) - rapido);
  return [
    { key: 'rapido', label: 'Até 30 min', value: rapido, color: '#0d9488' },
    { key: 'depois', label: 'Depois', value: depois, color: '#e8be16' },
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
      <p
        class="p3-sub m-0"
        title="Quente: esperando até 4 h úteis (ou até 1 dia útil, quem já passou do orçamento). Morno: até 3 dias úteis (5, perto de fechar). Frio: mais que isso."
      >
        Comece pelos vermelhos.
      </p>
    </section>

    <!-- 2. JOGO DO DIA -->
    <section class="p3-vidro p3a-painel">
      <h3 class="p3-h3 m-0">Jogo do dia</h3>
      <div class="p3a-jogo">
        <P3Anel
          class="p3a-jogo-geral"
          :pct="jogo.total ? jogo.pct : null"
          :tamanho="104"
          :espessura="11"
          vazio="Sem pedido"
          descricao="Respondido hoje"
        />
        <div
          class="p3a-jogo-temps"
          role="group"
          aria-label="Fila por temperatura"
        >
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
            <P3Anel
              :pct="parte(t)"
              tom="temp"
              :tamanho="60"
              :espessura="7"
              decorativo
            >
              <span :class="TEMP_INFO[t].icone" class="p3a-ic text-lg" />
            </P3Anel>
            <span class="p3a-jogo-conta" aria-hidden="true">
              {{ contagem[t] || 0 }} na fila
            </span>
          </button>
        </div>
      </div>
      <p
        class="p3-sub m-0"
        title="Quando a IA chama uma pessoa hoje, quantas vezes alguém da equipe já respondeu"
      >
        {{ linhaJogo }}
      </p>
    </section>

    <!-- 3. ORIENTAÇÕES em grade -->
    <section class="p3-vidro p3a-painel p3a-orient-painel">
      <h3 class="p3-h3 m-0">Orientações</h3>
      <div class="p3a-orients">
        <div class="p3a-orient p3a-orient-largo p3a-orient-como">
          <span class="p3a-orient-tit">
            <span
              class="i-lucide-message-circle p3a-orient-ic"
              aria-hidden="true"
            />
            Como responder
          </span>
          <ol class="p3a-passos">
            <li v-for="(p, i) in PASSOS" :key="p.texto">
              <span class="p3a-passo-bola" aria-hidden="true">
                <span :class="p.icone" />
                <span class="p3a-passo-n">{{ i + 1 }}</span>
              </span>
              {{ p.texto }}
            </li>
          </ol>
          <span class="p3a-orient-sub">Nada sai sozinho.</span>
        </div>

        <button
          v-for="t in TEMPERATURAS"
          :key="t"
          type="button"
          class="p3a-orient p3a-orient-temp"
          :class="TEMP_INFO[t].classe"
          :aria-pressed="filtro === t"
          :aria-label="`${ORDEM_TOQUE[t].ordem}º: ${ORDEM_TOQUE[t].titulo}. ${ORIENTACAO_LIFE[t]}. ${contagem[t] || 0} em aberto.`"
          @click="emit('filtrar', t)"
        >
          <span class="p3a-ordem" aria-hidden="true">
            <span class="p3-conta p3-conta-p">
              <span :class="TEMP_INFO[t].icone" />
            </span>
            <b class="p3a-ordem-n">{{ ORDEM_TOQUE[t].ordem }}º</b>
            <span class="p3a-ordem-qtd">{{ contagem[t] || 0 }}</span>
          </span>
          <span class="p3a-orient-tit" aria-hidden="true">
            {{ ORDEM_TOQUE[t].titulo }}
          </span>
          <span class="p3a-orient-sub" aria-hidden="true">
            {{ ORIENTACAO_LIFE[t] }}
          </span>
        </button>

        <div
          class="p3a-orient p3a-orient-largo p3a-orient-caso"
          :class="foco ? TEMP_INFO[tempFoco].classe : ''"
          aria-live="polite"
        >
          <span class="p3a-orient-tit">
            <span class="i-lucide-lightbulb p3a-orient-ic" aria-hidden="true" />
            Para este caso
          </span>
          <template v-if="foco">
            <span class="p3-pilula p3-pilula-temp self-start">
              <span :class="TEMP_INFO[tempFoco].icone" aria-hidden="true" />
              {{ foco.etapa || foco.topic_label }}
            </span>
            <span class="p3a-orient-linha">{{ dicaLife(foco) }}</span>
          </template>
          <span v-else class="p3a-orient-linha p3a-orient-vazio">
            Toque num card.
          </span>
        </div>
      </div>
    </section>

    <!-- 4. DOIS DONUTS lado a lado (empilhados no celular) -->
    <section class="p3-vidro p3a-painel p3a-graf">
      <div class="p3a-graf-grade">
        <div class="p3a-graf-col">
          <h3 class="p3-h3 m-0">Motivos em aberto</h3>
          <P3Donut
            v-if="fatiasMotivos.length"
            :slices="fatiasMotivos"
            :size="128"
            :thickness="16"
            unit="em aberto"
          />
          <p v-else class="p3-sub m-0">Ninguém em aberto.</p>
        </div>
        <div class="p3a-graf-col">
          <h3 class="p3-h3 m-0">Tempo de resposta · 90 dias</h3>
          <P3Donut
            :slices="fatiasTempo"
            :size="128"
            :thickness="16"
            unit="respondidos"
            empty-text="Nenhuma resposta"
          />
          <p
            class="p3-rotulo m-0"
            title="Quando a IA chamou uma pessoa nos últimos 90 dias: quantas vezes a equipe respondeu em até 30 minutos (horário comercial)"
          >
            Respondidos em até 30 min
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

/* ── orientações: GRADE equilibrada (item 442) ──
   celular: uma coluna; painel médio: 6 colunas = "Como responder" e "Para
   este caso" com metade cada, os três da ordem de toque com um terço cada
   (nada de buraco); painel largo: os cinco lado a lado. */
.p3a-orient-painel {
  container-type: inline-size;
}
.p3a-orients {
  display: grid;
  gap: 12px;
  grid-template-columns: minmax(0, 1fr);
}
.p3a-orient-como {
  order: 1;
}
.p3a-orient-caso {
  order: 2;
}
.p3a-orient-temp {
  order: 3;
}
@container (min-width: 420px) {
  .p3a-orients {
    grid-template-columns: repeat(6, minmax(0, 1fr));
  }
  .p3a-orient-largo {
    grid-column: span 3;
  }
  .p3a-orient-temp {
    grid-column: span 2;
  }
}
@container (min-width: 860px) {
  .p3a-orients {
    grid-template-columns: repeat(5, minmax(0, 1fr));
  }
  .p3a-orient-largo,
  .p3a-orient-temp {
    grid-column: auto;
  }
  .p3a-orient-temp {
    order: 2;
  }
  .p3a-orient-caso {
    order: 3;
  }
}
.p3a-orient {
  display: flex;
  flex-direction: column;
  gap: 10px;
  min-width: 0;
  padding: 14px;
  border-radius: 18px;
  text-align: left;
  font: inherit;
  color: inherit;
  background: rgb(var(--p3-azul-rgb) / 0.05);
  border: 1px solid rgb(var(--p3-azul-rgb) / 0.14);
}
/* os três da ordem de toque: véu e fio na cor da temperatura */
.p3a-orient-temp {
  gap: 6px;
  cursor: pointer;
  background: linear-gradient(
    160deg,
    rgb(var(--p3-t-rgb) / 0.12),
    rgb(var(--p3-t-rgb) / 0.03) 70%
  );
  border-color: rgb(var(--p3-t-borda) / 0.45);
  transition:
    transform 0.15s ease,
    border-color 0.15s ease,
    box-shadow 0.15s ease;
}
.p3a-orient-temp:hover {
  transform: translateY(-2px);
  border-color: rgb(var(--p3-t-borda) / 0.85);
}
.p3a-orient-temp[aria-pressed='true'] {
  border-color: rgb(var(--p3-t-borda) / 1);
  box-shadow: 0 0 0 3px rgb(var(--p3-t-rgb) / 0.18);
}
.p3a-ordem {
  display: flex;
  align-items: center;
  gap: 8px;
}
.p3a-ordem-n {
  font-size: 1.5rem;
  font-weight: 800;
  line-height: 1;
  letter-spacing: -0.02em;
  font-variant-numeric: tabular-nums;
  color: var(--p3-t-letra);
}
/* quantos em aberto nessa temperatura: pílula discreta no canto */
.p3a-ordem-qtd {
  margin-left: auto;
  min-width: 26px;
  padding: 2px 8px;
  border-radius: 9999px;
  font-size: 0.75rem;
  font-weight: 800;
  text-align: center;
  font-variant-numeric: tabular-nums;
  color: var(--p3-t-letra);
  background: rgb(var(--p3-t-rgb) / 0.14);
}
/* "para este caso" ganha a cor da temperatura do card em foco */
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
.p3a-orient-sub {
  display: block;
  font-size: 0.78rem;
  font-weight: 600;
  line-height: 1.35;
  color: var(--p3-tinta-2);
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
  display: block;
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
  background: linear-gradient(135deg, #c2410c, #f97316);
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
  .p3a-jogo-temp,
  .p3a-orient-temp {
    transition: none;
  }
  .p3a-orient-temp:hover {
    transform: none;
  }
}
</style>
