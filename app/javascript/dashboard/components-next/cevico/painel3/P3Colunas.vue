<script setup>
// 📊 item 451 (02/12) — COLUNAS EM PÉ do Meu Painel 3. Ele, sobre a barra
// deitada: "eu odeio… só ocupa espaço… no máximo 5% das vezes". Aqui cada
// número é uma coluna arredondada que sobe; com duas séries, a coluna de
// AGORA (gradiente azul, ou a cor da linha) e a de ANTES (cinza, mais fina)
// lado a lado. O número fica em cima da coluna, o nome embaixo, e o "antes"
// escrito por extenso (nunca só a cor: o Dr. Henrique é daltônico).
// Mesmo formato de linhas do HBars do kit, para trocar sem refazer as contas:
//   rows   = [{ key, label, values: [agora, antes?], hint?, color?, icon?,
//              sub? }]  (valor null = sem base: traço, sem coluna)
//   series = [{ label }] (1 ou 2)
// Vale dentro do `.p3` e na gaveta levada ao <body> (cores com reserva).
import { computed } from 'vue';
import { clarear } from 'dashboard/helper/cevicoPainel3Funil';

const props = defineProps({
  rows: { type: Array, default: () => [] },
  series: { type: Array, default: () => [{ label: '' }] },
  format: {
    type: Function,
    default: v => Number(v || 0).toLocaleString('pt-BR'),
  },
  // altura da área das colunas (px)
  height: { type: Number, default: 132 },
  emptyText: { type: String, default: 'Sem dados no período' },
});

const duas = computed(() => props.series.length > 1);
const num = v =>
  v === null || v === undefined || v === '' || !Number.isFinite(Number(v))
    ? null
    : Number(v);
const maior = computed(() =>
  Math.max(
    1,
    ...props.rows.flatMap(r =>
      (r.values || []).slice(0, duas.value ? 2 : 1).map(v => num(v) ?? 0)
    )
  )
);
// altura em % (um fio quando é pouco, nada quando é zero ou sem base)
const alt = v => {
  const x = num(v);
  if (x === null || x <= 0) return 0;
  return Math.max(3, Math.round((x / maior.value) * 1000) / 10);
};
const txt = v => (num(v) === null ? '—' : props.format(num(v)));
const cor = r =>
  r.color
    ? `linear-gradient(180deg, ${clarear(r.color, 0.45)}, ${r.color})`
    : '';

const colunas = computed(() =>
  props.rows.map(r => {
    const agora = (r.values || [])[0];
    const antes = (r.values || [])[1];
    return {
      ...r,
      agora,
      antes,
      hAgora: alt(agora),
      hAntes: duas.value ? alt(antes) : 0,
      fundo: cor(r),
      aria: [
        r.label,
        `${props.series[0]?.label || 'agora'} ${txt(agora)}`,
        duas.value ? `${props.series[1]?.label || 'antes'} ${txt(antes)}` : '',
        r.sub || '',
      ]
        .filter(Boolean)
        .join(', '),
    };
  })
);
const vazio = computed(
  () => !props.rows.length || colunas.value.every(c => !c.hAgora && !c.hAntes)
);
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <div class="p3c">
    <p v-if="duas" class="p3c-legenda" aria-hidden="true">
      <span class="p3c-leg">
        <i class="p3c-leg-agora" />
        {{ series[0].label }}
      </span>
      <span class="p3c-leg">
        <i class="p3c-leg-antes" />
        {{ series[1].label }}
      </span>
    </p>
    <p v-if="vazio" class="p3c-vazio" role="status">{{ emptyText }}</p>
    <ul
      v-else
      class="p3c-grade"
      :style="{
        '--p3c-n': colunas.length,
        '--p3c-alt': `${height}px`,
      }"
    >
      <li
        v-for="c in colunas"
        :key="c.key"
        class="p3c-col"
        :title="c.hint || c.aria"
      >
        <span class="sr-only">{{ c.aria }}</span>
        <span class="p3c-area" aria-hidden="true">
          <span class="p3c-par">
            <span class="p3c-pilar">
              <b class="p3c-num">{{ txt(c.agora) }}</b>
              <span
                class="p3c-barra"
                :style="{
                  height: `${c.hAgora}%`,
                  ...(c.fundo ? { background: c.fundo } : {}),
                }"
              />
            </span>
            <span v-if="duas" class="p3c-pilar p3c-pilar-antes">
              <span
                class="p3c-barra p3c-barra-antes"
                :style="{ height: `${c.hAntes}%` }"
              />
            </span>
          </span>
        </span>
        <span class="p3c-pe" aria-hidden="true">
          <span class="p3c-rot">
            <span
              v-if="c.icon"
              class="p3c-ico"
              :class="c.icon"
              :style="c.color ? { color: c.color } : {}"
            />
            {{ c.label }}
          </span>
          <small v-if="duas" class="p3c-antes">antes {{ txt(c.antes) }}</small>
          <small v-if="c.sub" class="p3c-sub">{{ c.sub }}</small>
        </span>
      </li>
    </ul>
  </div>
