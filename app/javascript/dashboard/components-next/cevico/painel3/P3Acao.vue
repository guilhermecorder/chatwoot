<script setup>
// 🧊 MEU PAINEL 3 (item 438) — o AMBIENTE DE AÇÃO: quem a atendente responde
// agora. É a mesma lista do vigia/radar do agendamento ("Quase agendou",
// CrmAPI.getSchedulingWatch), em cards, das oportunidades para os frios.
// Metade esquerda = os cards (abas Em aberto | Vistos e o filtro de
// temperatura); metade direita = P3Ajuda (termômetro, jogo do dia, dica,
// gráficos). No celular os cards vêm primeiro. Cor = ordem de toque
// (item 442): verde (oportunidade, chave `quente`) primeiro, amarelo
// (morno), vermelho (frio).
// "Responder aqui" abre o balão da conversa (o mesmo do CRM) com a mensagem
// sugerida já escrita; nada é enviado sozinho. Respondeu ou marcou visto:
// o caso sai da lista com uma pipoca de ✅; zerou as oportunidades, chuva
// de festa.
// 🪗 item 462 (11/12/2026), ele: "a primeira parte dos leads quentes… seja a
// sanfona… a gente possa recolher, porque os gestores… não precisam olhar
// para isso". Agora é a MESMA sanfona do Painel Aquisição (AqSecao): começa
// aberta, tocar no título recolhe e a escolha fica lembrada neste navegador.
// Fechada, o resumo (quentes / mornos / frios em aberto) segue à vista; a
// lista continua atualizando por trás para o resumo não mentir.
import { ref, computed, onMounted, onUnmounted } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useAlert } from 'dashboard/composables';
import { useMapGetter } from 'dashboard/composables/store';
import { frontendURL } from 'dashboard/helper/URLHelper';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import CrmAPI from 'dashboard/api/crm';
import EmojiFx from 'dashboard/components-next/cevico/EmojiFx.vue';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import ConversationChatModal from 'dashboard/routes/dashboard/crm/components/ConversationChatModal.vue';
import P3CardPaciente from 'dashboard/components-next/cevico/painel3/P3CardPaciente.vue';
import P3Ajuda from 'dashboard/components-next/cevico/painel3/P3Ajuda.vue';
import AqSecao from 'dashboard/components-next/cevico/aquisicao/AqSecao.vue';
import {
  TEMPERATURAS,
  TEMP_INFO,
  contarTemperaturas,
  ordenarPorTemperatura,
  progressoDoDia,
  rotuloCurto,
  sugestaoPara,
  temperaturaDe,
} from 'dashboard/helper/cevicoPainel3';

const props = defineProps({
  // primeiro nome de quem está logado (vai no [atendente] da sugestão)
  atendente: { type: String, default: '' },
  source: { type: String, default: 'cevico' },
  homeSemana: { type: Object, default: null },
  // item 442: painel SIMPLES da equipe (a ajuda mostra só jogo e orientações)
  enxuto: { type: Boolean, default: false },
});

const route = useRoute();
const router = useRouter();
const inboxes = useMapGetter('inboxes/getInboxes');

