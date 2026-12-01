<script setup>
// ☀️🧊 MEU PAINEL 3 da LIFE (30/11) — o AMBIENTE DE AÇÃO, no molde do P3Acao
// da CEVICO: quem responder agora. É a lista do Radar "quem está esperando
// por gente" (a IA chamou uma pessoa e ninguém respondeu ainda), em cards, do
// mais quente para o mais frio. Metade esquerda = os cards (filtro de
// temperatura); metade direita = L3Ajuda (termômetro, jogo do dia,
// orientações e donuts). No celular os cards vêm primeiro. Cor = ordem de
// toque (item 442 da CEVICO): vermelho (quente) primeiro, amarelo, cinza (01/12).
// "Responder aqui" abre o balão da conversa com a resposta sugerida já
// escrita; nada é enviado sozinho. Respondeu: o card sai da lista com uma
// pipoca de ✅; zerou os quentes, chuva de festa.
import { ref, computed, onMounted, onUnmounted } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useAlert } from 'dashboard/composables';
import { frontendURL } from 'dashboard/helper/URLHelper';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import CrmAPI from 'dashboard/api/crm';
import EmojiFx from 'dashboard/components-next/cevico/EmojiFx.vue';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import ConversationChatModal from 'dashboard/routes/dashboard/crm/components/ConversationChatModal.vue';
import L3Card from './L3Card.vue';
import L3Ajuda from './L3Ajuda.vue';
import {
  TEMPERATURAS,
  TEMP_INFO,
  contarLife,
  ordenarLife,
  temperaturaLife,
} from 'dashboard/helper/lifePainel3';
import { periodRangeFor } from 'dashboard/helper/cevicoPeriod';

const route = useRoute();
const router = useRouter();

// ── a lista do Radar (90 dias: quem pediu gente e ainda espera) ──
const radar = ref(null);
const radarHoje = ref(null);
const carregando = ref(true);
const erro = ref(false);
let seq = 0;
const economia = preset =>
  CrmAPI.getHome({
    only: 'economics',
    preset,
    ...periodRangeFor(preset),
  }).then(({ data }) => data?.economics?.team?.human_requests || null);
const carregar = async () => {
  seq += 1;
  const meu = seq;
  try {
    const [lista, hoje] = await Promise.all([
      economia('last90'),
      economia('today'),
    ]);
    if (meu !== seq) return;
    radar.value = lista;
    radarHoje.value = hoje;
    erro.value = false;
  } catch {
    // falhou numa atualização: segue mostrando a última lista boa
    if (meu === seq && !radar.value) erro.value = true;
  } finally {
    if (meu === seq) carregando.value = false;
  }
};
const tentarDeNovo = () => {
  erro.value = false;
  carregando.value = true;
  carregar();
};
let timer = null;
onMounted(() => {
  carregar();
  timer = setInterval(carregar, 120000);
});
onUnmounted(() => clearInterval(timer));

// quem já respondemos nesta visita sai da lista na hora (o Radar confirma depois)
const respondidos = ref(new Set());
const abertos = computed(() =>
  (radar.value?.sem_resposta_lista || []).filter(
    w => !respondidos.value.has(w.conversation_id)
  )
);
const filtro = ref('todos');
const contagem = computed(() => contarLife(abertos.value));
const visiveis = computed(() =>
  ordenarLife(
    abertos.value.filter(
      w => filtro.value === 'todos' || temperaturaLife(w) === filtro.value
    )
  )
);
// mostra 8 de cada vez; o resto em "ver todos"
const LIMITE = 8;
const verTodos = ref(false);
const mostrados = computed(() =>
  verTodos.value ? visiveis.value : visiveis.value.slice(0, LIMITE)
);
const filtrar = t => {
  filtro.value = filtro.value === t ? 'todos' : t;
  verTodos.value = false;
};
const textoVazio = computed(() =>
  filtro.value === 'todos'
    ? 'Ninguém esperando. Bom trabalho.'
    : `Nenhum ${TEMP_INFO[filtro.value].rotulo.toLowerCase()} aqui.`
);

// ── jogo do dia ──
const jogo = computed(() => {
  const h = radarHoje.value || {};
  const total = h.total || 0;
  const feitos = (h.answered || 0) + respondidos.value.size;
  return {
    feitos,
    total,
    pct: total ? Math.min(100, Math.round((feitos * 100) / total)) : 0,
  };
});
// ── orientações: a dica do card em foco ──
const foco = ref(null);
const focar = (row, ativo) => {
  if (ativo) foco.value = row;
  else if (foco.value?.conversation_id === row.conversation_id)
    foco.value = null;
};
// ── motivos em aberto ──
const motivos = computed(() => {
  const porRotulo = abertos.value.reduce((acc, w) => {
    const rotulo = w.topic_label || 'Outros';
    acc[rotulo] = (acc[rotulo] || 0) + 1;
    return acc;
  }, {});
  return Object.entries(porRotulo)
    .sort((a, b) => b[1] - a[1])
    .map(([label, n]) => ({ label, values: [n] }));
});
// ── prêmio ──
const fx = ref(null);
const pontoDe = event =>
  event && Number.isFinite(event.clientX)
    ? { x: event.clientX, y: event.clientY }
    : { x: window.innerWidth / 2, y: window.innerHeight / 2 };

