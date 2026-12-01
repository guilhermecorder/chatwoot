<script setup>
// 🧭 item 446 (01/12/2026) — MEU PAINEL · AQUISIÇÃO, a tela do
// administrador (e de quem tiver o nó `inicio.aquisicao`). Pedido dele:
// "a informação sobre a ORIGEM precisa estar em todos os indicadores" e um
// painel, no visual do Meu Painel 3, com a visão geral por fonte e
// "ambientes completos de análise" por campanha e por anúncio. Só CEVICO
// (o servidor usa a lente 'cevico'; o OftalmoFácil fica fora).
// 🧭 item 448 (01/12, retorno dele: "muito poluído… o que for zero a gente
// pode tirar… adicionar e tirar… sanfona, mais sessões, mais contraste… a
// visão de planilha eu não tenho interesse, me interessa a visão de
// dashboard"). De cima para baixo, cada bloco uma SANFONA (AqSecao):
//   1. AqCabecalho   título, os três números do período, a régua e "O que
//                    importa observar" (gargalos e oportunidades);
//   2. AqVisaoGeral  chips das fontes (põe/tira) + cartões: Resultados e um
//                    por fonte com dados (zero some); "Números" liga/desliga
//                    os indicadores dos cartões;
//   3. AqFunil       o funil de cada fonte em barras arredondadas;
//   4. AqGraficos    de onde vêm agendamentos e verba + a linha do período
//                    (só o gráfico que tem o que mostrar);
//   5. AqDetalhe     abas por fonte: Campanhas, Anúncios, Palavras-chave
//                    (cartões em ranking, nada de tabela).
// O que a pessoa escolhe (fontes, números, sanfonas, aba) fica lembrado
// neste navegador (chaves cevico.aquisicao.*, GUARDA no helper).
// Dados: CrmAPI.getAcquisitionBoard (régua) e getAcquisitionDetail (por
// fonte, dentro do AqDetalhe). 403 = a pessoa não cuida das campanhas.
// A régua fica lembrada neste navegador. A tela rola até o fim (raiz
// h-full overflow-y-auto) no computador e no celular.
import { ref, computed, watch, onMounted } from 'vue';
import CrmAPI from 'dashboard/api/crm';
import { periodParams } from 'dashboard/helper/cevicoPeriod';
import AqCabecalho from 'dashboard/components-next/cevico/aquisicao/AqCabecalho.vue';
import AqVisaoGeral from 'dashboard/components-next/cevico/aquisicao/AqVisaoGeral.vue';
import AqFunil from 'dashboard/components-next/cevico/aquisicao/AqFunil.vue';
import AqGraficos from 'dashboard/components-next/cevico/aquisicao/AqGraficos.vue';
import AqDetalhe from 'dashboard/components-next/cevico/aquisicao/AqDetalhe.vue';
import {
  GUARDA,
  PERIODO_CHAVE,
  alternarFonte,
  alternarIndicador,
  TOTAL_INFO,
  chaveDoPeriodo,
  fontesVisiveis,
  funilDaFonte,
  graficosVisaoGeral,
  guardar,
  lerGuardado,
  lerPeriodo,
  normalizarEscolha,
  normalizarIndicadores,
} from 'dashboard/helper/cevicoAquisicao';

// ── a régua (lembrada neste navegador) ──
const lerPeriodoGuardado = () => {
  try {
    return lerPeriodo(localStorage.getItem(PERIODO_CHAVE));
  } catch {
    return lerPeriodo('');
  }
};
const periodo = ref(lerPeriodoGuardado());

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

// ── adicionar e tirar: fontes e números dos cartões (lembrados) ──
const escolha = ref(normalizarEscolha(lerGuardado(GUARDA.fontes, null)));
const indicadores = ref(
  normalizarIndicadores(lerGuardado(GUARDA.indicadores, null))
);
const fontes = computed(() => fontesVisiveis(board.value, escolha.value));
const visiveis = computed(() => fontes.value.filter(f => f.visivel));
const chavesVisiveis = computed(() => visiveis.value.map(f => f.key));
const alternarF = f => {
  escolha.value = alternarFonte(escolha.value, f.key, f.temDados);
  guardar(GUARDA.fontes, escolha.value);
};
const alternarI = k => {
  indicadores.value = alternarIndicador(indicadores.value, k);
  guardar(GUARDA.indicadores, indicadores.value);
};
// funil e gráficos só entram quando têm o que desenhar
const temFunil = computed(() =>
  [TOTAL_INFO.key, ...chavesVisiveis.value].some(
    k => funilDaFonte(board.value, k).length
  )
);
const temGraficos = computed(() => {
  const g = graficosVisaoGeral(board.value, chavesVisiveis.value);
  return !!(g.agendamentos || g.verba || g.linha);
});
// o Detalhe guarda as abas da última régua carregada (enquanto a nova
// carrega, as abas não somem)
const fontesDetalhe = ref([]);
watch(visiveis, v => {
  if (board.value) fontesDetalhe.value = v;
});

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
          :fontes="fontes"
          :indicadores="indicadores"
          @alternar-fonte="alternarF"
          @alternar-indicador="alternarI"
        />
        <AqFunil
          v-if="board && temFunil"
          class="p3-secao"
          :board="board"
          :fontes="visiveis"
        />
        <AqGraficos
          v-if="board && temGraficos"
          class="p3-secao"
          :board="board"
          :chaves="chavesVisiveis"
        />
        <AqDetalhe
          v-if="jaCarregou && fontesDetalhe.length"
          class="p3-secao"
          :fontes="fontesDetalhe"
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

