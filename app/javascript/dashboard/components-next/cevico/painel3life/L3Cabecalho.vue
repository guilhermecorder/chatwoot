<script setup>
// ☀️🧊 MEU PAINEL 3 da LIFE (30/11) — o CABEÇALHO, igual ao da CEVICO
// (P3Cabecalho, item 438): dois vidros lado a lado.
//   Esquerda (vidro de contraste): o elogio do dia e os três números de HOJE
//   com o de ontem embaixo: contatos novos, orçamentos enviados e conversão
//   (de quem chegou hoje, quantos já receberam orçamento). Fonte: a Jornada
//   da venda (crm/home?only=quote_journey), hoje × ontem.
//   Direita: a frase do dia, Filosofia | Bíblia (escolha salva por pessoa).
import { ref, computed, onMounted, onUnmounted } from 'vue';
import CrmAPI from 'dashboard/api/crm';
import { useUISettings } from 'dashboard/composables/useUISettings';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import { elogioDoDia } from 'dashboard/helper/cevicoPainel3';
import { fraseDoDia } from 'dashboard/helper/cevicoFrases';
import { periodRangeFor } from 'dashboard/helper/cevicoPeriod';

const props = defineProps({
  nome: { type: String, default: '' },
  // 'novo' | 'v3'
  estilo: { type: String, default: 'v3' },
  // 🎛️ 01/12: quem tem o painel simples não volta para o Meu Painel de antes
  podeTrocar: { type: Boolean, default: true },
});

const emit = defineEmits(['trocarEstilo']);

const { uiSettings, updateUISettings } = useUISettings();

const agora = ref(new Date());
const elogio = computed(() => elogioDoDia(props.nome, agora.value));

// ── os três números de hoje (e de ontem) ──
const hoje = ref(null);
const ontem = ref(null);
const carregando = ref(true);
let seq = 0;
const jornada = preset =>
  CrmAPI.getHome({
    only: 'quote_journey',
    preset,
    ...periodRangeFor(preset),
  }).then(({ data }) => data?.quote_journey || null);
const carregar = async () => {
  seq += 1;
  const meu = seq;
  try {
    const [h, o] = await Promise.all([jornada('today'), jornada('yesterday')]);
    if (meu !== seq) return;
    hoje.value = h;
    ontem.value = o;
  } catch {
    // falhou: fica o último número bom; sem nenhum, aparece "—"
  } finally {
    if (meu === seq) carregando.value = false;
  }
};

const conta = (j, key) =>
  j ? ((j.steps || []).find(s => s.key === key)?.count ?? 0) : null;
const numero = v =>
  v === null || v === undefined ? '—' : Number(v).toLocaleString('pt-BR');
const conversao = j => {
  const leads = conta(j, 'leads');
  if (!leads) return '—';
  return `${Math.round((conta(j, 'enviado') * 100) / leads)}%`;
};
const NUMEROS = computed(() => [
  {
    key: 'contatos',
    rotulo: 'Contatos',
    icone: 'i-lucide-user-plus',
    valor: numero(conta(hoje.value, 'leads')),
    ontem: numero(conta(ontem.value, 'leads')),
    titulo:
      'Contatos novos que chegaram hoje (a primeira etapa da Jornada da venda). "Ontem" é o dia de ontem inteiro.',
  },
  {
    key: 'orcamentos',
    rotulo: 'Orçamentos',
    icone: 'i-lucide-file-check',
    valor: numero(conta(hoje.value, 'enviado')),
    ontem: numero(conta(ontem.value, 'enviado')),
    titulo:
      'Dos contatos que chegaram hoje, quantos já receberam o orçamento. "Ontem" é a mesma conta para quem chegou ontem.',
  },
  {
    key: 'conversao',
    rotulo: 'Conversão',
    icone: 'i-lucide-percent',
    valor: conversao(hoje.value),
    ontem: conversao(ontem.value),
    titulo:
      'De quem chegou hoje, a parte que já recebeu orçamento. "Ontem" é a mesma conta de ontem.',
  },
]);

const ESTILOS = [
  { key: 'novo', rotulo: 'Novo', titulo: 'Meu Painel de antes' },
  { key: 'v3', rotulo: '3', titulo: 'Painel 3, na ponta dos dedos' },
];

