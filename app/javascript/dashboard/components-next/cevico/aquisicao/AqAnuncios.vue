<script setup>
// 🧭 item 446 → 448 → 451 — ANÚNCIOS (análise de criativo), ambiente do
// Detalhe por fonte.
// 🧭 item 451 (02/12), ele: prefere QUADRADINHOS (cartões em grade) com as
// principais informações, não a lista comprida; o número encostava na
// borda; o painel da direita esticava até o fim de 88 itens. Então:
//   • GRADE de cartões (2–4 colunas conforme a largura; 1 no celular):
//     miniatura, nome (até 2 linhas), AGENDAMENTOS em destaque e seis
//     números com rótulo: custo por lead, custo por agendamento,
//     % de agendamento (a cada 100 leads), CTR, gancho (3 s), retenção;
//   • 12 por vez com "Ver mais"; sem verba e sem resultado, por último;
//   • CAMPEÕES (chips): mais agendamentos, melhor custo por agendamento,
//     melhor % de agendamento, melhor CTR, melhor gancho, melhor retenção,
//     melhor custo por lead. Base mínima para não premiar anúncio com 1 lead
//     (custo e %: 5 leads; CTR, gancho e retenção: 1.000 impressões). O 1º,
//     2º e 3º ganham medalha com o número (nunca só a cor);
//   • o anúncio escolhido (AqAnuncioDetalhe): ao lado e parado (sticky, com
//     altura própria) no computador; no celular, logo abaixo do cartão.
// "Criativos" leva à Central de Criativos (gancho, corpo e CTA).
import { ref, computed, watch, onMounted, onBeforeUnmount } from 'vue';
import AqSecao from './AqSecao.vue';
import AqAnuncioDetalhe from './AqAnuncioDetalhe.vue';
import {
  BASE_IMPRESSOES,
  BASE_MINIMA,
  CAMPEOES,
  anunciosCampeoes,
  campeoesUteis,
  formatarNumero,
} from 'dashboard/helper/cevicoAquisicao';

const props = defineProps({
  anuncios: { type: Array, default: () => [] },
  // { key, label, cor, icone }
  fonte: { type: Object, required: true },
});

const POR_VEZ = 12;
const filtro = ref(CAMPEOES[0].key);
const quantos = ref(POR_VEZ);

const filtros = computed(() => campeoesUteis(props.anuncios));
const filtroOk = computed(() =>
  filtros.value.some(c => c.key === filtro.value)
    ? filtro.value
    : filtros.value[0].key
);
const grade = computed(() => anunciosCampeoes(props.anuncios, filtroOk.value));
const visiveis = computed(() => grade.value.cartoes.slice(0, quantos.value));
const resto = computed(() => grade.value.cartoes.length - quantos.value);

// o escolhido: abre no 1º da grade
const escolhido = ref(null);
const inicial = () => {
  quantos.value = POR_VEZ;
  escolhido.value = grade.value.cartoes[0]?.key ?? null;
};
watch(() => props.anuncios, inicial, { immediate: true });
const escolherFiltro = k => {
  filtro.value = k;
  quantos.value = POR_VEZ;
  escolhido.value = grade.value.cartoes[0]?.key ?? null;
};
const alvo = computed(
  () => grade.value.cartoes.find(c => c.key === escolhido.value) || null
);

// computador (≥ 1024 px): detalhe ao lado; celular: abaixo do cartão
const largo = ref(true);
let mq = null;
const medir = () => {
  largo.value = !mq || mq.matches;
};
onMounted(() => {
  if (typeof window === 'undefined' || !window.matchMedia) return;
  mq = window.matchMedia('(min-width: 1024px)');
  medir();
  mq.addEventListener?.('change', medir);
});
onBeforeUnmount(() => mq?.removeEventListener?.('change', medir));

// miniaturas da Meta vencem: a que não carregar vira o ícone
const quebradas = ref(new Set());
const quebrou = k => {
  quebradas.value = new Set([...quebradas.value, k]);
};
const temFoto = c => c?.item?.miniatura && !quebradas.value.has(c.key);
const iconeFormato = a =>
  a?.formato === 'video' ? 'i-lucide-clapperboard' : 'i-lucide-image';
