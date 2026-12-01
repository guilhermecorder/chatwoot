<script setup>
// 🧭 item 448 — a SANFONA do Meu Painel · Aquisição (retorno dele de 01/12:
// "precisa ser sanfona, ter mais sessões, mais contraste"). Uma faixa de
// vidro com ícone + título (até 4 palavras) + uma linha de subtítulo e a
// setinha; tocar abre/fecha e a escolha fica lembrada neste navegador
// (GUARDA.abertas, helper/cevicoAquisicao.js). O slot `acoes` fica à direita
// da faixa (ex.: a pílula de ordenar) e só aparece com a sanfona aberta.
//   nivel 2 = seção grande (h2); nivel 3 = seção dentro do Detalhe (h3).
//   fixa = sem abrir/fechar (só o cabeçalho, ex.: Detalhe por fonte).
import { ref } from 'vue';
import {
  GUARDA,
  comSecao,
  estaAberta,
  guardar,
  lerGuardado,
} from 'dashboard/helper/cevicoAquisicao';

const props = defineProps({
  id: { type: String, required: true },
  titulo: { type: String, required: true },
  subtitulo: { type: String, default: '' },
  icone: { type: String, default: 'i-lucide-layout-grid' },
  nivel: { type: Number, default: 2 },
  padraoAberta: { type: Boolean, default: true },
  fixa: { type: Boolean, default: false },
});

const aberta = ref(
  props.fixa ||
    estaAberta(lerGuardado(GUARDA.abertas, {}), props.id, props.padraoAberta)
);
const alternar = () => {
  if (props.fixa) return;
  aberta.value = !aberta.value;
  guardar(
    GUARDA.abertas,
    comSecao(lerGuardado(GUARDA.abertas, {}), props.id, aberta.value)
  );
};
const corpoId = `aq-sec-${props.id}`;
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <section
    class="aq-sec"
    :class="[`aq-sec-n${nivel}`, { 'aq-sec-fechada': !aberta }]"
    :aria-labelledby="`${corpoId}-t`"
  >
    <div class="aq-sec-cab" :class="{ 'p3-vidro': nivel === 2 }">
      <component :is="`h${nivel}`" :id="`${corpoId}-t`" class="aq-sec-h">
        <component
          :is="fixa ? 'span' : 'button'"
          :type="fixa ? undefined : 'button'"
          class="aq-sec-botao"
          :aria-expanded="fixa ? undefined : aberta"
          :aria-controls="fixa ? undefined : corpoId"
          @click="alternar"
        >
          <span class="aq-sec-icone" aria-hidden="true">
            <span :class="icone" />
          </span>
          <span class="aq-sec-textos">
            <span class="aq-sec-titulo">{{ titulo }}</span>
            <span v-if="subtitulo" class="aq-sec-sub">{{ subtitulo }}</span>
          </span>
          <span
            v-if="!fixa"
            class="aq-sec-seta i-lucide-chevron-down"
            aria-hidden="true"
          />
        </component>
      </component>
      <div v-if="$slots.acoes && aberta" class="aq-sec-acoes">
        <slot name="acoes" />
      </div>
    </div>
    <div v-show="aberta" :id="corpoId" class="aq-sec-corpo">
      <slot />
    </div>
  </section>
</template>

<style scoped>
.aq-sec-cab {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 10px 16px;
}
.cv-page.p3 .p3-vidro.aq-sec-cab {
  padding: 10px 14px 10px 10px;
  border-radius: 24px;
}
.aq-sec-h {
  flex: 1 1 240px;
  min-width: 0;
  margin: 0;
}
.aq-sec-botao {
  display: flex;
  align-items: center;
  gap: 12px;
  width: 100%;
  padding: 4px;
  border-radius: 18px;
  text-align: left;
  color: var(--p3-tinta);
  background: transparent;
  border: 0;
}
button.aq-sec-botao {
  cursor: pointer;
}
button.aq-sec-botao:hover .aq-sec-seta {
  background: rgb(var(--p3-azul-rgb) / 0.16);
}
.aq-sec-icone {
  display: inline-grid;
  flex: none;
  place-items: center;
  width: 40px;
  height: 40px;
  border-radius: 14px;
  font-size: 1.15rem;
  color: #fff;
  background: linear-gradient(135deg, #1d4ed8, #3b82f6);
  box-shadow:
    inset 0 1px 0 rgba(255, 255, 255, 0.45),
    0 8px 16px -10px rgb(37 99 235 / 0.9);
}
.aq-sec-textos {
  display: flex;
  flex-direction: column;
  gap: 2px;
  min-width: 0;
  flex: 1;
}
.aq-sec-titulo {
  font-size: 1.3rem;
  font-weight: 800;
  line-height: 1.15;
  letter-spacing: -0.02em;
}
.aq-sec-sub {
  font-size: 0.84rem;
  font-weight: 500;
  line-height: 1.3;
  color: var(--p3-tinta-2);
}
.aq-sec-seta {
  display: inline-grid;
  flex: none;
  place-items: center;
  width: 32px;
  height: 32px;
  border-radius: 9999px;
  font-size: 1.1rem;
  background: rgb(var(--p3-azul-rgb) / 0.08);
  transition:
    transform 0.2s ease,
    background 0.15s ease;
}
.aq-sec-fechada .aq-sec-seta {
  transform: rotate(-90deg);
}
.aq-sec-acoes {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px;
  max-width: 100%;
}
.aq-sec-corpo {
  margin-top: 16px;
}

/* nível 3 (dentro do Detalhe): faixa mais leve, fio embaixo */
.aq-sec-n3 > .aq-sec-cab {
  padding-bottom: 10px;
  border-bottom: 2px solid rgb(var(--p3-azul-rgb) / 0.14);
}
.aq-sec-n3 .aq-sec-icone {
  width: 32px;
  height: 32px;
  border-radius: 11px;
  font-size: 0.95rem;
}
.aq-sec-n3 .aq-sec-titulo {
  font-size: 1.1rem;
}
.aq-sec-n3 .aq-sec-corpo {
  margin-top: 14px;
}

:global(.dark .aq-sec-sub) {
  color: #cbd5e1;
}
:global(.dark .aq-sec-seta) {
  background: rgba(255, 255, 255, 0.1);
}
:global(.dark .aq-sec-n3 > .aq-sec-cab) {
  border-bottom-color: rgba(255, 255, 255, 0.14);
}
@media (prefers-reduced-motion: reduce) {
  .aq-sec-seta {
    transition: none;
  }
}
</style>
