<script setup>
// 🧭 item 446 → 448 → 451 — DETALHE POR FONTE do Meu Painel · Aquisição:
// uma aba por fonte que aparece na Visão geral (a pílula do Painel 3,
// ícone + palavra + cor; a escolhida fica lembrada neste navegador). Para a
// fonte escolhida (GET crm/acquisition/detail?fonte=…, mesmo período), três
// AMBIENTES:
//   • Campanhas (AqCampanhas): no orgânico e na "Sem origem" são as ORIGENS;
//   • Anúncios (AqAnuncios), quando a fonte tem anúncios (Meta);
//   • Palavras-chave (Google): as palavras que trouxeram gente, em
//     quadradinhos (fechada por padrão).
// 🧭 item 451 (02/12), ele: "falta seletor de período ali", falta contraste
// e agrupamento entre os ambientes. Agora o cabeçalho tem a régua de período
// compacta, ligada ao MESMO período da página (mudar aqui muda a página
// inteira), e cada ambiente vem numa moldura com o fio na cor da fonte.
// Cada fonte já buscada fica guardada enquanto o período não muda (trocar de
// aba é instantâneo). Resposta de pedido antigo é jogada fora.
import { ref, computed, watch } from 'vue';
import CrmAPI from 'dashboard/api/crm';
import PeriodRuler from 'dashboard/components-next/cevico/PeriodRuler.vue';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import { periodParams } from 'dashboard/helper/cevicoPeriod';
import AqSecao from './AqSecao.vue';
import AqCampanhas from './AqCampanhas.vue';
import AqAnuncios from './AqAnuncios.vue';
import {
  GUARDA,
  cartoesPalavras,
  chaveDoPeriodo,
  guardar,
  lerGuardado,
  temDinheiro,
} from 'dashboard/helper/cevicoAquisicao';

const props = defineProps({
  // [{ key, label, cor, icone, paga }] (as fontes que aparecem)
  fontes: { type: Array, default: () => [] },
  periodo: { type: Object, required: true },
});

const emit = defineEmits(['update:periodo']);

const guardada = lerGuardado(GUARDA.fonte, '');
const valida = k => props.fontes.some(f => f.key === k);
const escolhida = ref(
  valida(guardada) ? guardada : props.fontes[0]?.key || 'meta_ads'
);
watch(
  () => props.fontes.map(f => f.key).join(','),
  () => {
    if (!valida(escolhida.value) && props.fontes.length)
      escolhida.value = props.fontes[0].key;
  }
);
const escolher = k => {
  escolhida.value = k;
  guardar(GUARDA.fonte, k);
};
const fonte = computed(
  () =>
    props.fontes.find(f => f.key === escolhida.value) || {
      key: escolhida.value,
      label: escolhida.value,
      cor: '#475569',
      icone: 'i-lucide-circle-dot',
    }
);

// ── a busca, com guarda por fonte + período ──
const guardado = ref({});
const carregando = ref(false);
// '' | 'sem_acesso' (403) | 'sem_backend' (404) | 'falhou'
const erro = ref('');
let seq = 0;
const chaveAtual = () => `${escolhida.value}|${chaveDoPeriodo(props.periodo)}`;
const carregar = async () => {
  const chave = chaveAtual();
  if (guardado.value[chave]) {
    erro.value = '';
    return;
  }
  seq += 1;
  const meu = seq;
  carregando.value = true;
  erro.value = '';
  try {
    const { data } = await CrmAPI.getAcquisitionDetail({
      fonte: escolhida.value,
      ...periodParams(props.periodo),
    });
    guardado.value = { ...guardado.value, [chave]: data || {} };
  } catch (error) {
    // erro de uma aba que a pessoa já deixou: não aparece na aba atual
    if (meu !== seq || chave !== chaveAtual()) return;
    const status = error?.response?.status;
    if (status === 403) erro.value = 'sem_acesso';
    else if (status === 404) erro.value = 'sem_backend';
    else erro.value = 'falhou';
  } finally {
    if (meu === seq) carregando.value = false;
  }
};
watch(
  () => chaveDoPeriodo(props.periodo),
  () => {
    // período novo: o guardado antigo sai (não misturar períodos)
    guardado.value = {};
    carregar();
  }
);
watch(escolhida, carregar, { immediate: true });

