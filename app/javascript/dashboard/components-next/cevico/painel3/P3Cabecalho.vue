<script setup>
// 🧊 MEU PAINEL 3 (item 438) — o CABEÇALHO: dois vidros lado a lado.
//   Esquerda (vidro de contraste): o elogio do dia no lugar do "Boa tarde",
//   os três números de HOJE (contatos · agendamentos · conversão, cada um
//   com o "ontem") e, discretos no canto, a chavinha Clássico | Novo | 3 e
//   o botão Avisos (abre a área de avisos que o Painel 3 guarda).
//   Direita: a frase do dia, Filosofia | Bíblia (escolha salva por pessoa),
//   e "Mais uma" para andar na lista (só nesta visita).
// Os números vêm da Visão geral (CrmAPI.getOverview, preset 'today'): o
// "anterior" de um dia é o dia de ontem inteiro (o servidor usa o período de
// mesmo tamanho logo antes, sem base de comparação).
import { ref, computed, watch, onMounted, onUnmounted } from 'vue';
import CrmAPI from 'dashboard/api/crm';
import { useUISettings } from 'dashboard/composables/useUISettings';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import { elogioDoDia } from 'dashboard/helper/cevicoPainel3';
import { fraseDoDia } from 'dashboard/helper/cevicoFrases';

const props = defineProps({
  nome: { type: String, default: '' },
  source: { type: String, default: 'cevico' },
  // 'classico' | 'novo' | 'v3'
  estilo: { type: String, default: 'v3' },
  avisosTotal: { type: Number, default: 0 },
  avisosAbertos: { type: Boolean, default: false },
  // item 442: só o administrador vê a chavinha "Ver como a equipe"
  podeVerComoEquipe: { type: Boolean, default: false },
  verComoEquipe: { type: Boolean, default: false },
});

const emit = defineEmits(['trocarEstilo', 'alternarAvisos', 'alternarEquipe']);

const { uiSettings, updateUISettings } = useUISettings();

// o relógio da tela: elogio e frase mudam sozinhos quando vira o dia
const agora = ref(new Date());
const elogio = computed(() => elogioDoDia(props.nome, agora.value));

// ── os três números de hoje ──
const entrada = ref(null);
const carregando = ref(true);
let seq = 0;
const carregar = async () => {
  seq += 1;
  const meu = seq;
  try {
    const { data } = await CrmAPI.getOverview({
      preset: 'today',
      source: props.source,
    });
    if (meu !== seq) return;
    entrada.value = data?.entrada || null;
  } catch {
    // falhou: fica o último número bom; sem nenhum, aparece "—"
  } finally {
    if (meu === seq) carregando.value = false;
  }
};
watch(() => props.source, carregar);

const numero = v =>
  v === null || v === undefined ? '—' : Number(v).toLocaleString('pt-BR');
const porcento = v =>
  v === null || v === undefined
    ? '—'
    : `${Number(v).toLocaleString('pt-BR', { maximumFractionDigits: 1 })}%`;
const NUMEROS = computed(() => {
  const e = entrada.value || {};
  return [
    {
      key: 'contatos',
      rotulo: 'Contatos',
      icone: 'i-lucide-user-plus',
      valor: numero(e.novos?.valor),
      ontem: numero(e.novos?.anterior),
      titulo:
        'Contatos novos que chegaram hoje pelas portas de entrada (o mesmo universo de leads do Meu Painel). "Ontem" é o dia de ontem inteiro.',
    },
    {
      key: 'agendamentos',
      rotulo: 'Agendamentos',
      icone: 'i-lucide-calendar-check',
      valor: numero(e.agendaram_total?.valor),
      ontem: numero(e.agendaram_total?.anterior),
      titulo:
        'Pessoas (sem repetir) que entraram na coluna de agendamento hoje: leads novos e base. "Ontem" é o dia de ontem inteiro.',
    },
    {
      key: 'conversao',
      rotulo: 'Conversão',
      icone: 'i-lucide-percent',
      valor: porcento(e.taxa_agendamento),
      ontem: porcento(e.taxa_agendamento_anterior),
      titulo:
        'Dos contatos novos de hoje, quantos já agendaram (só os novos, a mesma turma em cima e embaixo). "Ontem" é o dia de ontem inteiro.',
    },
  ];
});

const ESTILOS = [
  { key: 'classico', rotulo: 'Clássico', titulo: 'Meu Painel clássico' },
  { key: 'novo', rotulo: 'Novo', titulo: 'Meu Painel novo' },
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
  <div class="p3-duo p3a-cab">
    <!-- esquerda: elogio + números de hoje -->
    <section class="p3-vidro p3-vidro-fundo p3-vidro-pad flex flex-col gap-6">
      <div class="flex flex-wrap items-start justify-between gap-4">
        <h1 class="p3-titulo m-0 min-w-0 flex-1 basis-60">
          {{ elogio.linha1 }}
          <span class="p3-l2">{{ elogio.linha2 }}</span>
        </h1>
        <div class="flex flex-wrap items-center gap-2">
          <div
            class="p3-seg p3a-mini"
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
          <button
            v-if="podeVerComoEquipe"
            type="button"
            class="p3-botao p3a-equipe"
            :aria-pressed="verComoEquipe"
            :title="
              verComoEquipe
                ? 'Voltar ao painel completo'
                : 'Ver o painel simples, como a equipe vê (sem indicadores e sem valores em R$)'
            "
            @click="emit('alternarEquipe')"
          >
            <span
              :class="verComoEquipe ? 'i-lucide-eye-off' : 'i-lucide-users'"
              aria-hidden="true"
            />
            {{ verComoEquipe ? 'Vendo como a equipe' : 'Ver como a equipe' }}
          </button>
          <button
            type="button"
            class="p3-botao"
            :aria-pressed="avisosAbertos"
            :title="
              avisosAbertos
                ? 'Esconder os avisos'
                : 'Ver os avisos: aniversários, robôs, radar e blocos de alerta'
            "
            @click="emit('alternarAvisos')"
          >
            <span class="i-lucide-bell" aria-hidden="true" />
            Avisos
            <span v-if="avisosTotal" class="p3a-bolinha">
              {{ avisosTotal }}
            </span>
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
              v-if="carregando && !entrada"
              variant="line"
              class="!h-8 w-16"
            />
            <span v-else class="p3-num">{{ n.valor }}</span>
            <span class="p3a-ontem">ontem {{ n.ontem }}</span>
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
      <blockquote class="p3a-frase m-0 flex-1" aria-live="polite">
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
/* chavinha do estilo: menor e mais quieta no canto */
.p3a-cab .p3a-mini .p3-seg-item {
  height: 26px;
  padding: 0 10px;
  font-size: 0.72rem;
}
.p3a-bolinha {
  display: inline-grid;
  place-items: center;
  min-width: 20px;
  height: 20px;
  padding: 0 6px;
  border-radius: 9999px;
  font-size: 0.7rem;
  font-weight: 800;
  font-variant-numeric: tabular-nums;
  color: #0b1a40;
  background: #fff;
}
.p3a-ontem {
  font-size: 0.72rem;
  font-variant-numeric: tabular-nums;
  color: rgba(255, 255, 255, 0.8);
}
.p3a-frase p {
  font-size: inherit;
  line-height: inherit;
}
.p3a-frase {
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
