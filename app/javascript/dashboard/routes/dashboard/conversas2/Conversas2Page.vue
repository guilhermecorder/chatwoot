<script setup>
// ✨ CONVERSAS 2.0 (item 439, 30/11/2026) — o SEGUNDO ambiente de conversas
// (o clássico continua igual). Pedido dele: "a IA agenda o máximo de pessoas
// que der, sozinha", "separa, varre e organiza do mais quente para o mais
// frio" o que sobra para a Vaneide, e ele quer "saber os números, poder ver,
// entender como que a IA organizou". Meta na tela: 100% de atendimento, mas
// não necessariamente 100% de atendimento humano.
// De cima para baixo (ordem nova, retorno de 30/11: "as conversas
// precisariam ficar no TOPO, especialmente para as meninas"; ajuste 442,
// 30/11 noite: "as conversas são as conversas", o período é só dos números):
//   1. C2Cabecalho  o título (sem período, sem números);
//   2. trabalho     a lista (C2Lista) e, na tela larga, a conversa inteira
//                   ao lado (C2Conversa), as duas dentro de UMA moldura de
//                   vidro ("uma segunda borda para não ficar essas duas
//                   soltas"); na tela estreita, o balão. A área tem a altura
//                   da janela: a lista rola POR DENTRO e a conversa termina
//                   junto com ela (sem vão embaixo). SEM período: o que está
//                   em cada fila agora;
//   3. os números   SÓ para quem tem "Painel completo" (nó
//                   inicio.indicadores da tela Acessos, item 442; o admin tem
//                   por padrão): UMA régua de período (PeriodRuler, lembrada
//                   neste navegador) manda no resumo em dois blocos
//                   (C2Resumo), no mapa (C2Mapa) e na IA no atendimento
//                   (C2IA). Só CEVICO (o servidor tira o OftalmoFácil).
//   A equipe vê o painel limpo: a lista e o mapa do que está nas filas agora.
// Dados: CrmAPI.getTriage() (a lista: filas + filas de trabalho, sem
// período), getTriage({ parte: 'numeros', …régua }) (os números),
// getTriageRows (as outras filas, sob demanda) e markTriage (visto / voltar
// para aberto). A lista atualiza a cada 60 s com a aba visível e, no máximo a
// cada 10 s, quando chega conversa ou mensagem pelo websocket; os números, a
// cada 2 min. Nunca apaga a lista ao atualizar e mantém a conversa escolhida.
import { ref, computed, watch, nextTick, onMounted, onUnmounted } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useElementSize } from '@vueuse/core';
import { useAlert } from 'dashboard/composables';
import { useMapGetter } from 'dashboard/composables/store';
import { useEmitter } from 'dashboard/composables/emitter';
import { useCevicoAccess } from 'dashboard/composables/useCevicoAccess';
import { frontendURL } from 'dashboard/helper/URLHelper';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import CrmAPI from 'dashboard/api/crm';
import EmojiFx from 'dashboard/components-next/cevico/EmojiFx.vue';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import ConversationChatModal from 'dashboard/routes/dashboard/crm/components/ConversationChatModal.vue';
import C2Cabecalho from 'dashboard/components-next/cevico/conversas2/C2Cabecalho.vue';
import C2IA from 'dashboard/components-next/cevico/conversas2/C2IA.vue';
import C2Mapa from 'dashboard/components-next/cevico/conversas2/C2Mapa.vue';
import C2Lista from 'dashboard/components-next/cevico/conversas2/C2Lista.vue';
import C2Conversa from 'dashboard/components-next/cevico/conversas2/C2Conversa.vue';
import C2Resumo from 'dashboard/components-next/cevico/conversas2/C2Resumo.vue';
import {
  TEMPERATURAS,
  rotuloCurto,
  sugestaoPara,
} from 'dashboard/helper/cevicoPainel3';
import {
  ABAS,
  FILAS,
  PERIODO_CHAVE,
  chaveDoFiltro,
  chaveDoPeriodo,
  contatoDaLinha,
  ehDeTrabalho,
  estaAberta,
  filaPorChave,
  filtroDaAba,
  filtroDaFila,
  filtroDaLinha,
  filtroInicial,
  lerPeriodoNumeros,
  listaDeTrabalho,
  mesmaLinha,
  numero,
  paramsDaFila,
  paramsDosNumeros,
  proximaAberta,
  rotuloDoRecorte,
} from 'dashboard/helper/cevicoConversas2';

