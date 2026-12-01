<script setup>
// 🧭 item 446 (01/12/2026) — MEU PAINEL · AQUISIÇÃO, a tela do
// administrador (e de quem tiver o nó `inicio.aquisicao`). Pedido dele:
// "a informação sobre a ORIGEM precisa estar em todos os indicadores" e um
// painel, no visual do Meu Painel 3, com a visão geral por fonte e
// "ambientes completos de análise" por campanha e por anúncio. Só CEVICO
// (o servidor usa a lente 'cevico'; o OftalmoFácil fica fora).
// De cima para baixo:
//   1. AqCabecalho   título, os três números do período e "O que importa
//                    observar" (gargalos e oportunidades) com a régua;
//   2. AqVisaoGeral  a grade fontes × etapas, investimento, custo por etapa
//                    e retorno; donuts e a linha investido × agendamentos;
//   3. AqDetalhe     abas por fonte: campanhas, anúncios / palavras.
// Dados: CrmAPI.getAcquisitionBoard (régua) e getAcquisitionDetail (por
// fonte, dentro do AqDetalhe). 403 = a pessoa não cuida das campanhas.
// A régua fica lembrada neste navegador. A tela rola até o fim (raiz
// h-full overflow-y-auto) no computador e no celular.
import { ref, computed, watch, onMounted } from 'vue';
import CrmAPI from 'dashboard/api/crm';
import { periodParams } from 'dashboard/helper/cevicoPeriod';
import AqCabecalho from 'dashboard/components-next/cevico/aquisicao/AqCabecalho.vue';
import AqVisaoGeral from 'dashboard/components-next/cevico/aquisicao/AqVisaoGeral.vue';
import AqDetalhe from 'dashboard/components-next/cevico/aquisicao/AqDetalhe.vue';
import {
  PERIODO_CHAVE,
  chaveDoPeriodo,
  fontesDoBoard,
  lerPeriodo,
} from 'dashboard/helper/cevicoAquisicao';

// ── a régua (lembrada neste navegador) ──
const lerGuardado = () => {
  try {
    return lerPeriodo(localStorage.getItem(PERIODO_CHAVE));
  } catch {
    return lerPeriodo('');
  }
};
const periodo = ref(lerGuardado());

// ── a visão geral ──
const board = ref(null);
const carregando = ref(true);
// '' | 'sem_acesso' (403) | 'sem_backend' (404) | 'falhou' (nada carregado)
const erro = ref('');
// a visão detalhada fica montada depois do 1º carregamento (trocar a régua
// não perde a aba escolhida)
const jaCarregou = ref(false);
let seq = 0;
const carregar = async () => {
  seq += 1;
  const meu = seq;
  carregando.value = true;
  try {
    const { data } = await CrmAPI.getAcquisitionBoard(
      periodParams(periodo.value)
    );
    if (meu !== seq) return;
    board.value = data || {};
    jaCarregou.value = true;
    erro.value = '';
  } catch (error) {
    if (meu !== seq) return;
    const status = error?.response?.status;
    if (status === 403) erro.value = 'sem_acesso';
    else if (status === 404) erro.value = 'sem_backend';
    else erro.value = 'falhou';
  } finally {
    if (meu === seq) carregando.value = false;
  }
};
const tentarDeNovo = () => {
  erro.value = '';
  carregar();
};

watch(
  () => chaveDoPeriodo(periodo.value),
  () => {
    try {
      localStorage.setItem(PERIODO_CHAVE, JSON.stringify(periodo.value));
    } catch {
      // sem armazenamento (janela anônima): vale só nesta visita
    }
    // período novo: os números antigos saem (não misturar períodos)
    board.value = null;
    carregar();
  }
);
onMounted(carregar);

const fontes = computed(() => fontesDoBoard(board.value));
const bloqueado = computed(() =>
  ['sem_acesso', 'sem_backend'].includes(erro.value)
);
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <div class="cv-page p3 h-full w-full overflow-y-auto">
    <div class="p3-raiz aq-raiz max-w-none mx-auto p-4 sm:p-6 2xl:px-10">
      <AqCabecalho
        class="p3-secao"
        :board="board"
        :carregando="carregando"
        :periodo="periodo"
        @update:periodo="v => (periodo = v)"
      />

      <p
        v-if="erro === 'sem_acesso'"
        class="p3-vidro p3-vidro-pad p3-sub p3-secao flex items-center gap-3"
      >
        <span class="i-lucide-lock text-lg flex-none" aria-hidden="true" />
        Esta tela é só para quem cuida das campanhas.
      </p>
      <p
        v-else-if="erro === 'sem_backend'"
        class="p3-vidro p3-vidro-pad p3-sub p3-secao"
      >
        O servidor ainda não tem o Meu Painel · Aquisição.
      </p>
      <div
        v-else-if="erro === 'falhou' && !board"
        class="p3-vidro p3-vidro-pad p3-secao flex flex-wrap items-center gap-3"
      >
        <p class="p3-sub m-0">Não consegui carregar os números.</p>
        <button type="button" class="p3-botao" @click="tentarDeNovo">
          <span class="i-lucide-refresh-cw" aria-hidden="true" />
          Tentar de novo
        </button>
      </div>

      <template v-if="!bloqueado">
        <AqVisaoGeral
          v-if="board || carregando"
          class="p3-secao"
          :board="board"
          :carregando="carregando"
        />
        <AqDetalhe
          v-if="jaCarregou"
          class="p3-secao"
          :fontes="fontes"
          :periodo="periodo"
        />
      </template>
    </div>
  </div>
</template>

<style scoped>
/* a última seção não deixa buraco embaixo; o fim da tela respira */
.cv-page.p3 .aq-raiz > .p3-secao:last-child {
  margin-bottom: 24px;
}
</style>