// ── a lista do vigia ──
const dados = ref(null);
const carregando = ref(true);
// '' | 'sem_acesso' (403) | 'falhou' (e nada carregado ainda)
const erro = ref('');
const agora = ref(new Date());
let seq = 0;
const carregar = async () => {
  seq += 1;
  const meu = seq;
  try {
    const { data } = await CrmAPI.getSchedulingWatch();
    if (meu !== seq) return;
    dados.value = data;
    erro.value = '';
  } catch (error) {
    if (meu !== seq) return;
    if (error?.response?.status === 403) erro.value = 'sem_acesso';
    // falhou numa atualização: segue mostrando a última lista boa
    else if (!dados.value) erro.value = 'falhou';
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

// a lista atualiza sozinha a cada 2 min (o vigia passa a cada 15)
let timer = null;
onMounted(() => {
  carregar();
  timer = setInterval(carregar, 120000);
});
onUnmounted(() => clearInterval(timer));

// vigia OU radar ligado (a mesma regra da lista "Quase agendou")
const ligado = computed(
  () =>
    dados.value?.config?.enabled === true ||
    dados.value?.radar?.config?.enabled === true
);
const linhas = computed(() => dados.value?.rows || []);
const abertos = computed(() => linhas.value.filter(r => r.status === 'aberto'));
const vistos = computed(() => linhas.value.filter(r => r.status === 'visto'));

// ── abas e filtro de temperatura ──
const aba = ref('aberto');
const filtro = ref('todos');
const listaAba = computed(() =>
  aba.value === 'aberto' ? abertos.value : vistos.value
);
const contagemAba = computed(() =>
  contarTemperaturas(listaAba.value, agora.value)
);
const contagemAbertos = computed(() =>
  contarTemperaturas(abertos.value, agora.value)
);
const visiveis = computed(() =>
  ordenarPorTemperatura(
    listaAba.value.filter(
      r =>
        filtro.value === 'todos' ||
        temperaturaDe(r, agora.value) === filtro.value
    ),
    agora.value
  )
);
const progresso = computed(() => progressoDoDia(linhas.value, agora.value));
const motivos = computed(() => {
  const porRotulo = abertos.value.reduce((acc, r) => {
    const rotulo = rotuloCurto(r);
    acc[rotulo] = (acc[rotulo] || 0) + 1;
    return acc;
  }, {});
  return Object.entries(porRotulo)
    .sort((a, b) => b[1] - a[1])
    .map(([label, n]) => ({ label, values: [n] }));
});
// o termômetro filtra os casos EM ABERTO; tocar de novo volta para "Todos"
const filtrarPeloTermometro = t => {
  aba.value = 'aberto';
  filtro.value = filtro.value === t ? 'todos' : t;
};
const VAZIO = {
  aberto: 'Ninguém esperando. Bom trabalho.',
  visto: 'Nenhum caso visto ainda.',
};
// o resumo da faixa da sanfona: só quando a lista existe de verdade
const temResumo = computed(
  () => !carregando.value && !erro.value && ligado.value
);
const textoVazio = computed(() =>
  filtro.value === 'todos' ? VAZIO[aba.value] : TEMP_INFO[filtro.value].vazio
);

// ── dica da coluna de ajuda: o card em foco ──
const foco = ref(null);
const focar = (row, ativo) => {
  if (ativo) foco.value = row;
  else if (foco.value?.conversation_id === row.conversation_id)
    foco.value = null;
};

// ── prêmio ──
const fx = ref(null);
const pontoDe = event =>
  event && Number.isFinite(event.clientX)
    ? { x: event.clientX, y: event.clientY }
    : { x: window.innerWidth / 2, y: window.innerHeight / 2 };
const comemorar = (ponto, quentesAntes) => {
  fx.value?.burstAt(ponto.x, ponto.y, ['✅', '✨'], 5);
  if (quentesAntes > 0 && contagemAbertos.value.quente === 0) {
    fx.value?.rain(['🎉', '✨', '✅'], 26);
  }
};

// ── visto / descartar (grava no servidor; quem marcou fica registrado) ──
const ocupado = ref(0);
const trocarLinha = (conversationId, nova) => {
  dados.value = {
    ...dados.value,
    rows: linhas.value
      .map(r => (r.conversation_id === conversationId ? { ...r, ...nova } : r))
      .filter(r => r.status !== 'descartado'),
  };
};
const marcar = async (row, status, ponto) => {
  if (ocupado.value) return;
  ocupado.value = row.conversation_id;
  const quentesAntes = contagemAbertos.value.quente;
  try {
    const { data: atualizada } = await CrmAPI.markSchedulingWatch(
      row.conversation_id,
      status
    );
    trocarLinha(row.conversation_id, atualizada || { status });
    if (status === 'visto') comemorar(ponto, quentesAntes);
    else useAlert('Caso descartado');
    carregar();
  } catch {
    useAlert('Não consegui gravar. Tente de novo.');
  } finally {
    ocupado.value = 0;
  }
};

// ── balão da conversa com a mensagem sugerida já escrita ──
// As linhas do vigia trazem conversa, contato, nome e o NOME da caixa; o
// balão precisa também do id e do canal da caixa (para os modelos do
// WhatsApp): vêm da lista de caixas que o sistema já carregou.
const chat = ref(null);
const contatoDe = row => {
  const caixa = (inboxes.value || []).find(i => i.name === row.inbox);
  return {
    contact_id: row.contact_id,
    name: row.name,
    labels: [],
    last_conversation_id: row.conversation_id,
    last_conversation: {
      inbox_id: row.inbox_id ?? caixa?.id,
      inbox_name: row.inbox,
      channel_type: row.channel_type ?? caixa?.channel_type,
      status: 'open',
    },
  };
};
const responder = (row, event) => {
  chat.value = {
    row,
    ponto: pontoDe(event),
    contato: contatoDe(row),
    rascunho: sugestaoPara(row, props.atendente),
    marcado: false,
  };
};
// respondeu pelo balão = caso visto (uma vez só por balão aberto)
const aoResponder = () => {
  const atual = chat.value;
  if (!atual || atual.marcado || atual.row.status !== 'aberto') return;
  atual.marcado = true;
  marcar(atual.row, 'visto', atual.ponto);
};

const abrirConversa = row => {
  router.push(
    frontendURL(
      `accounts/${route.params.accountId}/conversations/${row.conversation_id}`
    )
  );
};
const copiar = async row => {
  try {
    await copyTextToClipboard(sugestaoPara(row, props.atendente));
    useAlert('Mensagem copiada');
  } catch {
    useAlert('Não consegui copiar.');
  }
};
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <AqSecao
    id="acao"
    guarda="cevico.painel3.abertas"
    titulo="Quem responder agora"
    subtitulo="Comece pelos mais quentes."
    icone="i-lucide-message-circle-reply"
  >
    <template v-if="temResumo" #resumo>
      <span class="p3a-resumo-total tabular-nums">
        {{ abertos.length }} em aberto
      </span>
      <span
        v-for="t in TEMPERATURAS"
        :key="t"
        class="p3-pilula p3-pilula-temp p3a-resumo"
        :class="TEMP_INFO[t].classe"
      >
        <span :class="TEMP_INFO[t].icone" aria-hidden="true" />
        <b class="tabular-nums">{{ contagemAbertos[t] }}</b>
        {{ TEMP_INFO[t].plural }}
      </span>
    </template>

    <p v-if="erro === 'sem_acesso'" class="p3-vidro p3-vidro-pad p3-sub m-0">
      A lista de agendamento não está liberada para você. O resto do painel
      segue normal.
    </p>
    <div
      v-else-if="erro === 'falhou'"
      class="p3-vidro p3-vidro-pad flex flex-wrap items-center gap-3"
    >
      <p class="p3-sub m-0">Não consegui carregar a lista.</p>
      <button type="button" class="p3-botao" @click="tentarDeNovo">
        <span class="i-lucide-refresh-cw" aria-hidden="true" />
        Tentar de novo
      </button>
    </div>
    <p
      v-else-if="!carregando && !ligado"
      class="p3-vidro p3-vidro-pad p3-sub m-0"
    >
      O vigia do agendamento está desligado. Quando ele ligar, os pacientes
      aparecem aqui.
    </p>

    <div v-else class="p3-duo">
      <!-- metade esquerda: os cards -->
      <div class="p3-vidro p3-vidro-pad flex flex-col gap-5 min-w-0">
        <div class="flex flex-wrap items-center gap-3">
          <div class="p3-seg" role="group" aria-label="Lista">
            <button
              type="button"
              class="p3-seg-item"
              :aria-pressed="aba === 'aberto'"
              @click="aba = 'aberto'"
            >
              Em aberto
              <b class="tabular-nums">{{ abertos.length }}</b>
            </button>
            <button
              type="button"
              class="p3-seg-item"
              :aria-pressed="aba === 'visto'"
              @click="aba = 'visto'"
            >
              Vistos
              <b class="tabular-nums">{{ vistos.length }}</b>
            </button>
          </div>
          <div class="p3-seg" role="group" aria-label="Temperatura">
            <button
              type="button"
              class="p3-seg-item"
              :aria-pressed="filtro === 'todos'"
              @click="filtro = 'todos'"
            >
              Todos
            </button>
            <button
              v-for="t in TEMPERATURAS"
              :key="t"
              type="button"
              class="p3-seg-item"
              :class="TEMP_INFO[t].classe"
              :aria-pressed="filtro === t"
              @click="filtro = t"
            >
              <span
                :class="TEMP_INFO[t].icone"
                class="p3a-ic"
                aria-hidden="true"
              />
              {{ TEMP_INFO[t].plural }}
              <b class="tabular-nums">{{ contagemAba[t] }}</b>
            </button>
          </div>
        </div>

        <div v-if="carregando" class="p3-cards" aria-busy="true">
          <SkeletonPiece
            v-for="i in 4"
            :key="i"
            variant="block"
            class="h-40"
            :order="i"
          />
        </div>
        <div v-else-if="!visiveis.length" class="p3a-vazio">
          <span class="i-lucide-badge-check text-3xl" aria-hidden="true" />
          <p class="m-0">{{ textoVazio }}</p>
        </div>
        <div v-else class="p3-cards">
          <P3CardPaciente
            v-for="row in visiveis"
            :key="row.conversation_id"
            :row="row"
            :temperatura="temperaturaDe(row, agora)"
            :ocupado="ocupado === row.conversation_id"
            @responder="event => responder(row, event)"
            @abrir="abrirConversa(row)"
            @visto="event => marcar(row, 'visto', pontoDe(event))"
            @copiar="copiar(row)"
            @descartar="marcar(row, 'descartado')"
            @foco="ativo => focar(row, ativo)"
          />
        </div>
      </div>

      <!-- metade direita: ajuda e jogo -->
      <P3Ajuda
        :contagem="contagemAbertos"
        :filtro="aba === 'aberto' ? filtro : 'todos'"
        :progresso="progresso"
        :foco="foco"
        :motivos="motivos"
        :source="source"
        :home-semana="homeSemana"
        :enxuto="enxuto"
        @filtrar="filtrarPeloTermometro"
      />
    </div>

    <EmojiFx ref="fx" />
    <Teleport to="body">
      <ConversationChatModal
        v-if="chat"
        :contact="chat.contato"
        :rascunho="chat.rascunho"
        @close="chat = null"
        @enviou="aoResponder"
      />
    </Teleport>
  </AqSecao>
</template>

<style scoped>
/* mais forte que a pílula do kit (.cv-page.p3 .p3-pilula) */
.cv-page.p3 .p3-pilula.p3a-resumo {
  min-height: 30px;
  padding: 4px 12px;
  font-size: 0.8rem;
}
.p3a-resumo-total {
  font-size: 0.84rem;
  font-weight: 700;
  color: var(--p3-tinta-2);
}
:global(.dark .cv-page.p3 .p3a-resumo-total) {
  color: #cbd5e1;
}
.p3a-ic {
  color: var(--p3-t-letra);
}
.p3a-vazio {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 10px;
  padding: 40px 16px;
  text-align: center;
  font-size: 0.95rem;
  font-weight: 600;
  color: var(--p3-tinta-2);
}
</style>