const route = useRoute();
const router = useRouter();
const eu = useMapGetter('getCurrentUser');
// administrador vê também a faixa "A IA no atendimento"; a equipe, não
// 🎛️ item 442: painel completo × simples é escolha do admin, pessoa a pessoa
const { canView } = useCevicoAccess();
const painelCompleto = computed(() => canView('inicio.indicadores'));
const caixas = useMapGetter('inboxes/getInboxes');
const atendente = computed(
  () => eu.value?.available_name || eu.value?.name || ''
);

// ── a triagem: a LISTA (filas + filas de trabalho), sem período ──
const triagem = ref(null);
const carregando = ref(true);
// '' | 'sem_backend' (404) | 'sem_acesso' (403) | 'falhou' (nada carregado)
const erro = ref('');
const agora = ref(new Date());
// muda a cada atualização: as filas guardadas viram "velhas"
const geracao = ref(0);
let seq = 0;
let ultimaBusca = 0;

const selecionada = ref(null);
const cacheFilas = ref({});

// a conversa escolhida pega a versão nova da linha, se ela ainda existe
const atualizarSelecionada = rows => {
  const atual = selecionada.value;
  if (!atual) return;
  const nova = (rows || []).find(
    r => r.conversation_id === atual.conversation_id
  );
  if (nova) selecionada.value = nova;
};

const carregar = async () => {
  seq += 1;
  const meu = seq;
  ultimaBusca = Date.now();
  try {
    const { data } = await CrmAPI.getTriage();
    if (meu !== seq) return;
    triagem.value = data || {};
    erro.value = '';
    geracao.value += 1;
    atualizarSelecionada(data?.rows);
  } catch (error) {
    if (meu !== seq) return;
    const status = error?.response?.status;
    if (status === 404) erro.value = 'sem_backend';
    else if (status === 403) erro.value = 'sem_acesso';
    // falhou numa atualização: segue mostrando a última triagem boa
    else if (!triagem.value) erro.value = 'falhou';
  } finally {
    if (meu === seq) {
      carregando.value = false;
      agora.value = new Date();
    }
  }
};
const tentarDeNovo = () => {
  erro.value = '';
  carregando.value = true;
  carregar();
};

// ── os NÚMEROS: uma régua só (lembrada neste navegador), só para quem tem
// "Painel completo"; a equipe nem pede ao servidor ──
const lerPeriodo = () => {
  try {
    return lerPeriodoNumeros(localStorage.getItem(PERIODO_CHAVE));
  } catch {
    return lerPeriodoNumeros('');
  }
};
const periodo = ref(lerPeriodo());
const numeros = ref(null);
const numCarregando = ref(false);
// '' | 'falhou' (nada carregado) | 'sem_backend' (404/403: a faixa some)
const numErro = ref('');
let numSeq = 0;
const carregarNumeros = async () => {
  if (!painelCompleto.value) return;
  numSeq += 1;
  const meu = numSeq;
  numCarregando.value = true;
  try {
    const { data } = await CrmAPI.getTriage(paramsDosNumeros(periodo.value));
    if (meu !== numSeq) return;
    numeros.value = data || {};
    numErro.value = '';
  } catch (error) {
    if (meu !== numSeq) return;
    const status = error?.response?.status;
    if (status === 404 || status === 403) numErro.value = 'sem_backend';
    // falhou numa atualização: seguem os últimos números bons
    else if (!numeros.value) numErro.value = 'falhou';
  } finally {
    if (meu === numSeq) numCarregando.value = false;
  }
};
const tentarNumeros = () => {
  numErro.value = '';
  carregarNumeros();
};
watch(
  () => chaveDoPeriodo(periodo.value),
  () => {
    try {
      localStorage.setItem(PERIODO_CHAVE, JSON.stringify(periodo.value));
    } catch {
      // sem localStorage (janela anônima): vale só nesta visita
    }
    // período novo: os números antigos saem (não misturar períodos)
    numeros.value = null;
    carregarNumeros();
  }
);
watch(painelCompleto, sim => {
  if (sim && !numeros.value) carregarNumeros();
});