<style>
/* 🧭 item 448 — peças que as sanfonas do Meu Painel · Aquisição dividem
   (chips, bolinha da fonte, quadrinho de número, cartão de campanha/anúncio).
   Tudo preso em .cv-page.p3, claro e escuro. --aq-c = a cor da fonte. */

/* bolinha da fonte: cor + ícone branco (a palavra vai sempre ao lado) */
.cv-page.p3 .aq-bola {
  display: inline-grid;
  flex: none;
  place-items: center;
  width: 22px;
  height: 22px;
  border-radius: 9999px;
  font-size: 0.72rem;
  color: #fff;
  background: var(--aq-c, #475569);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.4);
}

/* rótulo pequeno (ícone + palavra) */
.cv-page.p3 .aq-rot {
  display: inline-flex;
  align-items: center;
  gap: 5px;
  font-size: 0.76rem;
  font-weight: 700;
  line-height: 1.2;
  color: var(--p3-tinta-2);
}
.dark .cv-page.p3 .aq-rot {
  color: #cbd5e1;
}

/* frase calma (vazio, sem dados) */
.cv-page.p3 .aq-mudo {
  font-size: 0.82rem;
  font-weight: 600;
  color: var(--p3-tinta-2);
}
.dark .cv-page.p3 .aq-mudo {
  color: #cbd5e1;
}
.cv-page.p3 .aq-vazio {
  display: flex;
  align-items: center;
  gap: 8px;
  margin: 0;
  padding: 16px 18px;
  border-radius: 18px;
  font-size: 0.88rem;
  font-weight: 600;
  color: var(--p3-tinta-2);
  background: rgb(var(--p3-azul-rgb) / 0.05);
  border: 1px dashed rgb(var(--p3-azul-rgb) / 0.25);
}
.dark .cv-page.p3 .aq-vazio {
  color: #cbd5e1;
  background: rgba(255, 255, 255, 0.04);
  border-color: rgba(255, 255, 255, 0.18);
}

/* CHIP de pôr/tirar (fonte ou número): ligado = fio e véu da cor + ✓ */
.cv-page.p3 .aq-chip {
  display: inline-flex;
  align-items: center;
  gap: 7px;
  max-width: 100%;
  min-height: 34px;
  padding: 4px 10px 4px 6px;
  border-radius: 9999px;
  font-size: 0.78rem;
  font-weight: 700;
  line-height: 1.2;
  color: var(--p3-tinta-2);
  background: rgba(255, 255, 255, 0.7);
  border: 1.5px dashed rgb(var(--p3-azul-rgb) / 0.3);
  cursor: pointer;
  transition:
    background 0.15s ease,
    border-color 0.15s ease;
}
.cv-page.p3 .aq-chip:not(:has(.aq-bola)) {
  padding-left: 10px;
}
.cv-page.p3 .aq-chip[aria-pressed='true'] {
  color: var(--p3-tinta);
  background: color-mix(in srgb, var(--aq-c, #2563eb) 12%, #fff);
  border-style: solid;
  border-color: color-mix(in srgb, var(--aq-c, #2563eb) 70%, transparent);
}
.cv-page.p3 .aq-chip:disabled {
  cursor: default;
  opacity: 0.85;
}
.cv-page.p3 .aq-chip-sem:not([aria-pressed='true']) {
  opacity: 0.7;
}
.cv-page.p3 .aq-chip-estado {
  flex: none;
  font-size: 0.85rem;
}
.cv-page.p3 .aq-chip-texto {
  overflow: hidden;
  white-space: nowrap;
  text-overflow: ellipsis;
  max-width: 18rem;
}
.dark .cv-page.p3 .aq-chip {
  color: #cbd5e1;
  background: rgba(255, 255, 255, 0.05);
  border-color: rgba(255, 255, 255, 0.25);
}
.dark .cv-page.p3 .aq-chip[aria-pressed='true'] {
  color: #fff;
  background: color-mix(in srgb, var(--aq-c, #3b82f6) 30%, #0b1020);
  border-color: color-mix(in srgb, var(--aq-c, #3b82f6) 85%, #fff);
}

/* QUADRINHO de número (cartões): rótulo, número forte, seta com palavra */
.cv-page.p3 .aq-tile {
  display: flex;
  flex-direction: column;
  gap: 3px;
  min-width: 0;
  padding: 10px 12px;
  border-radius: 14px;
  background: rgb(var(--p3-azul-rgb) / 0.05);
  border: 1px solid rgb(var(--p3-azul-rgb) / 0.12);
}
.cv-page.p3 .aq-tile dd {
  margin: 0;
}
.cv-page.p3 .aq-tile-num {
  font-size: 1.3rem;
  font-weight: 800;
  line-height: 1.1;
  letter-spacing: -0.02em;
  font-variant-numeric: tabular-nums;
  white-space: nowrap;
  color: var(--p3-tinta);
}
.cv-page.p3 .aq-tile-sub {
  font-size: 0.72rem;
  font-weight: 600;
  color: var(--p3-tinta-2);
}
.cv-page.p3 .aq-tile-var {
  font-size: 0.7rem;
}
.cv-page.p3 .aq-tile-chave {
  background: rgb(37 99 235 / 0.1);
  border: 1.5px solid rgb(37 99 235 / 0.45);
}
.cv-page.p3 .aq-tile-chave .aq-tile-num {
  color: #1d4ed8;
}
.dark .cv-page.p3 .aq-tile {
  background: rgba(255, 255, 255, 0.05);
  border-color: rgba(255, 255, 255, 0.12);
}
.dark .cv-page.p3 .aq-tile-chave {
  background: rgba(96, 165, 250, 0.14);
  border-color: rgba(147, 197, 253, 0.55);
}
.dark .cv-page.p3 .aq-tile-chave .aq-tile-num {
  color: #bfdbfe;
}
.dark .cv-page.p3 .aq-tile-sub {
  color: #cbd5e1;
}

/* pílula pequena de ordenar (na faixa da sanfona) */
.cv-page.p3 .aq-seg-mini .p3-seg-item {
  height: 28px;
  padding: 0 10px;
  font-size: 0.74rem;
}
.cv-page.p3 .aq-seg-mini {
  border-radius: 18px;
}

/* ── CARTÃO de campanha / anúncio (ranking) ── */
.cv-page.p3 .aq-itens {
  display: grid;
  gap: 12px;
  margin: 0;
  padding: 0;
  list-style: none;
  grid-template-columns: repeat(auto-fill, minmax(min(100%, 300px), 1fr));
}
.cv-page.p3 .aq-itens-um {
  grid-template-columns: minmax(0, 1fr);
}
.cv-page.p3 .aq-it {
  display: flex;
  flex-direction: column;
  gap: 10px;
  width: 100%;
  height: 100%;
  min-width: 0;
  padding: 14px;
  border-radius: 20px;
  text-align: left;
  color: var(--p3-tinta);
  background: rgba(255, 255, 255, 0.94);
  border: 1.5px solid rgb(var(--p3-azul-rgb) / 0.16);
  box-shadow:
    inset 0 1px 0 #fff,
    0 10px 22px -18px rgba(11, 26, 64, 0.5);
  transition:
    border-color 0.15s ease,
    transform 0.15s ease;
}
.cv-page.p3 button.aq-it {
  cursor: pointer;
}
.cv-page.p3 button.aq-it:hover {
  transform: translateY(-1px);
  border-color: color-mix(in srgb, var(--aq-c, #2563eb) 55%, transparent);
}
.cv-page.p3 .aq-it.aq-it-on {
  border: 2px solid var(--aq-c, #2563eb);
  box-shadow:
    inset 0 1px 0 #fff,
    0 0 0 3px color-mix(in srgb, var(--aq-c, #2563eb) 18%, transparent);
}
.dark .cv-page.p3 .aq-it {
  background: rgba(7, 9, 18, 0.88);
  border-color: rgba(255, 255, 255, 0.14);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.08);
}
.dark .cv-page.p3 .aq-it.aq-it-on {
  border-color: color-mix(in srgb, var(--aq-c, #3b82f6) 85%, #fff);
}
.cv-page.p3 .aq-it-topo {
  display: flex;
  align-items: flex-start;
  gap: 10px;
  min-width: 0;
}
.cv-page.p3 .aq-it-pos {
  display: inline-grid;
  flex: none;
  place-items: center;
  width: 26px;
  height: 26px;
  border-radius: 9px;
  font-size: 0.78rem;
  font-weight: 800;
  color: var(--p3-tinta-2);
  background: rgb(var(--p3-azul-rgb) / 0.08);
}
.cv-page.p3 .aq-it-pos-1 {
  color: #fff;
  background: var(--aq-c, #2563eb);
}
.dark .cv-page.p3 .aq-it-pos:not(.aq-it-pos-1) {
  color: #cbd5e1;
  background: rgba(255, 255, 255, 0.1);
}
.cv-page.p3 .aq-it-nome {
  display: -webkit-box;
  min-width: 0;
  overflow: hidden;
  font-size: 0.9rem;
  font-weight: 800;
  line-height: 1.3;
  overflow-wrap: anywhere;
  -webkit-line-clamp: 2;
  -webkit-box-orient: vertical;
}
.cv-page.p3 .aq-it-obj {
  display: inline-flex;
  align-self: flex-start;
  align-items: center;
  gap: 4px;
  padding: 2px 9px;
  border-radius: 9999px;
  font-size: 0.7rem;
  font-weight: 700;
  color: var(--p3-tinta);
  background: color-mix(in srgb, var(--aq-c, #2563eb) 12%, transparent);
  border: 1px solid color-mix(in srgb, var(--aq-c, #2563eb) 35%, transparent);
}
.cv-page.p3 .aq-it-ag {
  display: inline-flex;
  flex-direction: column;
  line-height: 1;
}
.cv-page.p3 .aq-it-topo + .aq-it-ag,
.cv-page.p3 .aq-it-obj + .aq-it-ag {
  flex-direction: row;
  align-items: baseline;
  gap: 6px;
}
.cv-page.p3 .aq-it-ag b {
  font-size: 1.9rem;
  font-weight: 800;
  letter-spacing: -0.03em;
  font-variant-numeric: tabular-nums;
}
.cv-page.p3 .aq-it-ag small {
  font-size: 0.74rem;
  font-weight: 700;
  color: var(--p3-tinta-2);
}
.dark .cv-page.p3 .aq-it-ag small {
  color: #cbd5e1;
}
.cv-page.p3 .aq-it-trilho {
  display: block;
  height: 10px;
  border-radius: 9999px;
  overflow: hidden;
  background: rgb(var(--p3-azul-rgb) / 0.08);
}
.cv-page.p3 .aq-it-trilho > span {
  display: block;
  height: 100%;
  border-radius: inherit;
  background: linear-gradient(
    90deg,
    color-mix(in srgb, var(--aq-c, #2563eb) 45%, #fff),
    var(--aq-c, #2563eb)
  );
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.45);
}
.dark .cv-page.p3 .aq-it-trilho {
  background: rgba(255, 255, 255, 0.08);
}
.cv-page.p3 .aq-it-nums {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
}
.cv-page.p3 .aq-it-num {
  display: inline-flex;
  flex-direction: column;
  gap: 1px;
  padding: 5px 9px;
  border-radius: 12px;
  background: rgb(var(--p3-azul-rgb) / 0.05);
  border: 1px solid rgb(var(--p3-azul-rgb) / 0.12);
}
.cv-page.p3 .aq-it-num small {
  font-size: 0.66rem;
  font-weight: 700;
  color: var(--p3-tinta-2);
}
.cv-page.p3 .aq-it-num b {
  font-size: 0.9rem;
  font-weight: 800;
  font-variant-numeric: tabular-nums;
  white-space: nowrap;
}
.cv-page.p3 .aq-it-num-chave {
  background: rgb(37 99 235 / 0.1);
  border-color: rgb(37 99 235 / 0.4);
}
.cv-page.p3 .aq-it-num-chave b {
  color: #1d4ed8;
}
.cv-page.p3 .aq-it-num-foco {
  border-width: 2px;
  border-color: var(--aq-c, #2563eb);
}
.dark .cv-page.p3 .aq-it-num {
  background: rgba(255, 255, 255, 0.05);
  border-color: rgba(255, 255, 255, 0.12);
}
.dark .cv-page.p3 .aq-it-num small {
  color: #cbd5e1;
}
.dark .cv-page.p3 .aq-it-num-chave {
  background: rgba(96, 165, 250, 0.14);
  border-color: rgba(147, 197, 253, 0.5);
}
.dark .cv-page.p3 .aq-it-num-chave b {
  color: #bfdbfe;
}
.dark .cv-page.p3 .aq-it-num-foco {
  border-color: color-mix(in srgb, var(--aq-c, #3b82f6) 85%, #fff);
}
@media (prefers-reduced-motion: reduce) {
  .cv-page.p3 .aq-it,
  .cv-page.p3 .aq-chip {
    transition: none;
  }
}
</style>
