<script setup>
// 🧭 item 457 (02/12) — um BLOCO da jornada no Painel Aquisição, no mesmo
// molde do bloco do Meu Painel 3 (P3BlocoFunil), que ele aprovou: "4
// indicadores maiores, principais, e um indicador de conversão em
// destaque… traz contraste, traz direção ao olho". Quadros numerados à
// esquerda (número com folga + conversão em pílula + linha do período) e o
// cartão azul-escuro da conversão do bloco à direita, com os passos. No
// bloco da cirurgia, a faixa "Aconteceu no período" (fora da conversão).
// O bloco chega pronto de jornadaFonte (helper/cevicoAquisicao.js).
import { computed } from 'vue';
import CompareLine from 'dashboard/components-next/cevico/CompareLine.vue';
import { formatarTaxa } from 'dashboard/helper/cevicoAquisicao';

const props = defineProps({
  bloco: { type: Object, required: true },
  rotulos: { type: Array, default: () => [] },
  // id único da fonte (dois blocos iguais em fontes diferentes)
  fonteKey: { type: String, default: 'total' },
});

const idTitulo = computed(() => `aq-bl-${props.fonteKey}-${props.bloco.key}`);
// número ímpar de quadros: o último ocupa a linha toda (sem buraco na grade)
const sobra = i =>
  props.bloco.quadros.length % 2 === 1 && i === props.bloco.quadros.length - 1;
const principalTexto = computed(() => {
  const p = props.bloco.principal || {};
  if (p.texto !== undefined) return p.texto;
  return p.pct === null || p.pct === undefined ? null : formatarTaxa(p.pct);
});
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <section class="aq-bl" :aria-labelledby="idTitulo">
    <h4 :id="idTitulo" class="aq-bl-titulo">
      <span>{{ bloco.de }}</span>
      <span class="i-lucide-arrow-right aq-bl-seta" aria-hidden="true" />
      <span class="sr-only">até</span>
      <span>{{ bloco.para }}</span>
    </h4>

    <div v-if="bloco.quadros.length" class="p3-duo p3-duo-3-2">
      <div class="p3-quatro">
        <div
          v-for="(q, i) in bloco.quadros"
          :key="q.chave"
          class="p3-etapa aq-bl-q"
          :class="{
            'aq-bl-largo': q.largo || sobra(i),
            'aq-bl-chave': q.chaveDoBloco,
          }"
        >
          <span class="aq-bl-topo">
            <span class="p3-etapa-n">{{ q.n }}</span>
            <span v-if="q.pilulas.length" class="aq-bl-pilulas">
              <span v-for="p in q.pilulas" :key="p.chave" class="p3-taxa">
                {{ p.texto }}
              </span>
            </span>
          </span>
          <span class="aq-bl-rot">{{ q.rotulo }}</span>
          <span class="aq-bl-corpo">
            <span class="aq-bl-numero">
              <span
                class="p3-num aq-bl-num"
                :class="{ 'aq-bl-num-rs': bloco.dinheiro }"
              >
                {{ q.texto }}
              </span>
              <span v-if="q.medida" class="aq-bl-medida">{{ q.medida }}</span>
            </span>
            <span v-if="q.serie.length" class="aq-bl-spark">
              <CompareLine
                :values="q.serie"
                :labels="rotulos"
                :height="q.largo ? 72 : 64"
                :legend="false"
                :axis-headroom="1.1"
                color="#3b82f6"
                bare
              />
            </span>
          </span>
        </div>
      </div>

      <div class="p3-conv aq-bl-conv">
        <span class="aq-bl-conv-rot">Conversão do bloco</span>
        <span v-if="principalTexto === null" class="p3-sem-base">
          Sem base ainda
        </span>
        <span v-else class="p3-num p3-num-g">{{ principalTexto }}</span>
        <span class="aq-bl-conv-frase">{{ bloco.principal.frase }}</span>
        <span v-if="bloco.passos.length" class="aq-bl-conv-passos">
          <span v-for="p in bloco.passos" :key="p.rotulo" class="p3-conv-linha">
            <span>{{ p.rotulo }}</span>
            <strong>{{ p.texto }}</strong>
          </span>
        </span>
      </div>
    </div>

    <!-- o que aconteceu no período, fora da conversão -->
    <div
      v-if="bloco.atividade.length"
      class="aq-bl-ativ"
      :class="{ 'aq-bl-ativ-so': !bloco.quadros.length }"
      role="group"
      :aria-labelledby="`${idTitulo}-ativ`"
    >
      <p :id="`${idTitulo}-ativ`" class="aq-bl-ativ-t">
        <span class="i-lucide-calendar-check" aria-hidden="true" />
        Aconteceu no período
        <small>fora da conversão</small>
      </p>
      <div class="aq-bl-ativ-grade">
        <div
          v-for="a in bloco.atividade"
          :key="a.chave"
          class="aq-bl-ativ-item"
        >
          <span class="aq-bl-ativ-rot">{{ a.rotulo }}</span>
          <span class="aq-bl-ativ-corpo">
            <b class="aq-bl-ativ-num">{{ a.texto }}</b>
            <span v-if="a.serie.length" class="aq-bl-ativ-spark">
              <CompareLine
                :values="a.serie"
                :labels="rotulos"
                :height="40"
                :legend="false"
                :axis-headroom="1.1"
                color="#3b82f6"
                bare
              />
            </span>
          </span>
        </div>
      </div>
    </div>
  </section>
