<script setup>
// 🧭 item 457 (02/12) — a JORNADA de uma fonte (ou de todas, "Resultados")
// na Visão geral: os blocos do molde do Meu Painel 3 (AqBloco), um embaixo
// do outro, cada um na sua caixa de vidro (ele: "mais divisória… agrupar
// os dados em outras caixas"). Embaixo, como a fonte foi reconhecida e,
// na "Sem origem", a rosca dos motivos. Chega pronta de jornadaFonte.
import { ref } from 'vue';
import P3Donut from 'dashboard/components-next/cevico/painel3/P3Donut.vue';
import { formatarNumero } from 'dashboard/helper/cevicoAquisicao';
import AqBloco from './AqBloco.vue';

const props = defineProps({
  jornada: { type: Object, required: true },
});

const ajuda = ref(false);
const ajudaId = `aq-jo-ajuda-${props.jornada.key}`;
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <div class="aq-jo">
    <div
      v-for="b in jornada.blocos"
      :key="b.key"
      class="p3-vidro p3-vidro-pad aq-jo-caixa"
    >
      <AqBloco :bloco="b" :rotulos="jornada.rotulos" :fonte-key="jornada.key" />
    </div>

    <p v-if="!jornada.blocos.length" class="aq-mudo m-0">Nada no período.</p>

    <!-- como a fonte foi reconhecida -->
    <div v-if="jornada.evidencias.length" class="aq-jo-rastro">
      <p class="aq-jo-rastro-linha">
        <span class="i-lucide-fingerprint flex-none" aria-hidden="true" />
        <span class="min-w-0">
          Agendamentos reconhecidos por
          <span v-for="(ev, i) in jornada.evidencias" :key="ev.key">
            {{ ev.label }} <b>{{ formatarNumero(ev.valor) }}</b>
            <span v-if="i < jornada.evidencias.length - 1" aria-hidden="true">
              ·
            </span>
          </span>
        </span>
        <button
          type="button"
          class="aq-jo-ajuda"
          :aria-expanded="ajuda"
          :aria-controls="ajudaId"
          title="Como a fonte foi reconhecida"
          @click="ajuda = !ajuda"
        >
          <span class="i-lucide-circle-help" aria-hidden="true" />
          <span class="sr-only">Como a fonte foi reconhecida</span>
        </button>
      </p>
      <p v-if="ajuda" :id="ajudaId" class="aq-jo-ajuda-texto">
        Clique: veio do anúncio com carimbo automático. Mensagem do anúncio: a
        primeira mensagem é a pronta do anúncio. Pelo número: escreveu primeiro
        no número desta fonte. Equipe: a equipe marcou a origem.
      </p>
    </div>

    <!-- por que ficou sem origem -->
    <div
      v-if="jornada.motivos.length"
      class="p3-vidro p3-vidro-pad aq-jo-caixa"
    >
      <h4 class="aq-jo-motivos-t">
        <span class="i-lucide-search-x" aria-hidden="true" />
        Por que sem origem
      </h4>
      <P3Donut
        :slices="jornada.motivos"
        :size="132"
        :thickness="14"
        unit="agendamentos"
      />
    </div>
  </div>
</template>

<style scoped>
.aq-jo {
  display: flex;
  flex-direction: column;
  gap: 20px;
  min-width: 0;
}
.aq-jo-caixa {
  min-width: 0;
}
.aq-jo-rastro {
  display: flex;
  flex-direction: column;
  gap: 8px;
  padding: 0 4px;
}
.aq-jo-rastro-linha {
  display: flex;
  align-items: flex-start;
  gap: 8px;
  margin: 0;
  font-size: 0.8rem;
  font-weight: 600;
  line-height: 1.5;
  color: var(--p3-tinta-2);
}
.aq-jo-rastro-linha > .i-lucide-fingerprint {
  margin-top: 3px;
}
.aq-jo-rastro-linha b {
  font-weight: 800;
  font-variant-numeric: tabular-nums;
  color: var(--p3-tinta);
}
.aq-jo-ajuda {
  display: inline-grid;
  flex: none;
  place-items: center;
  width: 26px;
  height: 26px;
  margin-left: auto;
  border-radius: 9999px;
  font-size: 0.9rem;
  color: var(--p3-tinta-2);
  background: rgb(var(--p3-azul-rgb) / 0.08);
  border: 0;
  cursor: pointer;
}
.aq-jo-ajuda[aria-expanded='true'] {
  color: #fff;
  background: #2563eb;
}
.aq-jo-ajuda-texto {
  margin: 0;
  padding: 10px 12px;
  border-radius: 14px;
  font-size: 0.78rem;
  line-height: 1.45;
  color: var(--p3-tinta-2);
  background: rgb(var(--p3-azul-rgb) / 0.06);
}
.aq-jo-motivos-t {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  margin: 0 0 14px;
  font-size: 0.78rem;
  font-weight: 800;
  letter-spacing: 0.04em;
  text-transform: uppercase;
  color: var(--p3-tinta-2);
}
:global(.dark .aq-jo-rastro-linha),
:global(.dark .aq-jo-ajuda-texto),
:global(.dark .aq-jo-motivos-t) {
  color: #cbd5e1;
}
:global(.dark .aq-jo-ajuda) {
  color: #cbd5e1;
  background: rgba(255, 255, 255, 0.1);
}
</style>
