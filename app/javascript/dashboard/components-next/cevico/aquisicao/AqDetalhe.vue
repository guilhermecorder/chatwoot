<script setup>
// 🧭 item 446 — VISÃO DETALHADA do Meu Painel · Aquisição: uma aba por
// fonte (a pílula do Painel 3, ícone + palavra + cor). Para a fonte
// escolhida (GET crm/acquisition/detail?fonte=…, mesmo período da régua):
//   • Resultado por campanha (AqCampanhas) — no orgânico e em "Outros" as
//     campanhas são as ORIGENS, sem R$;
//   • Resultado por anúncio (AqAnuncios), quando a fonte tem anúncios (Meta);
//   • Google: no lugar dos anúncios, as PALAVRAS que trouxeram gente.
// Cada fonte já buscada fica guardada enquanto o período não muda (trocar de
// aba é instantâneo). Resposta de pedido antigo é jogada fora.
import { ref, computed, watch } from 'vue';
import CrmAPI from 'dashboard/api/crm';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import { periodParams } from 'dashboard/helper/cevicoPeriod';
import AqCampanhas from './AqCampanhas.vue';
import AqAnuncios from './AqAnuncios.vue';
import AqTabela from './AqTabela.vue';
import AqBarras from './AqBarras.vue';
import {
  CAMPOS_PALAVRA,
  camposVisiveis,
  chaveDoPeriodo,
  formatarNumero,
  ordenar,
  temDinheiro,
} from 'dashboard/helper/cevicoAquisicao';

const props = defineProps({
  // [{ key, label, cor, icone, paga }] (fontesDoBoard)
  fontes: { type: Array, default: () => [] },
  periodo: { type: Object, required: true },
});

const escolhida = ref(props.fontes[0]?.key || 'meta_ads');
watch(
  () => props.fontes.map(f => f.key).join(','),
  () => {
    if (!props.fontes.some(f => f.key === escolhida.value))
      escolhida.value = props.fontes[0]?.key || escolhida.value;
  }
);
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
const palavras = computed(() => dados.value?.palavras || []);
const semDinheiro = computed(
  () => !temDinheiro(campanhas.value) && !fonte.value.paga
);

// ── as palavras do Google ──
const camposPalavra = computed(() =>
  camposVisiveis(CAMPOS_PALAVRA, palavras.value)
);
const barrasPalavras = computed(() => {
  const campo = palavras.value.some(p => Number(p.leads) > 0)
    ? 'leads'
    : 'cliques';
  return ordenar(
    palavras.value.filter(p => Number(p[campo]) > 0),
    campo,
    'desc'
  )
    .slice(0, 8)
    .map((p, i) => ({
      key: p.termo,
      label: p.termo,
      valor: Number(p[campo]),
      texto: formatarNumero(p[campo]),
      cor: fonte.value.cor,
      melhor: i === 0,
    }));
});
const rotuloBarrasPalavras = computed(() =>
  palavras.value.some(p => Number(p.leads) > 0)
    ? 'Leads por palavra'
    : 'Cliques por palavra'
);
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <section aria-labelledby="aq-det-titulo">
    <h2 id="aq-det-titulo" class="p3-titulo mb-4">
      Visão detalhada
      <span class="p3-l2">Escolha a fonte e explore.</span>
    </h2>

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
          @click="escolhida = f.key"
        >
          <span
            class="aq-det-bola"
            :style="{ background: f.cor }"
            aria-hidden="true"
          >
            <span :class="f.icone" />
          </span>
          {{ f.label }}
        </button>
      </div>
    </div>

    <div v-if="carregando && !dados" class="flex flex-col gap-5">
      <SkeletonPiece variant="title" />
      <div class="p3-duo p3-duo-3-2">
        <SkeletonPiece variant="block" class="h-72" :order="1" />
        <SkeletonPiece variant="block" class="h-72" :order="2" />
      </div>
    </div>
    <p v-else-if="erro === 'sem_acesso'" class="p3-vidro p3-vidro-pad p3-sub">
      Esta tela é só para quem cuida das campanhas.
    </p>
    <p v-else-if="erro === 'sem_backend'" class="p3-vidro p3-vidro-pad p3-sub">
      O servidor ainda não tem a visão detalhada.
    </p>
    <div
      v-else-if="erro === 'falhou'"
      class="p3-vidro p3-vidro-pad flex flex-wrap items-center gap-3"
    >
      <p class="p3-sub m-0">Não consegui carregar esta fonte.</p>
      <button type="button" class="p3-botao" @click="carregar">
        <span class="i-lucide-refresh-cw" aria-hidden="true" />
        Tentar de novo
      </button>
    </div>

    <div v-else-if="dados" class="flex flex-col gap-10">
      <p v-if="dados.aviso" class="p3-dica m-0">
        <span class="i-lucide-cloud-off text-lg flex-none" aria-hidden="true" />
        {{ dados.aviso }}
      </p>

      <AqCampanhas
        :campanhas="campanhas"
        :fonte="fonte"
        :titulo="
          semDinheiro ? 'Resultado por origem' : 'Resultado por campanha'
        "
        :rotulo-nome="semDinheiro ? 'Origem' : 'Campanha'"
      />

      <AqAnuncios
        v-if="dados.tem_anuncios"
        :anuncios="anuncios"
        :fonte="fonte"
      />

      <section
        v-else-if="palavras.length"
        class="aq-bloco"
        aria-label="Palavras que trouxeram gente"
      >
        <h3 class="p3-h3 aq-det-h3">
          <span class="i-lucide-key-round" aria-hidden="true" />
          Palavras que trouxeram gente
        </h3>
        <div class="p3-duo p3-duo-3-2">
          <div class="p3-vidro aq-det-tabela">
            <AqTabela
              :campos="camposPalavra"
              :linhas="palavras"
              rotulo-nome="Palavra"
              campo-nome="termo"
              :clicavel="false"
              :ordem-inicial="{ campo: 'cliques', dir: 'desc' }"
              descricao="Palavras do Google"
            />
          </div>
          <section class="p3-vidro p3-vidro-pad flex flex-col gap-3">
            <h4 class="p3-rotulo m-0 inline-flex items-center gap-1.5">
              <span class="i-lucide-mouse-pointer-click" aria-hidden="true" />
              {{ rotuloBarrasPalavras }}
            </h4>
            <AqBarras :linhas="barrasPalavras" />
          </section>
        </div>
      </section>
    </div>
  </section>
</template>

<style scoped>
.aq-det-abas {
  max-width: 100%;
  margin-bottom: 20px;
  overflow-x: auto;
  -webkit-overflow-scrolling: touch;
}
.cv-page.p3 .aq-det-seg {
  flex-wrap: nowrap;
}
.cv-page.p3 .aq-det-seg .p3-seg-item {
  gap: 6px;
  white-space: nowrap;
}
.aq-det-bola {
  display: inline-grid;
  flex: none;
  place-items: center;
  width: 20px;
  height: 20px;
  border-radius: 9999px;
  font-size: 0.7rem;
  color: #fff;
}
.aq-det-h3 {
  display: flex;
  align-items: center;
  gap: 8px;
  margin: 0 0 12px;
}
.cv-page.p3 .p3-vidro.aq-det-tabela {
  padding: 6px;
  align-self: start;
}
</style>