const plural = n => (n === 1 ? 'agendamento' : 'agendamentos');
const baseTexto = computed(() => {
  const c = grade.value.filtro;
  if (c.key === 'agendaram') return '';
  if (['ctr_link', 'gancho', 'retencao_media'].includes(c.key))
    return `Vale só anúncio com ${formatarNumero(BASE_IMPRESSOES)} impressões ou mais (${grade.value.naBase} na base).`;
  return `Vale só anúncio com ${BASE_MINIMA} leads ou mais (${grade.value.naBase} na base).`;
});
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <AqSecao
    id="anuncios"
    :nivel="3"
    :cor="fonte.cor"
    titulo="Anúncios"
    subtitulo="Os criativos e os campeões de cada número."
    icone="i-lucide-clapperboard"
  >
    <template #acoes>
      <router-link
        :to="{ name: 'creatives_reports' }"
        class="p3-botao"
        title="Abrir na Central de Criativos"
      >
        <span class="i-lucide-external-link" aria-hidden="true" />
        Criativos
      </router-link>
    </template>

    <p v-if="!grade.cartoes.length" class="aq-vazio">
      <span class="i-lucide-inbox" aria-hidden="true" />
      Nenhum anúncio rodou no período.
    </p>
    <template v-else>
      <div class="aq-an-filtros" role="group" aria-label="Campeões">
        <button
          v-for="c in filtros"
          :key="c.key"
          type="button"
          class="aq-chip"
          :style="{ '--aq-c': fonte.cor }"
          :aria-pressed="filtroOk === c.key"
          @click="escolherFiltro(c.key)"
        >
          <span
            :class="
              c.key === 'agendaram' ? 'i-lucide-trophy' : 'i-lucide-medal'
            "
            aria-hidden="true"
          />
          {{ c.label }}
        </button>
      </div>
      <p v-if="baseTexto" class="aq-mudo aq-an-base">
        <span class="i-lucide-info flex-none" aria-hidden="true" />
        {{ baseTexto }}
      </p>

      <div class="aq-an-duo" :class="{ 'aq-an-duo-largo': largo }">
        <div class="min-w-0">
          <ol class="aq-an-grade" :style="{ '--aq-c': fonte.cor }">
            <template v-for="c in visiveis" :key="c.key">
              <li>
                <button
                  type="button"
                  class="aq-it aq-an-it"
                  :class="{
                    'aq-it-on': escolhido === c.key,
                    'aq-an-sem-algo': c.semAlgo,
                  }"
                  :aria-pressed="escolhido === c.key"
                  @click="escolhido = c.key"
                >
                  <span class="aq-an-topo">
                    <img
                      v-if="temFoto(c)"
                      :src="c.item.miniatura"
                      alt=""
                      loading="lazy"
                      class="aq-an-foto"
                      @error="quebrou(c.key)"
                    />
                    <span
                      v-else
                      class="aq-an-foto aq-an-sem"
                      aria-hidden="true"
                    >
                      <span :class="iconeFormato(c.item)" />
                    </span>
                    <span class="aq-an-textos">
                      <span
                        v-if="c.medalha"
                        class="aq-medalha"
                        :class="`aq-medalha-${c.medalha}`"
                      >
                        <span class="i-lucide-medal" aria-hidden="true" />
                        {{ c.medalha }}º
                      </span>
                      <span class="aq-it-nome" :title="c.nome">
                        {{ c.nome }}
                      </span>
                    </span>
                  </span>
                  <span class="aq-an-ag">
                    <b>{{ formatarNumero(c.agendaram) }}</b>
                    <small>{{ plural(c.agendaram) }}</small>
                    <small v-if="c.semAlgo" class="aq-an-tag">
                      sem resultado
                    </small>
                  </span>
                  <span class="aq-qs aq-an-qs">
                    <span
                      v-for="n in c.numeros"
                      :key="n.key"
                      class="aq-q aq-q-p"
                      :class="{ 'aq-q-chave': n.chave, 'aq-q-foco': n.foco }"
                    >
                      <small class="aq-q-rot">{{ n.label }}</small>
                      <b class="aq-q-num">{{ n.texto }}</b>
                    </span>
                  </span>
                </button>
              </li>
              <!-- celular: o detalhe logo abaixo do cartão escolhido -->
              <li v-if="!largo && escolhido === c.key" class="aq-an-inline">
                <AqAnuncioDetalhe
                  :anuncio="c.item"
                  :fonte="fonte"
                  :medalha="c.medalha"
                />
              </li>
            </template>
          </ol>

          <div
            v-if="resto > 0 || quantos > POR_VEZ"
            class="flex flex-wrap items-center gap-2 mt-4"
          >
            <button
              v-if="resto > 0"
              type="button"
              class="p3-botao"
              @click="quantos += POR_VEZ"
            >
              <span class="i-lucide-chevron-down" aria-hidden="true" />
              Ver mais ({{ resto }})
            </button>
            <button
              v-if="quantos > POR_VEZ"
              type="button"
              class="p3-botao"
              @click="quantos = POR_VEZ"
            >
              <span class="i-lucide-chevron-up" aria-hidden="true" />
              Ver menos
            </button>
          </div>
        </div>

        <!-- computador: o escolhido ao lado, parado e com altura própria -->
        <aside v-if="largo && alvo" class="aq-an-lado">
          <AqAnuncioDetalhe
            :anuncio="alvo.item"
            :fonte="fonte"
            :medalha="alvo.medalha"
          />
        </aside>
      </div>
    </template>
  </AqSecao>
