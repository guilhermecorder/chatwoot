<script setup>
// 🧊 MEU PAINEL 3 (item 438) — o CARD de um paciente do vigia do agendamento.
// À vista só o essencial: a conta de temperatura (joia, sol, floco, com a
// palavra no title), o nome inteiro, uma pílula com o estágio e quem resolve,
// e "INSTAGRAM 2 · há 2 h". O resto (o resumo e o porquê da temperatura) fica
// no "ver mais", que abre por clique ou teclado. Três botões redondos:
// responder aqui (balão com a mensagem já escrita), abrir a conversa, visto.
// Botão direito (ou segurar o dedo) abre o menu do kit, onde mora o Descartar.
// Retorno dele de 30/11: o card ganha CONTORNO na cor da temperatura
// (item 442: verde, amarelo, vermelho = ordem de toque) pela própria
// classe p3-quente/morno/frio; o visual mora em _cevico-painel3.scss (.p3-cartao:is(...)).
// ✨ item 439 (Conversas 2.0) reusa o card com props opcionais: só leitura
// (sem visto/descartar), card escolhido, pílula/linha de baixo/menu próprios
// e um selo extra (slot `selo`). Sem elas, o card é o mesmo do Meu Painel 3.
import { ref, computed } from 'vue';
import { vCvMenu } from 'dashboard/composables/useCevicoContextMenu';
import {
  TEMP_INFO,
  quemResolve,
  rotuloCurto,
} from 'dashboard/helper/cevicoPainel3';

const props = defineProps({
  row: { type: Object, required: true },
  temperatura: { type: String, required: true },
  ocupado: { type: Boolean, default: false },
  // ✨ item 439 — tudo opcional; '' / null = o comportamento de sempre
  somenteLeitura: { type: Boolean, default: false },
  selecionado: { type: Boolean, default: false },
  pilula: { type: String, default: '' },
  metaTexto: { type: String, default: '' },
  rotuloPrincipal: { type: String, default: 'Responder aqui' },
  // (event) => itens do menu do botão direito, no lugar dos de sempre
  menuItens: { type: Function, default: null },
});

const emit = defineEmits([
  'responder',
  'abrir',
  'visto',
  'copiar',
  'descartar',
  'foco',
]);

const info = computed(() => TEMP_INFO[props.temperatura] || TEMP_INFO.frio);
// linha sem temperatura (Conversas 2.0, filas só de leitura): sem a conta
const temTemperatura = computed(() => !!props.temperatura);
const daEquipe = computed(() => quemResolve(props.row) === 'gente');
const estagio = computed(() => props.pilula || rotuloCurto(props.row));
const emAberto = computed(() => props.row.status === 'aberto');
const podeMarcar = computed(() => emAberto.value && !props.somenteLeitura);
const classes = computed(() => [
  temTemperatura.value ? info.value.classe : '',
  emAberto.value || props.somenteLeitura ? '' : 'p3-cartao-visto',
  props.selecionado ? 'p3a-escolhido' : '',
]);

// "há 2 h", "há 3 dias" (o mesmo jeito da lista "Quase agendou")
const haQuanto = iso => {
  if (!iso) return '';
  const minutos = Math.max(0, Math.round((Date.now() - new Date(iso)) / 60000));
  if (minutos < 60) return `há ${minutos} min`;
  const horas = Math.round(minutos / 60);
  if (horas < 48) return `há ${horas} h`;
  return `há ${Math.round(horas / 24)} dias`;
};
const meta = computed(
  () =>
    props.metaTexto ||
    [
      props.row.inbox,
      haQuanto(props.row.desde || props.row.detectado_at),
      props.row.visto_por ? `visto por ${props.row.visto_por}` : '',
    ]
      .filter(Boolean)
      .join(' · ')
);
const temMais = computed(
  () => !!(props.row.resumo || props.row.temperatura_motivo)
);

// "ver mais" aberto segura a dica da coluna de ajuda neste card
const mais = ref(false);
const alternarMais = () => {
  mais.value = !mais.value;
  emit('foco', mais.value);
};
const raiz = ref(null);
const sair = event => {
  if (mais.value) return;
  if (event?.relatedTarget && raiz.value?.contains(event.relatedTarget)) return;
  emit('foco', false);
};