</template>

<style scoped>
.p3c {
  min-width: 0;
  --p3c-tinta: var(--p3g-tinta, var(--g-texto, #0b1a40));
  --p3c-tinta-2: var(--p3g-tinta-2, var(--g-texto-2, #475569));
}
.p3c-legenda {
  display: flex;
  gap: 14px;
  margin: 0 0 12px;
  font-size: 11.5px;
  font-weight: 600;
  color: var(--p3c-tinta-2);
}
.p3c-leg {
  display: inline-flex;
  align-items: center;
  gap: 6px;
}
.p3c-leg i {
  display: inline-block;
  width: 10px;
  border-radius: 4px;
}
.p3c-leg-agora {
  height: 12px;
  background: linear-gradient(180deg, #93c5fd, #2563eb);
}
.p3c-leg-antes {
  height: 8px;
  background: linear-gradient(180deg, #e2e8f0, #94a3b8);
}
.p3c-vazio {
  margin: 0;
  padding: 24px 0;
  font-size: 13px;
  font-weight: 600;
  text-align: center;
  color: var(--p3c-tinta-2);
}
.p3c-grade {
  display: grid;
  grid-template-columns: repeat(var(--p3c-n, 4), minmax(0, 1fr));
  gap: 10px;
  margin: 0;
  padding: 0;
  list-style: none;
}
.p3c-col {
  display: flex;
  flex-direction: column;
  gap: 8px;
  min-width: 0;
}
/* a área das colunas: a linha de base embaixo, o número sobe junto */
.p3c-area {
  display: flex;
  align-items: flex-end;
  justify-content: center;
  height: var(--p3c-alt, 132px);
  padding-top: 20px;
  border-bottom: 1px solid rgb(37 99 235 / 0.14);
}
.p3c-par {
  display: flex;
  align-items: flex-end;
  justify-content: center;
  gap: 4px;
  width: 100%;
  height: 100%;
}
.p3c-pilar {
  position: relative;
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: flex-end;
  width: min(30px, 46%);
  height: 100%;
}
.p3c-pilar-antes {
  width: min(16px, 26%);
}
.p3c-num {
  margin-bottom: 4px;
  font-size: 12.5px;
  font-weight: 800;
  line-height: 1;
  white-space: nowrap;
  font-variant-numeric: tabular-nums;
  color: var(--p3c-tinta);
}
.p3c-barra {
  display: block;
  width: 100%;
  min-height: 0;
  border-radius: 9px 9px 4px 4px;
  background: linear-gradient(180deg, #93c5fd, #2563eb);
  box-shadow:
    inset 0 1px 0 rgb(255 255 255 / 0.5),
    0 4px 10px -6px rgb(37 99 235 / 0.6);
  transition: height 0.35s ease;
}
.p3c-barra-antes {
  border-radius: 6px 6px 3px 3px;
  background: linear-gradient(180deg, #e2e8f0, #94a3b8);
  box-shadow: none;
}
.p3c-pe {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 2px;
  min-width: 0;
  text-align: center;
}
.p3c-rot {
  display: inline-flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: center;
  gap: 4px;
  max-width: 100%;
  font-size: 11.5px;
  font-weight: 600;
  line-height: 1.25;
  overflow-wrap: anywhere;
  color: var(--p3c-tinta);
}
.p3c-ico {
  flex: none;
  font-size: 13px;
}
.p3c-antes,
.p3c-sub {
  font-size: 10.5px;
  font-weight: 600;
  line-height: 1.2;
  white-space: nowrap;
  font-variant-numeric: tabular-nums;
  color: var(--p3c-tinta-2);
}
:global(.dark .p3c-area) {
  border-bottom-color: rgb(255 255 255 / 0.12);
}
:global(.dark .p3c-barra) {
  box-shadow:
    inset 0 1px 0 rgb(255 255 255 / 0.3),
    0 0 10px -3px rgb(96 165 250 / 0.5);
}
:global(.dark .p3c-barra.p3c-barra-antes) {
  background: linear-gradient(180deg, #64748b, #334155);
  box-shadow: none;
}
:global(.dark .p3c-leg-antes) {
  background: linear-gradient(180deg, #64748b, #334155);
}
@media (prefers-reduced-motion: reduce) {
  .p3c-barra {
    transition: none;
  }
}
</style>