</template>

<style scoped>
.aq-an-filtros {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
  margin-bottom: 10px;
}
.aq-an-base {
  display: flex;
  align-items: center;
  gap: 6px;
  margin: 0 0 14px;
  font-size: 0.76rem;
}
.aq-an-duo {
  display: grid;
  gap: 20px;
  grid-template-columns: minmax(0, 1fr);
  align-items: start;
}
.aq-an-duo-largo {
  grid-template-columns: minmax(0, 1fr) minmax(320px, 400px);
  gap: 24px;
}
/* o detalhe NÃO estica: altura própria, parado ao rolar */
.aq-an-lado {
  position: sticky;
  top: 16px;
  align-self: start;
  max-height: calc(100vh - 32px);
  overflow-y: auto;
  border-radius: 24px;
}
.aq-an-grade {
  display: grid;
  gap: 16px;
  margin: 0;
  padding: 0;
  list-style: none;
  grid-template-columns: repeat(auto-fill, minmax(min(100%, 250px), 1fr));
}
.aq-an-inline {
  grid-column: 1 / -1;
}
.aq-an-topo {
  display: flex;
  align-items: flex-start;
  gap: 12px;
  min-width: 0;
}
.aq-an-foto {
  flex: none;
  width: 56px;
  height: 56px;
  border-radius: 14px;
  object-fit: cover;
  background: rgb(var(--p3-azul-rgb) / 0.08);
  border: 1px solid rgb(var(--p3-azul-rgb) / 0.14);
}
.aq-an-sem {
  display: inline-grid;
  place-items: center;
  font-size: 1.1rem;
  color: var(--p3-tinta-2);
}
.aq-an-textos {
  display: flex;
  flex: 1;
  flex-direction: column;
  align-items: flex-start;
  gap: 4px;
  min-width: 0;
}
.aq-an-ag {
  display: flex;
  flex-wrap: wrap;
  align-items: baseline;
  gap: 4px 8px;
  padding: 10px 14px;
  border-radius: 16px;
  background: color-mix(in srgb, var(--aq-c) 9%, transparent);
  border: 1px solid color-mix(in srgb, var(--aq-c) 26%, transparent);
}
.aq-an-ag b {
  font-size: 1.8rem;
  font-weight: 800;
  line-height: 1;
  letter-spacing: -0.03em;
  font-variant-numeric: tabular-nums;
}
.aq-an-ag small {
  font-size: 0.74rem;
  font-weight: 700;
  color: var(--p3-tinta-2);
}
.aq-an-tag {
  margin-left: auto;
}
.cv-page.p3 .aq-an-qs {
  grid-template-columns: repeat(2, minmax(0, 1fr));
}
@container (min-width: 250px) {
  .cv-page.p3 .aq-an-qs {
    grid-template-columns: repeat(3, minmax(0, 1fr));
  }
}
.aq-an-it {
  container-type: inline-size;
}
.aq-an-sem-algo {
  opacity: 0.72;
}
:global(.dark .aq-an-ag) {
  background: color-mix(in srgb, var(--aq-c) 16%, transparent);
  border-color: color-mix(in srgb, var(--aq-c) 40%, transparent);
}
:global(.dark .aq-an-ag small) {
  color: #cbd5e1;
}
</style>
