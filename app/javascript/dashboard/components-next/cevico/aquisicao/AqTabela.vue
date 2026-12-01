<script setup>
// 🧭 item 446 — a TABELA da Visão detalhada (campanhas, anúncios, palavras).
// Toque no título da coluna ordena (de novo inverte); toque na linha escolhe
// (o gráfico do lado mostra aquela linha). A primeira coluna (o nome) fica
// presa na esquerda quando a tabela rola de lado no celular. A coluna-chave
// (agendamento) vem destacada. Vazio = "—".
import { ref, computed, watch } from 'vue';
import { formatar, ordenar } from 'dashboard/helper/cevicoAquisicao';

const props = defineProps({
  // [{ key, label, tipo, chave }]
  campos: { type: Array, default: () => [] },
  linhas: { type: Array, default: () => [] },
  rotuloNome: { type: String, default: 'Nome' },
  // o campo do nome (nome | termo)
  campoNome: { type: String, default: 'nome' },
  escolhido: { type: [String, Number], default: null },
  clicavel: { type: Boolean, default: true },
  ordemInicial: {
    type: Object,
    default: () => ({ campo: 'agendaram', dir: 'desc' }),
  },
  descricao: { type: String, default: '' },
});

const emit = defineEmits(['escolher']);

const ordem = ref({ ...props.ordemInicial });
watch(
  () => props.ordemInicial,
  v => {
    ordem.value = { ...v };
  }
);
const ordenarPor = campo => {
  ordem.value =
    ordem.value.campo === campo
      ? { campo, dir: ordem.value.dir === 'asc' ? 'desc' : 'asc' }
      : {
          campo,
          dir:
            campo === props.campoNome ||
            props.campos.find(c => c.key === campo)?.menorMelhor
              ? 'asc'
              : 'desc',
        };
};
const lista = computed(() =>
  ordenar(props.linhas, ordem.value.campo, ordem.value.dir)
);
const chaveDe = (l, i) => l.id ?? l[props.campoNome] ?? i;
const seta = campo => {
  if (ordem.value.campo !== campo) return '';
  return ordem.value.dir === 'asc'
    ? 'i-lucide-arrow-up'
    : 'i-lucide-arrow-down';
};
const ariaSort = campo => {
  if (ordem.value.campo !== campo) return 'none';
  return ordem.value.dir === 'asc' ? 'ascending' : 'descending';
};
const escolher = (l, i) => {
  if (props.clicavel) emit('escolher', chaveDe(l, i));
};
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <div class="aq-tabela-rolo">
    <table class="aq-tabela" :aria-label="descricao || undefined">
      <thead>
        <tr>
          <th
            scope="col"
            class="aq-tabela-nome"
            :aria-sort="ariaSort(campoNome)"
          >
            <button type="button" @click="ordenarPor(campoNome)">
              {{ rotuloNome }}
              <span :class="seta(campoNome)" aria-hidden="true" />
            </button>
          </th>
          <th
            v-for="c in campos"
            :key="c.key"
            scope="col"
            :class="{ 'aq-tabela-chave': c.chave }"
            :aria-sort="ariaSort(c.key)"
          >
            <button type="button" @click="ordenarPor(c.key)">
              {{ c.label }}
              <span :class="seta(c.key)" aria-hidden="true" />
            </button>
          </th>
        </tr>
      </thead>
      <tbody>
        <tr
          v-for="(l, i) in lista"
          :key="chaveDe(l, i)"
          :class="{
            'aq-tabela-on': escolhido !== null && escolhido === chaveDe(l, i),
            'aq-tabela-clicavel': clicavel,
          }"
          :tabindex="clicavel ? 0 : undefined"
          :aria-selected="clicavel ? escolhido === chaveDe(l, i) : undefined"
          @click="escolher(l, i)"
          @keydown.enter.prevent="escolher(l, i)"
          @keydown.space.prevent="escolher(l, i)"
        >
          <th scope="row" class="aq-tabela-nome">
            <slot name="nome" :linha="l">{{ l[campoNome] || '—' }}</slot>
          </th>
          <td
            v-for="c in campos"
            :key="c.key"
            :class="{
              'aq-tabela-chave': c.chave,
              'aq-tabela-texto': c.tipo === 'texto',
            }"
          >
            {{ formatar(l[c.key], c.tipo) }}
          </td>
        </tr>
      </tbody>
    </table>
  </div>