// ── balão da conversa com a resposta sugerida já escrita ──
const chat = ref(null);
const contatoDe = row => ({
  contact_id: row.contact_id,
  name: row.name,
  labels: [],
  last_conversation_id: row.conversation_id,
  last_conversation: {
    inbox_id: row.inbox_id,
    channel_type: row.channel_type,
    status: 'open',
  },
});
const abrirConversa = row => {
  router.push(
    frontendURL(
      `accounts/${route.params.accountId}/conversations/${row.display_id}`
    )
  );
};
const responder = (row, event) => {
  // sem o contato (Radar antigo em cache): vai para a conversa
  if (!row.contact_id) {
    abrirConversa(row);
    return;
  }
  chat.value = {
    row,
    ponto: pontoDe(event),
    contato: contatoDe(row),
    rascunho: row.sugestao || '',
    feito: false,
  };
};
const aoResponder = () => {
  const atual = chat.value;
  if (!atual || atual.feito) return;
  atual.feito = true;
  const quentesAntes = contagem.value.quente;
  respondidos.value = new Set([
    ...respondidos.value,
    atual.row.conversation_id,
  ]);
  fx.value?.burstAt(atual.ponto.x, atual.ponto.y, ['✅', '✨'], 5);
  if (quentesAntes > 0 && contagem.value.quente === 0) {
    fx.value?.rain(['🎉', '☀️', '✅'], 26);
  }
};
const copiar = async row => {
  try {
    await copyTextToClipboard(row.sugestao || '');
    useAlert('Resposta copiada');
  } catch {
    useAlert('Não consegui copiar.');
  }
};
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <section aria-labelledby="l3-acao-titulo">
    <h2 id="l3-acao-titulo" class="p3-titulo mb-6">
      Quem responder agora
      <span class="p3-l2">Comece pelos quentes, os vermelhos.</span>
    </h2>

    <div
      v-if="erro"
      class="p3-vidro p3-vidro-pad flex flex-wrap items-center gap-3"
    >
      <p class="p3-sub m-0">Não consegui carregar a lista.</p>
      <button type="button" class="p3-botao" @click="tentarDeNovo">
        <span class="i-lucide-refresh-cw" aria-hidden="true" />
        Tentar de novo
      </button>
    </div>

    <div v-else class="p3-duo">
      <!-- metade esquerda: os cards -->
      <div class="p3-vidro p3-vidro-pad flex flex-col gap-5 min-w-0">
        <div class="p3-seg self-start" role="group" aria-label="Temperatura">
          <button
            type="button"
            class="p3-seg-item"
            :aria-pressed="filtro === 'todos'"
            @click="filtrar('todos')"
          >
            Todos
            <b class="tabular-nums">{{ abertos.length }}</b>
          </button>
          <button
            v-for="t in TEMPERATURAS"
            :key="t"
            type="button"
            class="p3-seg-item"
            :class="TEMP_INFO[t].classe"
            :aria-pressed="filtro === t"
            @click="filtrar(t)"
          >
            <span
              :class="TEMP_INFO[t].icone"
              class="l3-ic"
              aria-hidden="true"
            />
            {{ TEMP_INFO[t].plural }}
            <b class="tabular-nums">{{ contagem[t] }}</b>
          </button>
        </div>

        <div v-if="carregando && !radar" class="p3-cards" aria-busy="true">
          <SkeletonPiece
            v-for="i in 4"
            :key="i"
            variant="block"
            class="h-40"
            :order="i"
          />
        </div>
        <div v-else-if="!visiveis.length" class="l3-vazio">
          <span class="i-lucide-badge-check text-3xl" aria-hidden="true" />
          <p class="m-0">{{ textoVazio }}</p>
        </div>
        <template v-else>
          <div class="p3-cards">
            <L3Card
              v-for="row in mostrados"
              :key="row.conversation_id"
              :row="row"
              @responder="event => responder(row, event)"
              @abrir="abrirConversa(row)"
              @copiar="copiar(row)"
              @foco="ativo => focar(row, ativo)"
            />
          </div>
          <button
            v-if="visiveis.length > LIMITE"
            type="button"
            class="p3-botao self-center"
            @click="verTodos = !verTodos"
          >
            <span
              :class="
                verTodos ? 'i-lucide-chevron-up' : 'i-lucide-chevron-down'
              "
              aria-hidden="true"
            />
            {{ verTodos ? 'Mostrar menos' : `Ver todos (${visiveis.length})` }}
          </button>
        </template>
      </div>

      <!-- metade direita: ajuda e jogo (item 442 da CEVICO) -->
      <L3Ajuda
        :contagem="contagem"
        :filtro="filtro"
        :jogo="jogo"
        :foco="foco"
        :motivos="motivos"
        :radar="radar"
        @filtrar="filtrar"
      />
    </div>

    <EmojiFx ref="fx" />
    <Teleport to="body">
      <ConversationChatModal
        v-if="chat"
        :contact="chat.contato"
        :rascunho="chat.rascunho"
        @close="chat = null"
        @replied="aoResponder"
      />
    </Teleport>
  </section>
</template>

<style scoped>
.l3-ic {
  color: var(--p3-t-letra);
}
.l3-vazio {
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
