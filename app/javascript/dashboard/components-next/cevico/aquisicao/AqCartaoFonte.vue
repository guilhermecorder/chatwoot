<script setup>
// 🧭 item 448 → 451 — o CARTÃO de uma fonte na Visão geral.
// 🧭 item 451 (02/12), ele: barra horizontal "eu odeio"; "subiu X%/caiu
// X%… não me interessa", quer a CONVERSÃO entre as etapas; "mais
// espaçamento, respiro", "o número dentro do quadradinho precisa de
// margem". Então o cartão agora tem:
//   • AGENDAMENTOS grande + um ANEL: de cada 100 contatos, quantos agendam;
//   • três grupos de quadradinhos seguindo a jornada (Contato · Agenda ·
//     Cirurgia), cada etapa com o número e a conversão ("61% dos
//     contatos"), número com folga e que encolhe sem estourar;
//   • "No período" à parte (cirurgias e cirurgias marcadas no período, de
//     qualquer turma) e o dinheiro só na fonte com verba;
//   • como a fonte foi reconhecida (clique, mensagem do anúncio, pelo
//     número, equipe), com um "?" que explica; na "Sem origem", a rosca
//     dos MOTIVOS, para ficar à vista por que aquilo não tem origem.
// destaque = o cartão "Resultados" (a soma), largo e na frente.
// O cartão chega pronto de cartaoFonte (helper/cevicoAquisicao.js).
import { ref } from 'vue';
import P3Anel from 'dashboard/components-next/cevico/painel3/P3Anel.vue';
import P3Donut from 'dashboard/components-next/cevico/painel3/P3Donut.vue';
import { formatarNumero } from 'dashboard/helper/cevicoAquisicao';

const props = defineProps({
  cartao: { type: Object, required: true },
  destaque: { type: Boolean, default: false },
});

const ajuda = ref(false);
const ajudaId = `aq-cf-ajuda-${props.cartao.key}`;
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
      <!-- agendamentos + o anel da conversão-chave -->
      <div class="aq-cf-principal">
        <div class="aq-cf-principal-num">
          <span class="aq-rot">
            <span class="i-lucide-calendar-check" aria-hidden="true" />
            Agendamentos
          </span>
          <b class="aq-cf-num">{{ cartao.principal.texto }}</b>
        </div>
        <P3Anel
          v-if="cartao.anel.pct !== null"
          :pct="cartao.anel.pct"
          :tamanho="destaque ? 104 : 88"
          :espessura="9"
          :rotulo="cartao.anel.rotulo"
        />
      </div>

      <div class="aq-cf-grupos">
        <section
          v-for="g in cartao.grupos"
          :key="g.key"
          class="aq-cf-grupo"
          :aria-label="g.label"
        >
          <h4 class="aq-cf-grupo-t">
            <span :class="g.icone" aria-hidden="true" />
            {{ g.label }}
          </h4>
          <ol class="aq-cf-etapas">
            <li
              v-for="e in g.etapas"
              :key="e.key"
              class="aq-q"
              :class="{ 'aq-q-zero': !e.valor }"
            >
              <span class="aq-q-rot">{{ e.label }}</span>
              <b class="aq-q-num">{{ e.texto }}</b>
              <span v-if="e.taxa" class="aq-q-taxa">
                <b>{{ e.taxa.texto }}</b>
                {{ e.taxa.frase }}
              </span>
            </li>
          </ol>
        </section>
      </div>

      <section
        v-if="cartao.atividade.length"
        class="aq-cf-faixa"
        aria-label="Aconteceu no período"
      >
        <h4 class="aq-cf-grupo-t">
          <span class="i-lucide-activity" aria-hidden="true" />
          Aconteceu no período
        </h4>
        <dl class="aq-cf-linha">
          <div v-for="a in cartao.atividade" :key="a.key" class="aq-q">
            <dt class="aq-q-rot">
              <span :class="a.icone" aria-hidden="true" />
              {{ a.label }}
            </dt>
            <dd class="aq-q-num">{{ a.texto }}</dd>
          </div>
        </dl>
      </section>

      <section
        v-if="cartao.dinheiro.length"
        class="aq-cf-faixa"
        aria-label="Dinheiro"
      >
        <h4 class="aq-cf-grupo-t">
          <span class="i-lucide-wallet" aria-hidden="true" />
          Dinheiro
        </h4>
        <dl class="aq-cf-linha">
          <div
            v-for="m in cartao.dinheiro"
            :key="m.key"
            class="aq-q"
            :class="{ 'aq-q-chave': m.chave }"
          >
            <dt class="aq-q-rot">{{ m.label }}</dt>
            <dd class="aq-q-num">{{ m.texto }}</dd>
            <dd v-if="m.sub" class="aq-q-taxa">{{ m.sub }} de receita</dd>
          </div>
        </dl>
      </section>

      <!-- como a fonte foi reconhecida -->
      <div v-if="cartao.evidencias.length" class="aq-cf-rastro">
        <p class="aq-cf-rastro-linha">
          <span class="i-lucide-fingerprint flex-none" aria-hidden="true" />
          <span class="min-w-0">
            <span
              v-for="(ev, i) in cartao.evidencias"
              :key="ev.key"
              class="aq-cf-ev"
            >
              {{ ev.label }} <b>{{ formatarNumero(ev.valor) }}</b>
              <span v-if="i < cartao.evidencias.length - 1" aria-hidden="true">
                ·
              </span>
            </span>
          </span>
          <button
            type="button"
            class="aq-cf-ajuda"
            :aria-expanded="ajuda"
            :aria-controls="ajudaId"
            title="Como a fonte foi reconhecida"
            @click="ajuda = !ajuda"
          >
            <span class="i-lucide-circle-help" aria-hidden="true" />
            <span class="sr-only">Como a fonte foi reconhecida</span>
          </button>
        </p>
        <p v-if="ajuda" :id="ajudaId" class="aq-cf-ajuda-texto">
          Como cada agendamento foi ligado a esta fonte. Clique: veio do anúncio
          com carimbo automático. Mensagem do anúncio: a primeira mensagem é a
          pronta do anúncio. Pelo número: escreveu primeiro no número desta
          fonte. Equipe: a equipe marcou a origem.
        </p>
      </div>

      <!-- por que ficou sem origem -->
      <section
        v-if="cartao.motivos.length"
        class="aq-cf-faixa"
        aria-label="Por que ficou sem origem"
      >
        <h4 class="aq-cf-grupo-t">
          <span class="i-lucide-search-x" aria-hidden="true" />
          Por que sem origem
        </h4>
        <P3Donut
          :slices="cartao.motivos"
          :size="116"
          :thickness="13"
          unit="agendamentos"
        />
      </section>

      <p v-if="!cartao.temDados" class="aq-mudo m-0">Nada no período.</p>
    </div>
  </article>