</template>

<style scoped>
.aq-tabela-rolo {
  max-width: 100%;
  overflow-x: auto;
  border-radius: 18px;
  -webkit-overflow-scrolling: touch;
}
.aq-tabela {
  width: 100%;
  min-width: max-content;
  border-collapse: separate;
  border-spacing: 0;
  font-size: 0.8rem;
  font-variant-numeric: tabular-nums;
  color: var(--p3-tinta);
}
.aq-tabela th,
.aq-tabela td {
  padding: 10px 12px;
  text-align: right;
  white-space: nowrap;
  border-bottom: 1px solid rgb(var(--p3-azul-rgb) / 0.1);
}
.aq-tabela thead th {
  position: sticky;
  top: 0;
  font-size: 0.7rem;
  font-weight: 700;
  color: var(--p3-tinta-2);
  background: rgb(var(--p3-azul-rgb) / 0.05);
}
.aq-tabela thead button {
  display: inline-flex;
  align-items: center;
  gap: 3px;
  font: inherit;
  color: inherit;
  cursor: pointer;
}
.aq-tabela .aq-tabela-nome {
  position: sticky;
  left: 0;
  z-index: 1;
  min-width: 160px;
  max-width: 260px;
  text-align: left;
  white-space: normal;
  overflow-wrap: anywhere;
  font-weight: 600;
  background: #fff;
}
.aq-tabela thead .aq-tabela-nome {
  z-index: 2;
  background: #f3f6fd;
}
.aq-tabela-texto {
  text-align: left !important;
}
.aq-tabela .aq-tabela-chave {
  font-weight: 800;
  color: #1d4ed8;
  background: rgb(37 99 235 / 0.06);
}
.aq-tabela thead .aq-tabela-chave {
  color: #1d4ed8;
  background: rgb(37 99 235 / 0.1);
}
.aq-tabela-clicavel {
  cursor: pointer;
}
.aq-tabela-clicavel:hover td,
.aq-tabela-clicavel:hover th {
  background-color: rgb(var(--p3-azul-rgb) / 0.05);
}
.aq-tabela-clicavel:hover .aq-tabela-nome {
  background: #f5f8ff;
}
.aq-tabela-on td,
.aq-tabela-on th {
  background-color: rgb(var(--p3-azul-rgb) / 0.1) !important;
}
.aq-tabela-on .aq-tabela-nome {
  background: #e9f0fe !important;
  box-shadow: inset 3px 0 0 #2563eb;
}
.aq-tabela tbody tr:last-child th,
.aq-tabela tbody tr:last-child td {
  border-bottom: 0;
}
:global(.dark .aq-tabela .aq-tabela-nome) {
  background: #0d1322;
}
:global(.dark .aq-tabela thead .aq-tabela-nome) {
  background: #111a2e;
}
:global(.dark .aq-tabela .aq-tabela-chave) {
  color: #bfdbfe;
  background: rgba(96, 165, 250, 0.08);
}
:global(.dark .aq-tabela thead th) {
  background: rgba(255, 255, 255, 0.04);
}
:global(.dark .aq-tabela-clicavel:hover .aq-tabela-nome) {
  background: #141c30;
}
:global(.dark .aq-tabela-on .aq-tabela-nome) {
  background: #18264a !important;
  box-shadow: inset 3px 0 0 #60a5fa;
}
:global(.dark .aq-tabela th),
:global(.dark .aq-tabela td) {
  border-bottom-color: rgba(255, 255, 255, 0.07);
}
</style>