// ── atualização: 60 s com a aba visível; websocket no máximo a cada 10 s ──
const visivel = () => document.visibilityState === 'visible';
let relogio = null;
let esperaEvento = null;
const aoEvento = () => {
  // sem o endereço no servidor (ou sem acesso), só o relógio de 60 s tenta
  if (esperaEvento || ['sem_backend', 'sem_acesso'].includes(erro.value)) {
    return;
  }
  const espera = Math.max(0, 10000 - (Date.now() - ultimaBusca));
  esperaEvento = setTimeout(() => {
    esperaEvento = null;
    if (visivel()) carregar();
  }, espera);
};
const aoVoltarParaAba = () => {
  if (visivel() && Date.now() - ultimaBusca > 60000) carregar();
};
useEmitter('fetch_conversation_stats', aoEvento);
let relogioNumeros = null;
onMounted(() => {
  carregar();
  carregarNumeros();
  relogio = setInterval(() => {
    if (visivel()) carregar();
  }, 60000);
  relogioNumeros = setInterval(() => {
    if (visivel() && numErro.value !== 'sem_backend') carregarNumeros();
  }, 120000);
  document.addEventListener('visibilitychange', aoVoltarParaAba);
});
onUnmounted(() => {
  clearInterval(relogio);
  clearInterval(relogioNumeros);
  clearTimeout(esperaEvento);
  document.removeEventListener('visibilitychange', aoVoltarParaAba);
});

// as etapas da LISTA (rótulos do recorte; o mapa da equipe) e as do período
// (o mapa de quem tem os números)
const etapas = computed(() => triagem.value?.etapas || []);
const etapasMapa = computed(() =>
  painelCompleto.value ? numeros.value?.etapas || [] : etapas.value
);
const filas = computed(() => triagem.value?.filas || []);
const mostraNumeros = computed(
  () =>
    painelCompleto.value &&
    numErro.value !== 'sem_backend' &&
    !['sem_backend', 'sem_acesso'].includes(erro.value)
);

// ── filtro da lista ──
const filtro = ref(filtroInicial());
const vistos = ref(false);
const temp = ref('todos');
const trabalho = computed(() => filtro.value.aba === 'para_voce');

const trabalhoEl = ref(null);
const { width: larguraTrabalho } = useElementSize(trabalhoEl);
// lista + conversa lado a lado só quando cabe; senão, o balão
const largo = computed(() => larguraTrabalho.value >= 900);

const irParaLista = () =>
  nextTick(() => {
    const calmo = window.matchMedia('(prefers-reduced-motion: reduce)');
    trabalhoEl.value?.scrollIntoView({
      behavior: calmo.matches ? 'auto' : 'smooth',
      block: 'start',
    });
  });
const usarFiltro = novo => {
  filtro.value = novo;
  vistos.value = false;
  temp.value = 'todos';
};
const escolherAba = aba => usarFiltro(filtroDaAba(aba));
// o toque num número do cabeçalho: volta para "Para você", em aberto, e
// mostra só aquela temperatura
const escolherTemp = valor => {
  const paraVoce = filtroDaAba('para_voce');
  if (chaveDoFiltro(filtro.value) !== chaveDoFiltro(paraVoce)) {
    usarFiltro(paraVoce);
  }
  vistos.value = false;
  temp.value = valor;
  if (valor !== 'todos') irParaLista();
};
const escolherLinhaDoMapa = linha => {
  // tocar de novo na mesma linha tira o recorte
  if (mesmaLinha(filtro.value, linha)) {
    usarFiltro(filtroDaAba(filtro.value.aba));
    return;
  }
  usarFiltro(filtroDaLinha(linha));
  irParaLista();
};
const irParaFila = fila => {
  usarFiltro(filtroDaFila(fila));
  irParaLista();
};
const limparRecorte = () => usarFiltro(filtroDaAba(filtro.value.aba));
const recorte = computed(() => rotuloDoRecorte(filtro.value, etapas.value));