const itensDeSempre = event => [
  {
    label: 'Responder aqui',
    icon: 'i-lucide-message-circle',
    action: () => emit('responder', event),
  },
  {
    label: 'Abrir a conversa',
    icon: 'i-lucide-external-link',
    action: () => emit('abrir'),
  },
  ...(podeMarcar.value
    ? [
        {
          label: 'Marcar visto',
          icon: 'i-lucide-check',
          action: () => emit('visto', event),
        },
      ]
    : []),
  {
    label: 'Copiar mensagem sugerida',
    icon: 'i-lucide-copy',
    action: () => emit('copiar'),
  },
  ...(props.somenteLeitura
    ? []
    : [
        { separator: true },
        {
          label: 'Descartar',
          icon: 'i-lucide-trash-2',
          danger: true,
          hint: 'Tira o caso da lista',
          action: () => emit('descartar'),
        },
      ]),
];
const menu = event => ({
  title: props.row.name,
  subtitle: estagio.value,
  items: props.menuItens ? props.menuItens(event) : itensDeSempre(event),
});
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <article
    ref="raiz"
    v-cv-menu="menu"
    class="p3-cartao"
    :class="classes"
    :aria-current="selecionado ? 'true' : undefined"
    @mouseenter="emit('foco', true)"
    @mouseleave="sair"
    @focusin="emit('foco', true)"
    @focusout="sair"
  >
    <div class="flex items-start gap-3">
      <span
        v-if="temTemperatura"
        class="p3-conta"
        role="img"
        :title="info.rotulo"
        :aria-label="info.rotulo"
      >
        <span :class="info.icone" class="text-lg" aria-hidden="true" />
      </span>
      <div class="min-w-0 flex-1 flex flex-col gap-1.5">
        <h3 class="p3-cartao-nome m-0">{{ row.name }}</h3>
        <span
          class="p3-pilula self-start"
          :class="daEquipe ? 'p3-gente' : 'p3-ia'"
          :title="daEquipe ? 'Precisa de uma pessoa' : 'A IA dá conta'"
        >
          <span
            :class="daEquipe ? 'i-lucide-user-round' : 'i-lucide-bot'"
            aria-hidden="true"
          />
          {{ estagio }}
        </span>
        <slot name="selo" />
        <p class="p3-cartao-meta">{{ meta }}</p>
      </div>
    </div>

    <div class="p3a-acoes flex flex-wrap items-center gap-2 mt-auto">
      <button
        type="button"
        class="p3-botao p3-botao-principal"
        :title="rotuloPrincipal"
        :aria-label="rotuloPrincipal"
        :disabled="ocupado"
        @click="emit('responder', $event)"
      >
        <span class="i-lucide-message-circle text-base" aria-hidden="true" />
      </button>
      <button
        type="button"
        class="p3-botao"
        title="Abrir a conversa"
        aria-label="Abrir a conversa"
        @click="emit('abrir')"
      >
        <span class="i-lucide-external-link text-base" aria-hidden="true" />
      </button>
      <button
        v-if="podeMarcar"
        type="button"
        class="p3-botao"
        title="Marcar visto"
        aria-label="Marcar visto"
        :disabled="ocupado"
        @click="emit('visto', $event)"
      >
        <span class="i-lucide-check text-base" aria-hidden="true" />
      </button>
      <button
        v-if="temMais"
        type="button"
        class="p3a-mais ml-auto"
        :aria-label="mais ? 'ver menos' : 'ver mais'"
        :title="mais ? 'ver menos' : 'ver mais'"
        :aria-expanded="mais"
        :aria-controls="`p3-mais-${row.conversation_id}`"
        @click="alternarMais"
      >
        <span
          class="i-lucide-chevron-down p3a-seta"
          :class="mais ? 'p3a-seta-aberta' : ''"
          aria-hidden="true"
        />
        <span class="p3a-mais-txt">{{ mais ? 'ver menos' : 'ver mais' }}</span>
      </button>
    </div>

    <div
      v-if="temMais"
      v-show="mais"
      :id="`p3-mais-${row.conversation_id}`"
      class="p3a-detalhe"
    >
      <p v-if="row.temperatura_motivo" class="p3a-motivo">
        <span :class="info.icone" aria-hidden="true" />
        {{ info.rotulo }}: {{ row.temperatura_motivo }}
      </p>
      <p v-if="row.resumo">{{ row.resumo }}</p>
    </div>
  </article>
</template>

<style scoped>
/* retorno de 01/12 (print do card sozinho: o "ver mais" saía da borda): o
   card mede a própria largura; estreito, o "ver mais" vira só a seta e a
   linha de botões pode quebrar, nunca vaza */
.p3-cartao {
  container-type: inline-size;
}
@container (max-width: 250px) {
  .p3a-mais-txt {
    display: none;
  }
  .p3a-mais {
    padding: 6px;
  }
}
/* ✨ item 439: o card escolhido (a conversa aberta ao lado) */
.p3a-escolhido {
  outline: 2px solid var(--p3-azul);
  outline-offset: 2px;
}
.p3a-mais {
  white-space: nowrap;
  display: inline-flex;
  align-items: center;
  gap: 4px;
  padding: 2px 0;
  font-size: 0.74rem;
  font-weight: 700;
  color: var(--p3-tinta-2);
  cursor: pointer;
}
.p3a-mais:hover {
  color: var(--p3-tinta);
}
.p3a-seta {
  transition: transform 0.15s ease;
}
.p3a-seta-aberta {
  transform: rotate(180deg);
}
.p3a-detalhe {
  display: flex;
  flex-direction: column;
  gap: 6px;
  font-size: 0.8rem;
  line-height: 1.45;
  color: var(--p3-tinta-2);
  overflow-wrap: anywhere;
}
.p3a-motivo {
  display: flex;
  align-items: flex-start;
  gap: 6px;
  font-weight: 600;
  color: var(--p3-t-letra);
}
@media (prefers-reduced-motion: reduce) {
  .p3a-seta {
    transition: none;
  }
}
</style>