const dados = computed(() => guardado.value[chaveAtual()] || null);
const campanhas = computed(() => dados.value?.campanhas || []);
const anuncios = computed(() => dados.value?.anuncios || []);
const origens = computed(
  () => !temDinheiro(campanhas.value) && !fonte.value.paga
);
const palavras = computed(() => cartoesPalavras(dados.value?.palavras));
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <AqSecao
    id="detalhe"
    titulo="Detalhe por fonte"
    subtitulo="Campanhas, anúncios e palavras de cada fonte."
    icone="i-lucide-telescope"
    fixa
  >
    <template #acoes>
      <PeriodRuler
        class="aq-det-regua"
        :model-value="periodo"
        glass
        @update:model-value="v => emit('update:periodo', v)"
      />
    </template>

    <div class="aq-det-abas">
      <div class="p3-seg aq-det-seg" role="tablist" aria-label="Fonte">
        <button
          v-for="f in fontes"
          :key="f.key"
          type="button"
          role="tab"
          class="p3-seg-item"
          :aria-selected="escolhida === f.key"
          :aria-pressed="escolhida === f.key"
          @click="escolher(f.key)"
        >
          <span
            class="aq-bola aq-det-bola"
            :style="{ '--aq-c': f.cor }"
            aria-hidden="true"
          >
            <span :class="f.icone" />
          </span>
          {{ f.label }}
        </button>
      </div>
    </div>

    <div v-if="carregando && !dados" class="flex flex-col gap-4">
      <SkeletonPiece variant="title" />
      <div class="aq-det-esq">
        <SkeletonPiece
          v-for="i in 3"
          :key="i"
          variant="block"
          class="h-40"
          :order="i"
        />
      </div>
    </div>
    <p v-else-if="erro === 'sem_acesso'" class="aq-vazio">
      <span class="i-lucide-lock" aria-hidden="true" />
      Esta tela é só para quem cuida das campanhas.
    </p>
    <p v-else-if="erro === 'sem_backend'" class="aq-vazio">
      O servidor ainda não tem o detalhe.
    </p>
    <div
      v-else-if="erro === 'falhou'"
      class="aq-vazio flex flex-wrap items-center gap-3"
    >
      <span>Não consegui carregar esta fonte.</span>
      <button type="button" class="p3-botao" @click="carregar">
        <span class="i-lucide-refresh-cw" aria-hidden="true" />
        Tentar de novo
      </button>
    </div>

    <div v-else-if="dados" class="aq-det-ambientes">
      <p v-if="dados.aviso" class="p3-dica m-0">
        <span class="i-lucide-cloud-off text-lg flex-none" aria-hidden="true" />
        {{ dados.aviso }}
      </p>

      <AqCampanhas :campanhas="campanhas" :fonte="fonte" :origens="origens" />

      <AqAnuncios
        v-if="dados.tem_anuncios"
        :anuncios="anuncios"
        :fonte="fonte"
      />

      <AqSecao
        v-if="palavras.cartoes.length"
        id="palavras"
        :nivel="3"
        :cor="fonte.cor"
        :padrao-aberta="false"
        titulo="Palavras-chave"
        subtitulo="O que buscaram no Google."
        icone="i-lucide-key-round"
      >
        <ol class="aq-det-palavras" :style="{ '--aq-c': fonte.cor }">
          <li
            v-for="p in palavras.cartoes"
            :key="p.key"
            class="aq-q aq-q-p aq-det-palavra"
            :class="{ 'aq-q-foco': p.posicao === 1 }"
          >
            <span class="aq-det-palavra-topo">
              <span
                class="aq-it-pos"
                :class="{ 'aq-it-pos-1': p.posicao === 1 }"
              >
                {{ p.posicao }}
              </span>
              <span class="aq-det-termo" :title="p.label">{{ p.label }}</span>
            </span>
            <b class="aq-q-num">{{ p.texto }}</b>
            <small class="aq-q-rot">
              {{ palavras.rotulo }}
              <template v-if="p.sub">· {{ p.sub }}</template>
            </small>
          </li>
        </ol>
      </AqSecao>
    </div>
  </AqSecao>
</template>

<style scoped>
.aq-det-abas {
  max-width: 100%;
  margin-bottom: 24px;
}
/* as abas quebram linha no celular (nada de rolar de lado) */
.cv-page.p3 .aq-det-seg {
  flex-wrap: wrap;
  border-radius: 20px;
}
.cv-page.p3 .aq-det-seg .p3-seg-item {
  gap: 6px;
  white-space: nowrap;
}
.aq-det-bola {
  width: 20px;
  height: 20px;
  font-size: 0.7rem;
}
.aq-det-esq {
  display: grid;
  gap: 16px;
  grid-template-columns: repeat(auto-fill, minmax(min(100%, 280px), 1fr));
}
.aq-det-ambientes {
  display: flex;
  flex-direction: column;
  gap: 28px;
  min-width: 0;
}
.aq-det-palavras {
  display: grid;
  gap: 12px;
  margin: 0;
  padding: 0;
  list-style: none;
  grid-template-columns: repeat(auto-fill, minmax(min(100%, 200px), 1fr));
}
.aq-det-palavra-topo {
  display: flex;
  align-items: flex-start;
  gap: 8px;
  min-width: 0;
}
.aq-det-termo {
  display: -webkit-box;
  min-width: 0;
  overflow: hidden;
  font-size: 0.84rem;
  font-weight: 800;
  line-height: 1.3;
  overflow-wrap: anywhere;
  color: var(--p3-tinta);
  -webkit-line-clamp: 2;
  -webkit-box-orient: vertical;
}

/* a régua do Meu Painel, compacta, vestida de pílula do Painel 3 */
.aq-det-regua:deep(.cv-seg) {
  gap: 2px;
  padding: 3px;
  border-radius: 16px;
  background: rgb(var(--p3-azul-rgb) / 0.08);
  border: 1px solid rgb(var(--p3-azul-rgb) / 0.16);
  box-shadow: none;
}
.aq-det-regua:deep(.cv-seg-item) {
  height: 26px;
  padding: 0 9px;
  border-radius: 9999px;
  font-size: 0.72rem;
  font-weight: 700;
  color: var(--p3-tinta-2);
  background: transparent;
  box-shadow: none;
}
.aq-det-regua:deep(.cv-seg-item:hover) {
  color: var(--p3-tinta);
}
.aq-det-regua:deep(.cv-seg-item.cv-seg-on) {
  color: var(--p3-tinta);
  background: #fff;
  box-shadow:
    0 1px 2px rgba(11, 26, 64, 0.12),
    0 6px 12px -8px rgba(11, 26, 64, 0.4);
}
:global(.dark .aq-det-regua .cv-seg) {
  background: rgba(255, 255, 255, 0.06) !important;
  border-color: rgba(255, 255, 255, 0.12) !important;
}
:global(.dark .aq-det-regua .cv-seg-item.cv-seg-on) {
  color: #fff !important;
  background: rgba(255, 255, 255, 0.16) !important;
  box-shadow: none !important;
}
</style>