// ── as filas de trabalho (já vêm na triagem, na ordem do servidor) ──
const rowsTrabalho = computed(() => triagem.value?.rows || []);
const totalAbertos = computed(() => listaDeTrabalho(rowsTrabalho.value).length);
const totalVistos = computed(
  () => listaDeTrabalho(rowsTrabalho.value, { vistos: true }).length
);
const listaTrabalhoSemTemp = computed(() =>
  listaDeTrabalho(rowsTrabalho.value, {
    vistos: vistos.value,
    filtro: filtro.value,
  })
);
const contagemTemp = computed(() =>
  listaTrabalhoSemTemp.value.reduce(
    (acc, row) => {
      if (TEMPERATURAS.includes(row.temperatura)) acc[row.temperatura] += 1;
      return acc;
    },
    { quente: 0, morno: 0, frio: 0 }
  )
);
// 🔥 item 445: os três números de AGORA no cabeçalho (só os em aberto que
// esperam você, sem recorte do mapa) e o toque neles filtra a lista
const contagemAbertosTemp = computed(() =>
  listaDeTrabalho(rowsTrabalho.value).reduce(
    (acc, row) => {
      if (TEMPERATURAS.includes(row.temperatura)) acc[row.temperatura] += 1;
      return acc;
    },
    { quente: 0, morno: 0, frio: 0 }
  )
);
const listaTrabalho = computed(() =>
  temp.value === 'todos'
    ? listaTrabalhoSemTemp.value
    : listaTrabalhoSemTemp.value.filter(r => r.temperatura === temp.value)
);

// ── as outras filas: sob demanda, guardadas por filtro até atualizar ──
const chaveAtual = computed(() => chaveDoFiltro(filtro.value));
const filaAtual = computed(() => cacheFilas.value[chaveAtual.value] || null);
const POR_VEZ = 60;
const guardarFila = (chave, valor) => {
  cacheFilas.value = {
    ...cacheFilas.value,
    [chave]: { ...cacheFilas.value[chave], ...valor },
  };
};
const buscarFila = async ({ mais = false } = {}) => {
  if (trabalho.value || !triagem.value) return;
  const chave = chaveAtual.value;
  const atual = cacheFilas.value[chave];
  if (!mais && atual && atual.geracao === geracao.value) return;
  if (atual?.buscando) return;
  const jaTem = atual?.rows?.length || 0;
  const limit = mais ? jaTem + POR_VEZ : Math.max(POR_VEZ, jaTem);
  const params = paramsDaFila(filtro.value, limit);
  const minhaGeracao = geracao.value;
  guardarFila(chave, {
    rows: atual?.rows || [],
    total: atual?.total || 0,
    buscando: true,
    mais,
    falhou: false,
  });
  try {
    const { data } = await CrmAPI.getTriageRows(params);
    guardarFila(chave, {
      rows: data?.rows || [],
      total: numero(data?.total),
      geracao: minhaGeracao,
    });
    if (chave === chaveAtual.value) atualizarSelecionada(data?.rows);
  } catch {
    // atualização que falhou não apaga a lista que já estava na tela
    guardarFila(chave, { falhou: !jaTem });
  } finally {
    guardarFila(chave, { buscando: false, mais: false });
  }
};
watch([chaveAtual, geracao], () => buscarFila());
const tentarFila = () => {
  guardarFila(chaveAtual.value, { geracao: undefined, falhou: false });
  buscarFila();
};

// ── o que a lista mostra agora ──
const linhas = computed(() =>
  trabalho.value ? listaTrabalho.value : filaAtual.value?.rows || []
);
// peças de carregamento só na PRIMEIRA vez de cada fila; ao atualizar, a
// lista que já estava fica na tela
const listaCarregando = computed(() => {
  if (trabalho.value) return false;
  const atual = filaAtual.value;
  return !atual || (atual.geracao === undefined && !atual.falhou);
});
const listaFalhou = computed(
  () => !trabalho.value && !!filaAtual.value?.falhou
);
const podeMais = computed(() => {
  const atual = filaAtual.value;
  if (trabalho.value || !atual) return false;
  return (atual.rows?.length || 0) < atual.total;
});
const abas = computed(() =>
  ABAS.map(a => ({
    ...a,
    total:
      a.key === 'para_voce'
        ? totalAbertos.value
        : numero(filaPorChave(filas.value, a.key)),
  }))
);

