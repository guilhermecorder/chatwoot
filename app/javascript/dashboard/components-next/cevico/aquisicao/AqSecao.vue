<script setup>
// 🧭 item 448 — a SANFONA do Meu Painel · Aquisição (retorno dele de 01/12:
// "precisa ser sanfona, ter mais sessões, mais contraste"). Ícone + título
// (até 4 palavras) + uma linha de subtítulo e a setinha; tocar abre/fecha e
// a escolha fica lembrada neste navegador (GUARDA.abertas). O slot `acoes`
// fica à direita da faixa e só aparece com a sanfona aberta.
//   nivel 2 = seção grande (h2); nivel 3 = ambiente dentro do Detalhe (h3).
//   fixa = sem abrir/fechar (só o cabeçalho, ex.: Detalhe por fonte).
// 🧭 item 451 (02/12), ele: o ambiente está "infinito", "falta contraste e
// agrupamento entre os ambientes". Agora cada seção é um AMBIENTE: uma
// moldura (fundo + contorno) que segura o cabeçalho E o conteúdo dela; no
// nivel 3 o fio de cima leva a cor (`cor`, ex.: a da fonte). padraoAberta
// deixa fechar por padrão o que não precisa abrir de cara.
// 🧭 item 462 (11/12), ele: o "Quem responder agora" do Meu Painel 3 vira a
// mesma sanfona ("os gestores não precisam olhar para isso"). `guarda` = a
// gaveta do navegador onde a escolha fica lembrada (o Painel 3 usa a dele).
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
  // a cor do fio de cima e do ícone (nivel 3); vazio = azul da marca
  cor: { type: String, default: '' },
  // onde lembrar aberta/fechada (localStorage); vazio = a do Aquisição
  guarda: { type: String, default: GUARDA.abertas },
});

const aberta = ref(
  props.fixa ||
    estaAberta(lerGuardado(props.guarda, {}), props.id, props.padraoAberta)
);
const alternar = () => {
  if (props.fixa) return;
  aberta.value = !aberta.value;
  guardar(
    props.guarda,
    comSecao(lerGuardado(props.guarda, {}), props.id, aberta.value)
  );
};
const corpoId = `aq-sec-${props.id}`;
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <section
    class="aq-sec"
    :class="[`aq-sec-n${nivel}`, { 'aq-sec-fechada': !aberta }]"
    :style="cor ? { '--aq-sec-c': cor } : null"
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
      <!-- item 457: o resumo para bater o olho, aberta ou fechada -->
      <div v-if="$slots.resumo" class="aq-sec-resumo">
        <slot name="resumo" />
      </div>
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
/* a MOLDURA do ambiente: segura cabeçalho e conteúdo */
.aq-sec {
  --aq-sec-c: #2563eb;
  min-width: 0;
}
.aq-sec-n2 {
  padding: 10px;
  border-radius: 30px;
  background: rgb(var(--p3-azul-rgb) / 0.04);
  border: 1.5px solid rgb(var(--p3-azul-rgb) / 0.16);
}
.aq-sec-n3 {
  padding: 14px 16px 18px;
  border-radius: 24px;
  background: linear-gradient(
      180deg,
      color-mix(in srgb, var(--aq-sec-c) 7%, transparent),
      transparent 140px
    ),
    rgba(255, 255, 255, 0.55);
  border: 1.5px solid color-mix(in srgb, var(--aq-sec-c) 28%, transparent);
  border-top: 4px solid var(--aq-sec-c);
}
@media (max-width: 639px) {
  .aq-sec-n2 {
    padding: 6px;
    border-radius: 26px;
  }
  .aq-sec-n3 {
    padding: 12px 10px 14px;
  }
}

.aq-sec-cab {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 10px 16px;
}
.cv-page.p3 .p3-vidro.aq-sec-cab {
  padding: 10px 14px 10px 10px;
  border-radius: 22px;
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
  width: 42px;
  height: 42px;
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
  gap: 3px;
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
.aq-sec-resumo {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px;
  max-width: 100%;
}
.aq-sec-n3.aq-sec-fechada > .aq-sec-cab {
  padding-bottom: 0;
  border-bottom: 0;
}
.aq-sec-corpo {
  margin-top: 24px;
  min-width: 0;
}
.aq-sec-n2 > .aq-sec-corpo {
  padding: 0 10px 12px;
}
@media (max-width: 639px) {
  .aq-sec-n2 > .aq-sec-corpo {
    padding: 0 4px 8px;
  }
}

/* nível 3 (ambiente do Detalhe): fio embaixo do cabeçalho, ícone na cor */
.aq-sec-n3 > .aq-sec-cab {
  padding-bottom: 12px;
  border-bottom: 1.5px solid
    color-mix(in srgb, var(--aq-sec-c) 22%, transparent);
}
.aq-sec-n3 .aq-sec-icone {
  width: 36px;
  height: 36px;
  border-radius: 12px;
  font-size: 1rem;
  background: var(--aq-sec-c);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.4);
}
.aq-sec-n3 .aq-sec-titulo {
  font-size: 1.15rem;
}
.aq-sec-n3 > .aq-sec-corpo {
  margin-top: 18px;
}

:global(.dark .aq-sec-n2) {
  background: rgba(255, 255, 255, 0.025);
  border-color: rgba(255, 255, 255, 0.12);
}
:global(.dark .aq-sec-n3) {
  background: linear-gradient(
      180deg,
      color-mix(in srgb, var(--aq-sec-c) 16%, transparent),
      transparent 140px
    ),
    rgba(7, 9, 18, 0.55);
  border-color: color-mix(in srgb, var(--aq-sec-c) 45%, transparent);
  border-top-color: var(--aq-sec-c);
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
