<script setup>
// 🧭 item 448 — o CARTÃO de uma fonte na Visão geral (no lugar da grade
// fontes × etapas). Ícone + nome + a cor da fonte no fio; AGENDAMENTOS
// grande (a conversão principal) com a seta e a palavra contra antes; os
// outros números ligados embaixo (zero some); e, na fonte com verba, o
// dinheiro: investido, custo por agendamento (em destaque) e retorno.
// destaque = o cartão "Resultados" (a soma), largo e na frente.
// O cartão chega pronto de cartaoFonte (helper/cevicoAquisicao.js).
defineProps({
  cartao: { type: Object, required: true },
  destaque: { type: Boolean, default: false },
});
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <article
    class="aq-cf"
    :class="{ 'aq-cf-destaque': destaque }"
    :style="{ '--aq-c': cartao.cor }"
    :aria-label="cartao.label"
  >
    <header class="aq-cf-cab">
      <span class="aq-bola aq-cf-bola" aria-hidden="true">
        <span :class="cartao.icone" />
      </span>
      <h3 class="aq-cf-nome">{{ cartao.label }}</h3>
    </header>

    <div class="aq-cf-corpo">
      <div class="aq-cf-principal">
        <span class="aq-rot">
          <span class="i-lucide-calendar-check" aria-hidden="true" />
          Agendamentos
        </span>
        <b class="aq-cf-num">{{ cartao.principal.texto }}</b>
        <span
          v-if="cartao.principal.variacao"
          class="p3-var aq-cf-var"
          :class="cartao.principal.variacao.classe"
        >
          <span :class="cartao.principal.variacao.icone" aria-hidden="true" />
          {{ cartao.principal.variacao.texto }}
        </span>
      </div>

      <div class="aq-cf-resto">
        <dl v-if="cartao.metricas.length" class="aq-cf-grade">
          <div v-for="m in cartao.metricas" :key="m.key" class="aq-tile">
            <dt class="aq-rot">
              <span :class="m.icone" aria-hidden="true" />
              {{ m.label }}
            </dt>
            <dd class="aq-tile-num">{{ m.texto }}</dd>
            <dd
              v-if="m.variacao"
              class="p3-var aq-tile-var"
              :class="m.variacao.classe"
            >
              <span :class="m.variacao.icone" aria-hidden="true" />
              {{ m.variacao.texto }}
            </dd>
          </div>
        </dl>
        <dl v-if="cartao.dinheiro.length" class="aq-cf-grade aq-cf-dinheiro">
          <div
            v-for="m in cartao.dinheiro"
            :key="m.key"
            class="aq-tile"
            :class="{ 'aq-tile-chave': m.chave }"
          >
            <dt class="aq-rot">
              <span :class="m.icone" aria-hidden="true" />
              {{ m.label }}
            </dt>
            <dd class="aq-tile-num">{{ m.texto }}</dd>
            <dd v-if="m.sub" class="aq-tile-sub">{{ m.sub }}</dd>
            <dd
              v-if="m.variacao"
              class="p3-var aq-tile-var"
              :class="m.variacao.classe"
            >
              <span :class="m.variacao.icone" aria-hidden="true" />
              {{ m.variacao.texto }}
            </dd>
          </div>
        </dl>
        <p v-if="!cartao.temDados" class="aq-mudo m-0">Nada no período.</p>
      </div>
    </div>
  </article>
</template>

<style scoped>
.aq-cf {
  display: flex;
  flex-direction: column;
  gap: 14px;
  min-width: 0;
  padding: 18px;
  border-radius: 24px;
  color: var(--p3-tinta);
  background: linear-gradient(
      180deg,
      color-mix(in srgb, var(--aq-c) 13%, transparent),
      transparent 96px
    ),
    rgba(255, 255, 255, 0.94);
  border: 2px solid color-mix(in srgb, var(--aq-c) 55%, transparent);
  box-shadow:
    inset 0 1px 0 #fff,
    0 16px 30px -22px rgba(11, 26, 64, 0.5);
}
.aq-cf-cab {
  display: flex;
  align-items: center;
  gap: 10px;
  min-width: 0;
}
.aq-cf-bola {
  width: 34px;
  height: 34px;
  border-radius: 12px;
  font-size: 1rem;
}
.aq-cf-nome {
  margin: 0;
  min-width: 0;
  font-size: 1.02rem;
  font-weight: 800;
  line-height: 1.2;
  letter-spacing: -0.01em;
}
.aq-cf-corpo {
  display: flex;
  flex-direction: column;
  gap: 14px;
}
.aq-cf-principal {
  display: flex;
  flex-direction: column;
  align-items: flex-start;
  gap: 4px;
  padding: 12px 14px;
  border-radius: 18px;
  background: color-mix(in srgb, var(--aq-c) 9%, transparent);
  border: 1px solid color-mix(in srgb, var(--aq-c) 28%, transparent);
}
.aq-cf-num {
  font-size: 2.6rem;
  font-weight: 800;
  line-height: 1;
  letter-spacing: -0.035em;
  font-variant-numeric: tabular-nums;
}
.cv-page.p3 .aq-cf-var {
  font-size: 0.78rem;
}
.aq-cf-resto {
  display: flex;
  flex-direction: column;
  gap: 10px;
  min-width: 0;
}
.aq-cf-grade {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(min(100%, 112px), 1fr));
  gap: 8px;
  margin: 0;
}
.aq-cf-dinheiro {
  padding-top: 10px;
  border-top: 1px dashed rgb(var(--p3-azul-rgb) / 0.22);
}

/* o cartão da soma: largo, número maior; principal à esquerda no computador */
.aq-cf-destaque {
  grid-column: 1 / -1;
  padding: 22px;
  border-width: 2.5px;
}
.aq-cf-destaque .aq-cf-nome {
  font-size: 1.2rem;
}
.aq-cf-destaque .aq-cf-num {
  font-size: 3.2rem;
}
@media (min-width: 1024px) {
  .aq-cf-destaque .aq-cf-corpo {
    display: grid;
    grid-template-columns: minmax(200px, 260px) minmax(0, 1fr);
    align-items: start;
    gap: 18px;
  }
  .aq-cf-destaque .aq-cf-principal {
    height: 100%;
    justify-content: center;
  }
}

:global(.dark .aq-cf) {
  background: linear-gradient(
      180deg,
      color-mix(in srgb, var(--aq-c) 22%, transparent),
      transparent 96px
    ),
    rgba(7, 9, 18, 0.9);
  border-color: color-mix(in srgb, var(--aq-c) 70%, transparent);
  box-shadow:
    inset 0 1px 0 rgba(255, 255, 255, 0.1),
    0 16px 30px -22px rgba(0, 0, 0, 0.9);
}
:global(.dark .aq-cf-principal) {
  background: color-mix(in srgb, var(--aq-c) 16%, transparent);
  border-color: color-mix(in srgb, var(--aq-c) 45%, transparent);
}
:global(.dark .aq-cf-dinheiro) {
  border-top-color: rgba(255, 255, 255, 0.16);
}
</style>