// ── escolher alguém: conversa ao lado (largo) ou o balão (estreito) ──
const fx = ref(null);
const pontoDe = event =>
  event && Number.isFinite(event.clientX)
    ? { x: event.clientX, y: event.clientY }
    : { x: window.innerWidth / 2, y: window.innerHeight / 2 };
const sugestaoDe = row =>
  ehDeTrabalho(row?.fila) ? sugestaoPara(row, atendente.value) : '';
const pilulaDe = row =>
  ehDeTrabalho(row?.fila)
    ? rotuloCurto(row)
    : row?.rotulo || FILAS[row?.fila]?.rotulo || '';

const balao = ref(null);
const selecionar = (row, event) => {
  if (largo.value) {
    selecionada.value = row;
    return;
  }
  balao.value = {
    row,
    ponto: pontoDe(event),
    contato: contatoDaLinha(row, caixas.value),
    rascunho: sugestaoDe(row),
    marcado: false,
  };
};

const abrirClassico = row => {
  router.push(
    frontendURL(
      `accounts/${route.params.accountId}/conversations/${row.conversation_id}`
    )
  );
};
const copiar = async row => {
  try {
    await copyTextToClipboard(sugestaoDe(row));
    useAlert('Mensagem copiada');
  } catch {
    useAlert('Não consegui copiar.');
  }
};

// ── visto / voltar para aberto ──
const ocupadoId = ref(null);
const trocarLinha = (id, nova) => {
  if (!triagem.value) return;
  triagem.value = {
    ...triagem.value,
    rows: rowsTrabalho.value.map(r =>
      r.conversation_id === id ? { ...r, ...nova } : r
    ),
  };
  if (selecionada.value?.conversation_id === id) {
    selecionada.value = { ...selecionada.value, ...nova };
  }
};
const marcar = async (row, status, ponto) => {
  if (ocupadoId.value || !ehDeTrabalho(row?.fila)) return;
  ocupadoId.value = row.conversation_id;
  // a próxima é escolhida na lista de ANTES (a marcada sai dela)
  const antes = listaTrabalho.value;
  try {
    const { data } = await CrmAPI.markTriage(row.conversation_id, status);
    const nova = data && typeof data === 'object' ? data : {};
    trocarLinha(row.conversation_id, { ...nova, status });
    if (status === 'visto') {
      const p = ponto || pontoDe();
      fx.value?.burstAt(p.x, p.y, ['✅', '✨'], 5);
      const eraEssa =
        selecionada.value?.conversation_id === row.conversation_id;
      const proxima = eraEssa && proximaAberta(antes, row.conversation_id);
      if (proxima) selecionada.value = proxima;
    } else {
      useAlert('Voltou para aberto');
    }
    carregar();
  } catch {
    useAlert('Não consegui gravar. Tente de novo.');
  } finally {
    ocupadoId.value = null;
  }
};

