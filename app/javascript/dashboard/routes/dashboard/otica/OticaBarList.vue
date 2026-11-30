<script setup>
// 👥 Barras horizontais da tela de Clientes: uma medida, uma cor só (a cor
// não carrega identidade; o rótulo e o número, sim). Linha clicável quando
// `clickable`: quem usa decide o que o clique filtra.
import { computed } from 'vue';

const props = defineProps({
  rows: { type: Array, default: () => [] }, // { key, label, value, text, sub, title, dot, on }
  clickable: { type: Boolean, default: false },
  labelWidth: { type: String, default: '9.5rem' },
});
const emit = defineEmits(['pick']);

const max = computed(() =>
  Math.max(1, ...props.rows.map(r => Number(r.value) || 0))
);
const width = r =>
  `${Math.max(1.5, ((Number(r.value) || 0) * 100) / max.value)}%`;
</script>

<template>
  <ul class="oc-list flex flex-col gap-1.5">
    <li v-for="r in rows" :key="r.key">
      <component
        :is="clickable ? 'button' : 'div'"
        class="oc-row w-full grid items-center gap-3 text-left rounded-md px-1.5 py-1"
        :class="[clickable ? 'oc-row-click' : '', r.on ? 'oc-row-on' : '']"
        :style="{ gridTemplateColumns: `${labelWidth} 1fr auto` }"
        :title="r.title || `${r.label}: ${r.text}`"
        @click="clickable && emit('pick', r)"
      >
        <span class="flex items-center gap-1.5 min-w-0">
          <span
            v-if="r.dot"
            class="size-2 rounded-full shrink-0"
            :style="{ background: r.dot }"
          />
          <span class="text-xs text-n-slate-12 truncate">{{ r.label }}</span>
        </span>
        <span class="oc-track">
          <span class="oc-bar" :style="{ width: width(r) }" />
        </span>
        <span class="text-right tabular-nums">
          <span class="text-xs font-semibold text-n-slate-12">{{
            r.text
          }}</span>
          <span
            v-if="r.sub"
            class="block text-[11px] text-n-slate-10 whitespace-nowrap"
          >
            {{ r.sub }}
          </span>
        </span>
      </component>
    </li>
  </ul>
</template>

<style scoped>
.oc-list {
  list-style: none;
  margin: 0;
  padding: 0;
}
.oc-track {
  display: block;
  min-width: 2.5rem;
  height: 10px;
  border-radius: 0 4px 4px 0;
  background: rgba(100, 116, 139, 0.12);
}
.oc-bar {
  display: block;
  height: 10px;
  border-radius: 0 4px 4px 0;
  background: #1e7a4c;
}
.dark .oc-bar {
  background: #34a871;
}
.oc-row-click:hover {
  background: rgba(100, 116, 139, 0.1);
}
.oc-row-on {
  background: rgba(30, 122, 76, 0.12);
}
</style>
