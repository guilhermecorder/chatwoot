<script setup>
// 🧭 CONVERSAS 2.0 — item 445 (01/12/2026, ele: "preciso do bonequinho, das
// informações, do ambiente do CRM que a pessoa tá, o estágio da conversa").
// Uma linha curta embaixo do nome: a coluna do CRM (bolinha na cor da coluna
// + nome da coluna, o funil apagado ao lado) e o responsável pela conversa
// (foto ou iniciais + primeiro nome). Os dados vêm prontos na linha da
// triagem (`row.crm` e `row.responsavel`, Crm::Triage::RowBuilder).
import { computed } from 'vue';

const props = defineProps({
  row: { type: Object, required: true },
});

const crm = computed(() => props.row?.crm || null);
const pessoa = computed(() => props.row?.responsavel || null);
const primeiroNome = computed(
  () => (pessoa.value?.nome || '').trim().split(/\s+/)[0] || ''
);
const iniciais = computed(() =>
  (pessoa.value?.nome || '')
    .trim()
    .split(/\s+/)
    .slice(0, 2)
    .map(p => p[0]?.toUpperCase() || '')
    .join('')
);
// cor da coluna só se for um hexadecimal de verdade (vem do banco)
const corDaColuna = computed(() =>
  /^#[0-9a-f]{3,8}$/i.test(crm.value?.cor || '') ? crm.value.cor : '#6b7280'
);
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <div class="c2-crm">
    <span
      v-if="crm"
      class="c2-crm-etapa"
      :title="`No CRM: ${crm.funil} · ${crm.etapa}`"
    >
      <span
        class="c2-crm-bola"
        :style="{ background: corDaColuna }"
        aria-hidden="true"
      />
      <b class="truncate">{{ crm.etapa }}</b>
      <span class="c2-crm-funil truncate">{{ crm.funil }}</span>
    </span>
    <span v-else class="c2-crm-etapa c2-crm-apagado" title="Sem card no CRM">
      <span class="i-lucide-layout-list" aria-hidden="true" />
      Fora do CRM
    </span>

    <span
      class="c2-crm-quem"
      :title="pessoa ? `Responsável: ${pessoa.nome}` : 'Sem responsável'"
    >
      <img
        v-if="pessoa?.foto"
        :src="pessoa.foto"
        alt=""
        class="c2-crm-foto"
        loading="lazy"
      />
      <span v-else-if="pessoa" class="c2-crm-foto c2-crm-iniciais">
        {{ iniciais }}
      </span>
      <span v-else class="i-lucide-user-round-x" aria-hidden="true" />
      <span class="truncate">{{ pessoa ? primeiroNome : 'Ninguém' }}</span>
    </span>
  </div>
</template>

<style scoped>
.c2-crm {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 6px 10px;
  min-width: 0;
  font-size: 0.74rem;
  line-height: 1.2;
  color: var(--p3-tinta-2);
}
.c2-crm-etapa,
.c2-crm-quem {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  min-width: 0;
  max-width: 100%;
}
.c2-crm-etapa b {
  font-weight: 800;
  color: var(--p3-tinta);
}
.c2-crm-funil {
  opacity: 0.8;
}
.c2-crm-apagado {
  opacity: 0.75;
}
.c2-crm-bola {
  flex: none;
  width: 9px;
  height: 9px;
  border-radius: 9999px;
  box-shadow: 0 0 0 2px rgba(255, 255, 255, 0.8);
}
.c2-crm-quem {
  font-weight: 700;
}
.c2-crm-foto {
  flex: none;
  width: 18px;
  height: 18px;
  border-radius: 9999px;
  object-fit: cover;
}
.c2-crm-iniciais {
  display: inline-grid;
  place-items: center;
  font-size: 0.55rem;
  font-weight: 800;
  color: #fff;
  background: rgb(var(--p3-azul-rgb) / 0.85);
}
</style>
