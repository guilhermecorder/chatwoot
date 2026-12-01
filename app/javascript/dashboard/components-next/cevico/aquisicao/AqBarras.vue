<script setup>
// 🧭 item 446 — BARRAS do Meu Painel · Aquisição (ranking de campanhas,
// anúncios e palavras). Barra de ponta redonda com gradiente da cor da
// fonte (tom claro → forte), o nome inteiro (nada de cortar nome) e o número
// à direita. A primeira ganha o troféu + "melhor" (nunca só a cor). Tocar
// numa barra escolhe aquela linha (o gráfico do lado muda junto).
// 🧭 item 448: nome em até 2 linhas (o inteiro no balão do title), número
// mais forte e uma linha miúda opcional (l.sub, ex.: o custo da palavra).
import { computed } from 'vue';
import { clarear } from 'dashboard/helper/cevicoPainel3Funil';

const props = defineProps({
  // [{ key, label, valor, texto, sub?, cor, melhor }]
  linhas: { type: Array, default: () => [] },
  escolhido: { type: [String, Number], default: null },
  clicavel: { type: Boolean, default: false },
  vazio: { type: String, default: 'nada para comparar no período' },
});

const emit = defineEmits(['escolher']);

const maior = computed(() =>
  Math.max(1, ...props.linhas.map(l => Number(l.valor) || 0))
);
const largura = l =>
  `${Math.max(Number(l.valor) > 0 ? 4 : 0, ((Number(l.valor) || 0) / maior.value) * 100)}%`;
const fundo = l =>
  `linear-gradient(90deg, ${clarear(l.cor || '#2563eb', 0.5)}, ${l.cor || '#2563eb'})`;
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <p v-if="!linhas.length" class="p3-sub m-0 text-sm">{{ vazio }}</p>
  <ol v-else class="aq-barras">
    <li v-for="l in linhas" :key="l.key">
      <component
        :is="clicavel ? 'button' : 'div'"
        :type="clicavel ? 'button' : undefined"
        class="aq-barras-item"
        :class="{ 'aq-barras-on': escolhido !== null && escolhido === l.key }"
        :aria-pressed="clicavel ? escolhido === l.key : undefined"
        @click="clicavel && emit('escolher', l.key)"
      >
        <span class="aq-barras-topo">
          <span class="aq-barras-nome">
            <span class="aq-barras-rotulo" :title="l.label">{{ l.label }}</span>
            <span v-if="l.melhor" class="aq-barras-melhor">
              <span class="i-lucide-trophy" aria-hidden="true" />
              melhor
            </span>
          </span>
          <span class="aq-barras-valor">
            <b class="aq-barras-num">{{ l.texto }}</b>
            <small v-if="l.sub">{{ l.sub }}</small>
          </span>
        </span>
        <span class="aq-barras-trilho">
          <span :style="{ width: largura(l), background: fundo(l) }" />
        </span>
      </component>
    </li>
  </ol>
</template>

<style scoped>
.aq-barras {
  display: flex;
  flex-direction: column;
  gap: 4px;
  margin: 0;
  padding: 0;
  list-style: none;
}
.aq-barras-item {
  display: flex;
  flex-direction: column;
  gap: 6px;
  width: 100%;
  padding: 8px 10px;
  border-radius: 14px;
  text-align: left;
  border: 1px solid transparent;
  background: transparent;
  color: var(--p3-tinta);
  transition: background 0.15s ease;
}
button.aq-barras-item {
  cursor: pointer;
}
button.aq-barras-item:hover {
  background: rgb(var(--p3-azul-rgb) / 0.06);
}
.aq-barras-on {
  background: rgb(var(--p3-azul-rgb) / 0.08);
  border-color: rgb(var(--p3-azul-rgb) / 0.3);
}
.aq-barras-topo {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  gap: 12px;
  font-size: 0.8rem;
}
.aq-barras-nome {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 4px 6px;
  min-width: 0;
  font-weight: 700;
}
.aq-barras-rotulo {
  display: -webkit-box;
  min-width: 0;
  overflow: hidden;
  overflow-wrap: anywhere;
  -webkit-line-clamp: 2;
  -webkit-box-orient: vertical;
}
.aq-barras-valor {
  display: inline-flex;
  flex: none;
  align-items: baseline;
  gap: 6px;
}
.aq-barras-valor small {
  font-size: 0.72rem;
  font-weight: 600;
  color: var(--p3-tinta-2);
  white-space: nowrap;
}
.aq-barras-melhor {
  display: inline-flex;
  align-items: center;
  gap: 3px;
  padding: 1px 7px;
  border-radius: 9999px;
  font-size: 0.66rem;
  font-weight: 700;
  color: #1d4ed8;
  background: rgb(37 99 235 / 0.1);
}
.aq-barras-num {
  font-size: 0.95rem;
  font-weight: 800;
  font-variant-numeric: tabular-nums;
  white-space: nowrap;
}
.aq-barras-trilho {
  display: block;
  height: 10px;
  border-radius: 9999px;
  overflow: hidden;
  background: rgb(var(--p3-azul-rgb) / 0.08);
}
.aq-barras-trilho > span {
  display: block;
  height: 100%;
  border-radius: inherit;
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.45);
  transition: width 0.4s ease;
}
:global(.dark .aq-barras-melhor) {
  color: #bfdbfe;
  background: rgba(255, 255, 255, 0.1);
}
:global(.dark .aq-barras-trilho) {
  background: rgba(255, 255, 255, 0.07);
}
@media (prefers-reduced-motion: reduce) {
  .aq-barras-trilho > span {
    transition: none;
  }
}
</style>
