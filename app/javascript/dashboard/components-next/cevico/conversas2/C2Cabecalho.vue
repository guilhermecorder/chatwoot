<script setup>
// ✨ CONVERSAS 2.0 (item 439) — o topo: título em duas cores e, quando a
// triagem não carrega, a linha calma que a tela manda no slot.
// Ajuste 442 (retorno dele de 30/11 noite): o topo não tem mais chavinha de
// período nem números ("as conversas são as conversas"). Os números foram
// para baixo da área de conversas, em dois blocos (C2Resumo), com a régua
// de período de sempre.
import { computed } from 'vue';

const props = defineProps({
  triagem: { type: Object, default: null },
});

const iaDesligada = computed(() => props.triagem?.config?.ia_ligada === false);
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <header aria-labelledby="c2-titulo">
    <h1 id="c2-titulo" class="p3-titulo m-0 mb-4">
      Conversas 2.0
      <span class="p3-l2">Todo mundo atendido.</span>
      <span class="p3-l2">Você só no que importa.</span>
    </h1>
    <slot v-if="!triagem" />
    <p v-if="iaDesligada" class="p3-dica mt-4">
      <span class="i-lucide-bot-off text-lg flex-none" aria-hidden="true" />
      A IA que atende está desligada. As conversas novas esperam por você.
    </p>
  </header>
</template>