// ela enviou uma mensagem na conversa ao lado: caso visto, vai para a próxima
const aoEnviarAoLado = () => {
  const row = selecionada.value;
  if (row && ehDeTrabalho(row.fila) && estaAberta(row)) {
    marcar(row, 'visto');
  }
};
// ela enviou pelo balão: caso visto (uma vez por balão aberto)
const aoEnviarNoBalao = () => {
  const atual = balao.value;
  if (!atual || atual.marcado) return;
  if (!ehDeTrabalho(atual.row.fila) || !estaAberta(atual.row)) return;
  atual.marcado = true;
  marcar(atual.row, 'visto', atual.ponto);
};
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <div class="cv-page p3 h-full w-full overflow-y-auto">
    <div class="p3-raiz c2-raiz max-w-none mx-auto p-4 sm:p-6 2xl:px-10">
      <C2Cabecalho
        v-model:periodo="periodo"
        class="p3-secao"
        :triagem="triagem"
        :contagem-temp="contagemAbertosTemp"
        :temp="trabalho && !vistos ? temp : 'todos'"
        :painel-completo="mostraNumeros"
        :numeros="numeros"
        :num-carregando="numCarregando"
        :total-abertos="totalAbertos"
        :total-vistos="totalVistos"
        @temp="escolherTemp"
      >
        <div
          v-if="!triagem && carregando"
          class="p3-vidro p3-vidro-pad"
          aria-busy="true"
        >
          <SkeletonPiece variant="block" class="h-40" :order="1" />
        </div>
        <p
          v-else-if="erro === 'sem_backend'"
          class="p3-vidro p3-vidro-pad p3-sub"
        >
          As Conversas 2.0 ainda estão chegando. Por enquanto, use as Conversas
          de sempre.
        </p>
        <p
          v-else-if="erro === 'sem_acesso'"
          class="p3-vidro p3-vidro-pad p3-sub"
        >
          As Conversas 2.0 não estão liberadas para você.
        </p>
        <div
          v-else-if="erro === 'falhou'"
          class="p3-vidro p3-vidro-pad flex flex-wrap items-center gap-3"
        >
          <p class="p3-sub m-0">Não consegui carregar as conversas.</p>
          <button type="button" class="p3-botao" @click="tentarDeNovo">
            <span class="i-lucide-refresh-cw" aria-hidden="true" />
            Tentar de novo
          </button>
        </div>
      </C2Cabecalho>

      <template v-if="triagem">
        <section
          ref="trabalhoEl"
          class="p3-secao c2-trabalho"
          :class="{ 'c2-trabalho-largo': largo }"
          aria-labelledby="c2-trabalho-titulo"
        >
          <h2 id="c2-trabalho-titulo" class="p3-titulo mb-4">
            Quem está em cada fila
            <span class="p3-l2">Escolha alguém e responda.</span>
          </h2>
          <div class="p3-vidro c2-moldura">
            <div class="c2-grade">
              <div class="p3-vidro c2-lista">
                <C2Lista
                  :abas="abas"
                  :aba="filtro.aba"
                  :recorte="recorte"
                  :vistos="vistos"
                  :total-vistos="totalVistos"
                  :temp="temp"
                  :contagem-temp="contagemTemp"
                  :linhas="linhas"
                  :carregando="listaCarregando"
                  :falhou="listaFalhou"
                  :pode-mais="podeMais"
                  :carregando-mais="!!filaAtual?.mais"
                  :selecionada-id="largo ? selecionada?.conversation_id : null"
                  :ocupado-id="ocupadoId"
                  :agora="agora"
                  @aba="escolherAba"
                  @vistos="valor => (vistos = valor)"
                  @temp="valor => (temp = valor)"
                  @limpar-recorte="limparRecorte"
                  @selecionar="selecionar"
                  @abrir="abrirClassico"
                  @visto="(row, event) => marcar(row, 'visto', pontoDe(event))"
                  @aberto="row => marcar(row, 'aberto')"
                  @copiar="copiar"
                  @mais="buscarFila({ mais: true })"
                  @tentar="tentarFila"
                />
              </div>

              <div v-if="largo" class="c2-lado">
                <C2Conversa
                  v-if="selecionada"
                  :row="selecionada"
                  :trabalho="ehDeTrabalho(selecionada.fila)"
                  :pilula="pilulaDe(selecionada)"
                  :sugestao="sugestaoDe(selecionada)"
                  :ocupado="ocupadoId === selecionada.conversation_id"
                  @visto="event => marcar(selecionada, 'visto', pontoDe(event))"
                  @aberto="marcar(selecionada, 'aberto')"
                  @abrir="abrirClassico(selecionada)"
                  @enviou="aoEnviarAoLado"
                />
                <div v-else class="p3-vidro c2-lado-vazio">
                  <span
                    class="i-lucide-message-circle text-3xl"
                    aria-hidden="true"
                  />
                  <p class="m-0">Escolha alguém na lista.</p>
                </div>
              </div>
            </div>
          </div>
        </section>

        <!-- a equipe: o mapa do que está nas filas agora (sem período) -->
        <C2Mapa
          v-if="!painelCompleto && etapas.length"
          class="p3-secao"
          :etapas="etapas"
          :filtro="filtro"
          @escolher="escolherLinhaDoMapa"
        />
      </template>

      <!-- os NÚMEROS: uma régua só, logo acima deles; só CEVICO -->
      <template v-if="mostraNumeros">
        <section class="p3-secao" aria-labelledby="c2-numeros-titulo">
          <!-- item 445: a régua subiu para o cabeçalho e manda aqui também -->
          <h2 id="c2-numeros-titulo" class="p3-titulo mb-4">
            Os números
            <span class="p3-l2"
              >Só da clínica CEVICO, no período lá de cima.</span
            >
          </h2>
          <C2Resumo
            :numeros="numeros"
            :carregando="numCarregando"
            :falhou="numErro === 'falhou'"
            :filas="filas"
            :esperando="totalAbertos"
            @ir="irParaFila"
            @tentar="tentarNumeros"
          />
        </section>

        <C2Mapa
          v-if="etapasMapa.length"
          class="p3-secao"
          :etapas="etapasMapa"
          :filtro="filtro"
          @escolher="escolherLinhaDoMapa"
        />

        <C2IA class="p3-secao" :periodo="periodo" />
      </template>
    </div>

    <EmojiFx ref="fx" />
    <Teleport to="body">
      <ConversationChatModal
        v-if="balao"
        :contact="balao.contato"
        :rascunho="balao.rascunho"
        @close="balao = null"
        @enviou="aoEnviarNoBalao"
      />
    </Teleport>
  </div>
