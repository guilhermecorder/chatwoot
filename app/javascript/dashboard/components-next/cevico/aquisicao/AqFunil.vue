<script setup>
// 🧭 item 448 — FUNIL POR FONTE (sanfona própria). Um cartão por fonte que
// aparece (e o total na frente): as etapas com gente viram barras
// arredondadas CENTRALIZADAS, do tamanho da etapa (o funil afinando), com o
// número e quanto da entrada chegou até ali. Etapa com zero some; fonte com
// menos de 2 etapas não ganha funil (sem nenhum, a página nem monta).
// O agendamento (a conversão principal) vem marcado com estrela + palavra.
// Dados: funilDaFonte (helper).
import { computed } from 'vue';
import AqSecao from './AqSecao.vue';
import { clarear } from 'dashboard/helper/cevicoPainel3Funil';
import { TOTAL_INFO, funilDaFonte } from 'dashboard/helper/cevicoAquisicao';

const props = defineProps({
  board: { type: Object, default: null },
  // só as fontes que aparecem: [{ key, label, cor, icone }]
  fontes: { type: Array, default: () => [] },
});

const funis = computed(() =>
  [TOTAL_INFO, ...props.fontes]
    .map(f => ({ ...f, passos: funilDaFonte(props.board, f.key) }))
    .filter(f => f.passos.length)
);
const fundo = cor => `linear-gradient(90deg, ${clarear(cor, 0.45)}, ${cor})`;
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <AqSecao
    id="funil"
    titulo="Funil por fonte"
    subtitulo="Onde cada fonte perde gente."
    icone="i-lucide-filter"
  >
    <div class="aq-fn-grade">
      <article
        v-for="f in funis"
        :key="f.key"
        class="p3-vidro aq-fn"
        :style="{ '--aq-c': f.cor }"
        :aria-label="`Funil: ${f.label}`"
      >
        <header class="aq-fn-cab">
          <span class="aq-bola" aria-hidden="true">
            <span :class="f.icone" />
          </span>
          <h3 class="aq-fn-nome">{{ f.label }}</h3>
        </header>
        <ol class="aq-fn-passos">
          <li
            v-for="p in f.passos"
            :key="p.key"
            class="aq-fn-passo"
            :class="{ 'aq-fn-chave': p.chave }"
          >
            <span class="aq-fn-rot">
              <span :class="p.icone" aria-hidden="true" />
              {{ p.label }}
              <span v-if="p.chave" class="aq-fn-estrela">
                <span class="i-lucide-star" aria-hidden="true" />
                principal
              </span>
            </span>
            <span class="aq-fn-trilho" aria-hidden="true">
              <span
                :style="{ width: `${p.largura}%`, background: fundo(f.cor) }"
              />
            </span>
            <span class="aq-fn-nums">
              <b>{{ p.texto }}</b>
              <small v-if="p.pct" :title="`${p.pct} de quem chegou`">
                {{ p.pct }}
              </small>
            </span>
          </li>
        </ol>
      </article>
    </div>
  </AqSecao>
</template>

<style scoped>
.aq-fn-grade {
  display: grid;
  gap: 16px;
  grid-template-columns: repeat(auto-fill, minmax(min(100%, 320px), 1fr));
}
.cv-page.p3 .p3-vidro.aq-fn {
  display: flex;
  flex-direction: column;
  gap: 14px;
  padding: 18px;
  border-radius: 24px;
  border-top: 4px solid var(--aq-c);
}
.aq-fn-cab {
  display: flex;
  align-items: center;
  gap: 10px;
}
.aq-fn-nome {
  margin: 0;
  font-size: 1rem;
  font-weight: 800;
  color: var(--p3-tinta);
}
.aq-fn-passos {
  display: flex;
  flex-direction: column;
  gap: 10px;
  margin: 0;
  padding: 0;
  list-style: none;
}
.aq-fn-passo {
  display: grid;
  grid-template-columns: minmax(0, 1fr) auto;
  grid-template-areas:
    'rot nums'
    'trilho trilho';
  align-items: baseline;
  gap: 4px 10px;
}
.aq-fn-rot {
  grid-area: rot;
  display: inline-flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 6px;
  min-width: 0;
  font-size: 0.8rem;
  font-weight: 700;
  color: var(--p3-tinta-2);
}
.aq-fn-nums {
  grid-area: nums;
  display: inline-flex;
  align-items: baseline;
  gap: 6px;
  font-variant-numeric: tabular-nums;
  white-space: nowrap;
}
.aq-fn-nums b {
  font-size: 1.05rem;
  font-weight: 800;
  color: var(--p3-tinta);
}
.aq-fn-nums small {
  font-size: 0.72rem;
  font-weight: 700;
  color: var(--p3-tinta-2);
}
.aq-fn-trilho {
  grid-area: trilho;
  display: flex;
  justify-content: center;
  height: 14px;
  border-radius: 9999px;
  background: rgb(var(--p3-azul-rgb) / 0.07);
}
.aq-fn-trilho > span {
  display: block;
  height: 100%;
  border-radius: 9999px;
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.45);
  transition: width 0.4s ease;
}
.aq-fn-chave .aq-fn-rot,
.aq-fn-chave .aq-fn-nums b {
  color: var(--p3-tinta);
}
.aq-fn-chave .aq-fn-trilho {
  height: 18px;
}
.aq-fn-estrela {
  display: inline-flex;
  align-items: center;
  gap: 3px;
  padding: 1px 7px;
  border-radius: 9999px;
  font-size: 0.64rem;
  font-weight: 800;
  color: #fff;
  background: linear-gradient(135deg, #1d4ed8, #3b82f6);
}
:global(.dark .aq-fn-rot),
:global(.dark .aq-fn-nums small) {
  color: #cbd5e1;
}
:global(.dark .aq-fn-trilho) {
  background: rgba(255, 255, 255, 0.07);
}
@media (prefers-reduced-motion: reduce) {
  .aq-fn-trilho > span {
    transition: none;
  }
}
</style>