</template>

<style scoped>
.aq-cf {
  display: flex;
  flex-direction: column;
  gap: 18px;
  min-width: 0;
  padding: 20px;
  border-radius: 26px;
  color: var(--p3-tinta);
  background: linear-gradient(
      180deg,
      color-mix(in srgb, var(--aq-c) 12%, transparent),
      transparent 110px
    ),
    rgba(255, 255, 255, 0.94);
  border: 2px solid color-mix(in srgb, var(--aq-c) 50%, transparent);
  box-shadow:
    inset 0 1px 0 #fff,
    0 16px 30px -22px rgba(11, 26, 64, 0.5);
}
@media (max-width: 479px) {
  .aq-cf {
    padding: 16px 14px;
  }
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
  font-size: 1.05rem;
  font-weight: 800;
  line-height: 1.2;
  letter-spacing: -0.01em;
}
.aq-cf-corpo {
  display: flex;
  flex-direction: column;
  gap: 20px;
  min-width: 0;
}
.aq-cf-principal {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 12px 16px;
  padding: 14px 16px;
  border-radius: 20px;
  background: color-mix(in srgb, var(--aq-c) 9%, transparent);
  border: 1px solid color-mix(in srgb, var(--aq-c) 28%, transparent);
}
.aq-cf-principal-num {
  display: flex;
  flex-direction: column;
  gap: 6px;
  min-width: 0;
}
.aq-cf-num {
  font-size: clamp(2.2rem, 1.6rem + 2vw, 2.8rem);
  font-weight: 800;
  line-height: 1;
  letter-spacing: -0.035em;
  font-variant-numeric: tabular-nums;
  white-space: nowrap;
}
.aq-cf-grupos {
  display: flex;
  flex-direction: column;
  gap: 18px;
  min-width: 0;
}
.aq-cf-grupo,
.aq-cf-faixa {
  display: flex;
  flex-direction: column;
  gap: 10px;
  min-width: 0;
}
.aq-cf-faixa {
  padding-top: 16px;
  border-top: 1px dashed rgb(var(--p3-azul-rgb) / 0.22);
}
.aq-cf-grupo-t {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  margin: 0;
  font-size: 0.74rem;
  font-weight: 800;
  letter-spacing: 0.04em;
  text-transform: uppercase;
  color: var(--p3-tinta-2);
}
.aq-cf-etapas,
.aq-cf-linha {
  display: grid;
  gap: 10px;
  margin: 0;
  padding: 0;
  list-style: none;
  grid-template-columns: repeat(auto-fit, minmax(min(100%, 116px), 1fr));
}
/* R$ é mais comprido: quadradinho mais largo para o número caber */
.aq-cf-linha {
  grid-template-columns: repeat(auto-fit, minmax(min(100%, 140px), 1fr));
}