</template>

<style scoped>
/* retorno de 30/11 ("otimização, layout, distribuição, eficiência"): menos
   ar entre as faixas, para a lista chegar mais cedo na tela */
.cv-page.p3 .c2-raiz > .p3-secao {
  margin-bottom: 28px;
}
.cv-page.p3 .c2-raiz > .p3-secao:last-child {
  margin-bottom: 0;
}
.c2-trabalho {
  scroll-margin-top: 16px;
}
/* ajuste 442 ("colocar uma segunda borda para não ficar essas duas soltas"):
   UMA moldura de vidro em volta da lista e da conversa, como o contêiner
   grande do Meu Painel 3; cada coluna segue com a sua borda por dentro, com
   o canto um pouco menor que o da moldura */
.cv-page.p3 .p3-vidro.c2-moldura {
  padding: 10px;
  border-radius: 32px;
}
@media (min-width: 640px) {
  .cv-page.p3 .p3-vidro.c2-moldura {
    padding: 14px;
  }
}
.cv-page.p3 .c2-moldura .p3-vidro {
  border-radius: 22px;
}
/* retorno de 30/11 ("a barra de scroll fica muito longa; dentro dessa coluna
   vai girando" e "não ficar esse espaçamento de baixo"):
   - LARGO: lista + conversa com a altura da janela (menos o título da faixa
     e as margens); a lista rola por dentro e a conversa tem a MESMA altura,
     então os dois lados terminam juntos, sem vão;
   - ESTREITO (celular): uma coisa embaixo da outra, mas a lista ainda rola
     dentro de uma altura limitada (só cresce até ela). */
.c2-grade {
  display: grid;
  gap: 16px;
  grid-template-columns: minmax(0, 1fr);
}
.c2-lista {
  display: flex;
  flex-direction: column;
  min-height: 0;
  padding: 16px;
  max-height: max(420px, calc(100vh - 160px));
  max-height: max(420px, calc(100dvh - 160px));
}
/* a moldura soma 2 × 14px: a grade encolhe o mesmo, para lista + conversa
   continuarem cabendo na altura da janela */
.c2-trabalho-largo .c2-grade {
  grid-template-columns: minmax(0, 38fr) minmax(0, 62fr);
  height: max(560px, calc(100vh - 156px));
  height: max(560px, calc(100dvh - 156px));
}
.c2-trabalho-largo .c2-lista {
  height: 100%;
  max-height: none;
}
.c2-lado {
  height: 100%;
  min-height: 0;
}
.c2-lado-vazio {
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  gap: 12px;
  height: 100%;
  padding: 24px;
  font-size: 0.95rem;
  font-weight: 600;
  color: var(--p3-tinta-2);
}
</style>