</template>

<style scoped>
.aq-bl {
  min-width: 0;
}
.aq-bl-titulo {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 4px 10px;
  margin: 0 0 20px;
  font-size: clamp(1.1rem, 1rem + 0.5vw, 1.35rem);
  line-height: 1.2;
  font-weight: 700;
  letter-spacing: -0.015em;
  color: var(--p3-tinta);
}
.aq-bl-seta {
  flex: none;
  font-size: 1.1em;
  color: var(--p3-azul);
}
.aq-bl-q {
  min-width: 0;
}
/* o quadro que mais importa no bloco ocupa a linha toda */
.aq-bl-largo {
  grid-column: 1 / -1;
}
/* o quadro-chave do dinheiro (custo por agendamento): azul clarinho */
.cv-page.p3 .aq-bl-chave {
  background: rgb(var(--p3-azul-rgb) / 0.08);
  border-color: rgb(var(--p3-azul-rgb) / 0.4);
}
.aq-bl-chave .aq-bl-num {
  color: #1d4ed8;
}
.aq-bl-topo {
  display: flex;
  flex-wrap: wrap;
  align-items: flex-start;
  justify-content: space-between;
  gap: 6px;
  min-width: 0;
}
.aq-bl-pilulas {
  display: flex;
  flex: 1 1 0;
  flex-wrap: wrap;
  justify-content: flex-end;
  gap: 4px;
  min-width: 0;
}
@container (max-width: 190px) {
  .aq-bl-pilulas {
    justify-content: flex-start;
  }
  .aq-bl-q .aq-bl-pilulas .p3-taxa {
    white-space: normal;
  }
}
.aq-bl-rot {
  font-size: 0.82rem;
  font-weight: 600;
  line-height: 1.3;
  color: var(--p3-tinta-2);
  overflow-wrap: anywhere;
}
.aq-bl-medida {
  font-size: 0.72rem;
  line-height: 1.3;
  color: var(--p3-tinta-2);
}
.aq-bl-corpo {
  display: flex;
  flex-direction: column;
  gap: 8px;
  min-width: 0;
}
.aq-bl-numero {
  display: flex;
  flex-direction: column;
  gap: 6px;
  min-width: 0;
}
.aq-bl-spark {
  display: block;
  min-width: 0;
  overflow: hidden;
}
.aq-bl-spark :deep(svg) {
  max-width: 100%;
}
@container (min-width: 230px) {
  .aq-bl-corpo {
    flex-direction: row;
    align-items: center;
    gap: 12px;
  }
  .aq-bl-numero {
    flex: 1 0 auto;
  }
  .aq-bl-spark {
    flex: 0 1 52%;
    min-width: 96px;
  }
  .p3-raiz .aq-bl-num.p3-num {
    font-size: clamp(1.4rem, 13cqi, 2.3rem);
  }
  /* R$ é mais comprido: um degrau menor para nunca cortar */
  .p3-raiz .aq-bl-num-rs.p3-num {
    font-size: clamp(1.2rem, 10cqi, 1.9rem);
  }
}
.p3-raiz .aq-bl-num-rs.p3-num {
  font-size: clamp(1.1rem, 12cqi, 1.9rem);
}
/* o cartão azul da conversão */
.aq-bl-conv {
  min-width: 0;
}
.aq-bl-conv-rot {
  font-size: 0.8rem;
  font-weight: 600;
  color: rgba(255, 255, 255, 0.82);
}
.aq-bl-conv-frase {
  margin-top: -6px;
  font-size: 0.95rem;
  font-weight: 600;
  line-height: 1.3;
  overflow-wrap: anywhere;
}
.aq-bl-conv-passos {
  display: flex;
  flex-direction: column;
  gap: 10px;
  margin-top: auto;
}
.aq-bl-conv-passos .p3-conv-linha > span {
  min-width: 0;
  overflow-wrap: anywhere;
}
/* "Aconteceu no período": faixa discreta separada por um fio */
.aq-bl-ativ {
  display: flex;
  flex-direction: column;
  gap: 14px;
  min-width: 0;
  margin-top: 24px;
  padding-top: 20px;
  border-top: 1px dashed rgb(var(--p3-azul-rgb, 37 99 235) / 0.22);
}
.aq-bl-ativ-so {
  margin-top: 0;
  padding-top: 0;
  border-top: 0;
}
.aq-bl-ativ-t {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 4px 8px;
  margin: 0;
  font-size: 0.82rem;
  font-weight: 700;
  color: var(--p3-tinta);
}
.aq-bl-ativ-t small {
  font-size: 0.72rem;
  font-weight: 600;
  color: var(--p3-tinta-2);
}
.aq-bl-ativ-grade {
  display: grid;
  gap: 16px;
  grid-template-columns: repeat(auto-fit, minmax(min(100%, 180px), 1fr));
}
.aq-bl-ativ-item {
  display: flex;
  flex-direction: column;
  gap: 6px;
  min-width: 0;
  padding: 12px 14px;
  border-radius: 16px;
  background: rgb(var(--p3-azul-rgb, 37 99 235) / 0.04);
  border: 1px solid rgb(var(--p3-azul-rgb, 37 99 235) / 0.1);
}
.aq-bl-ativ-rot {
  font-size: 0.74rem;
  font-weight: 600;
  line-height: 1.25;
  color: var(--p3-tinta-2);
}
.aq-bl-ativ-corpo {
  display: flex;
  align-items: center;
  gap: 10px;
  min-width: 0;
}
.aq-bl-ativ-num {
  flex: none;
  font-size: 1.35rem;
  font-weight: 800;
  line-height: 1;
  letter-spacing: -0.02em;
  white-space: nowrap;
  font-variant-numeric: tabular-nums;
  color: var(--p3-tinta);
}
.aq-bl-ativ-spark {
  flex: 1 1 auto;
  min-width: 0;
  overflow: hidden;
}
:global(.dark .aq-bl-ativ) {
  border-top-color: rgb(255 255 255 / 0.14);
}
:global(.dark .aq-bl-ativ-item) {
  background: rgb(255 255 255 / 0.03);
  border-color: rgb(255 255 255 / 0.1);
}
:global(.dark .cv-page.p3 .aq-bl-chave) {
  background: rgb(96 165 250 / 0.12);
  border-color: rgb(96 165 250 / 0.4);
}
:global(.dark .aq-bl-chave .aq-bl-num) {
  color: #93c5fd;
}
</style>