/* como a fonte foi reconhecida */
.aq-cf-rastro {
  display: flex;
  flex-direction: column;
  gap: 8px;
}
.aq-cf-rastro-linha {
  display: flex;
  align-items: flex-start;
  gap: 8px;
  margin: 0;
  font-size: 0.76rem;
  font-weight: 600;
  line-height: 1.5;
  color: var(--p3-tinta-2);
}
.aq-cf-rastro-linha > .i-lucide-fingerprint {
  margin-top: 3px;
}
.aq-cf-ev b {
  font-weight: 800;
  font-variant-numeric: tabular-nums;
  color: var(--p3-tinta);
}
.aq-cf-ajuda {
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
.aq-cf-ajuda[aria-expanded='true'] {
  color: #fff;
  background: #2563eb;
}
.aq-cf-ajuda-texto {
  margin: 0;
  padding: 10px 12px;
  border-radius: 14px;
  font-size: 0.76rem;
  line-height: 1.45;
  color: var(--p3-tinta-2);
  background: rgb(var(--p3-azul-rgb) / 0.06);
}

/* o cartão da soma: largo; os três grupos lado a lado no computador */
.aq-cf-destaque {
  grid-column: 1 / -1;
  padding: 24px;
  border-width: 2.5px;
}
.aq-cf-destaque .aq-cf-nome {
  font-size: 1.2rem;
}
@media (min-width: 1024px) {
  .aq-cf-destaque .aq-cf-corpo {
    display: grid;
    grid-template-columns: minmax(220px, 280px) minmax(0, 1fr);
    gap: 24px;
  }
  .aq-cf-destaque .aq-cf-principal {
    flex-direction: column;
    align-items: flex-start;
    justify-content: center;
    grid-row: span 3;
    align-self: start;
  }
  .aq-cf-destaque .aq-cf-grupos {
    display: grid;
    grid-template-columns: repeat(3, minmax(0, 1fr));
    gap: 20px;
  }
  .aq-cf-destaque .aq-cf-faixa,
  .aq-cf-destaque .aq-cf-rastro,
  .aq-cf-destaque > .aq-cf-corpo > .aq-mudo {
    grid-column: 2;
  }
}
@media (min-width: 640px) and (max-width: 1023px) {
  .aq-cf-destaque .aq-cf-grupos {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(240px, 1fr));
    gap: 18px;
  }
}

:global(.dark .aq-cf) {
  background: linear-gradient(
      180deg,
      color-mix(in srgb, var(--aq-c) 20%, transparent),
      transparent 110px
    ),
    rgba(7, 9, 18, 0.9);
  border-color: color-mix(in srgb, var(--aq-c) 65%, transparent);
  box-shadow:
    inset 0 1px 0 rgba(255, 255, 255, 0.1),
    0 16px 30px -22px rgba(0, 0, 0, 0.9);
}
:global(.dark .aq-cf-principal) {
  background: color-mix(in srgb, var(--aq-c) 16%, transparent);
  border-color: color-mix(in srgb, var(--aq-c) 45%, transparent);
}
:global(.dark .aq-cf-faixa) {
  border-top-color: rgba(255, 255, 255, 0.16);
}
:global(.dark .aq-cf-grupo-t),
:global(.dark .aq-cf-rastro-linha),
:global(.dark .aq-cf-ajuda-texto) {
  color: #cbd5e1;
}
:global(.dark .aq-cf-ajuda) {
  color: #cbd5e1;
  background: rgba(255, 255, 255, 0.1);
}
:global(.dark .aq-cf-ajuda-texto) {
  background: rgba(255, 255, 255, 0.05);
}
</style>