// ── frase do dia ──
const TIPOS = [
  { key: 'filosofia', rotulo: 'Filosofia', icone: 'i-lucide-lightbulb' },
  { key: 'biblia', rotulo: 'Bíblia', icone: 'i-lucide-book-open' },
];
const tipo = ref(
  uiSettings.value?.cevico_home_frase_tipo === 'biblia' ? 'biblia' : 'filosofia'
);
const passo = ref(0);
const frase = computed(() => fraseDoDia(agora.value, tipo.value, passo.value));
const escolherTipo = key => {
  if (tipo.value === key) return;
  tipo.value = key;
  passo.value = 0;
  updateUISettings({ cevico_home_frase_tipo: key });
};

// atualiza os números a cada 2 min (o mesmo ritmo do Meu Painel)
let timer = null;
onMounted(() => {
  carregar();
  timer = setInterval(() => {
    agora.value = new Date();
    carregar();
  }, 120000);
});
onUnmounted(() => clearInterval(timer));
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <div class="p3-duo l3-cab">
    <!-- esquerda: elogio + números de hoje -->
    <section class="p3-vidro p3-vidro-fundo p3-vidro-pad flex flex-col gap-6">
      <div class="flex flex-wrap items-start justify-between gap-4">
        <h1 class="p3-titulo m-0 min-w-0 flex-1 basis-60">
          {{ elogio.linha1 }}
          <span class="p3-l2">{{ elogio.linha2 }}</span>
        </h1>
        <div
          v-if="podeTrocar"
          class="p3-seg l3-mini"
          role="group"
          aria-label="Estilo do Meu Painel"
        >
          <button
            v-for="e in ESTILOS"
            :key="e.key"
            type="button"
            class="p3-seg-item"
            :title="e.titulo"
            :aria-pressed="estilo === e.key"
            @click="emit('trocarEstilo', e.key)"
          >
            {{ e.rotulo }}
          </button>
        </div>
      </div>

      <div class="flex flex-col gap-3">
        <p class="p3-rotulo m-0">Hoje</p>
        <div class="p3-tres">
          <div
            v-for="n in NUMEROS"
            :key="n.key"
            class="p3-lente flex flex-col gap-2"
            :title="n.titulo"
          >
            <span class="p3-rotulo inline-flex items-center gap-1.5">
              <span :class="n.icone" aria-hidden="true" />
              {{ n.rotulo }}
            </span>
            <SkeletonPiece
              v-if="carregando && !hoje"
              variant="line"
              class="!h-8 w-16"
            />
            <span v-else class="p3-num">{{ n.valor }}</span>
            <span class="l3-ontem">ontem {{ n.ontem }}</span>
          </div>
        </div>
      </div>
    </section>

    <!-- direita: frase do dia -->
    <section class="p3-vidro p3-vidro-pad flex flex-col gap-5">
      <div class="flex flex-wrap items-center justify-between gap-3">
        <h2 class="p3-h3 m-0">Frase do dia</h2>
        <div class="p3-seg" role="group" aria-label="Tipo de frase">
          <button
            v-for="t in TIPOS"
            :key="t.key"
            type="button"
            class="p3-seg-item"
            :aria-pressed="tipo === t.key"
            @click="escolherTipo(t.key)"
          >
            <span :class="t.icone" aria-hidden="true" />
            {{ t.rotulo }}
          </button>
        </div>
      </div>
      <blockquote class="l3-frase m-0 flex-1" aria-live="polite">
        <p class="m-0">“{{ frase.texto }}”</p>
        <footer class="p3-sub mt-3">{{ frase.fonte }}</footer>
      </blockquote>
      <div>
        <button type="button" class="p3-botao" @click="passo += 1">
          <span class="i-lucide-refresh-cw" aria-hidden="true" />
          Mais uma
        </button>
      </div>
    </section>
  </div>
</template>

<style scoped>
.l3-cab .l3-mini .p3-seg-item {
  height: 26px;
  padding: 0 10px;
  font-size: 0.72rem;
}
.l3-ontem {
  font-size: 0.72rem;
  font-variant-numeric: tabular-nums;
  color: rgba(255, 255, 255, 0.8);
}
.l3-frase p {
  font-size: inherit;
  line-height: inherit;
}
.l3-frase {
  display: flex;
  flex-direction: column;
  justify-content: center;
  font-size: clamp(1.2rem, 1rem + 0.9vw, 1.75rem);
  line-height: 1.4;
  font-weight: 600;
  letter-spacing: -0.01em;
  text-wrap: pretty;
  overflow-wrap: anywhere;
}
</style>
