<script setup>
// 🎧 item 455 — A EQUIPE LADO A LADO. Um cartão por pessoa (tocar escolhe
// quem aparece embaixo): o anel das respostas em até 30 min, três fatos e as
// pílulas do que pede atenção (dias úteis sem mensagem, resposta lenta,
// paciente esperando mais de 4 h). Embaixo, a linha das mensagens por dia
// com fichas para escolher a pessoa (ou a equipe toda).
import { ref, computed } from 'vue';
import AqSecao from 'dashboard/components-next/cevico/aquisicao/AqSecao.vue';
import CompareLine from 'dashboard/components-next/cevico/CompareLine.vue';
import P3Anel from 'dashboard/components-next/cevico/painel3/P3Anel.vue';
import {
  alertasPessoa,
  minutos,
  pct,
  seriePorDia,
} from 'dashboard/helper/cevicoAgentes2';

const props = defineProps({
  pessoas: { type: Array, default: () => [] },
  escolhida: { type: Object, default: null },
  dados: { type: Object, default: null },
  admins: { type: Boolean, default: false },
});
const emit = defineEmits(['escolher', 'admins']);

const n = v => Number(v || 0).toLocaleString('pt-BR');
const iniciais = nome =>
  String(nome || '?')
    .split(/[\s,]+/)
    .filter(Boolean)
    .slice(0, 2)
    .map(p => p[0])
    .join('')
    .toUpperCase();

const cartoes = computed(() =>
  props.pessoas.map(p => ({
    p,
    ate30: pct(p.reply?.ate_30_min, p.reply?.n),
    alertas: alertasPessoa(p),
  }))
);

// a linha: equipe toda ou uma pessoa
const linhaDe = ref('equipe');
const serie = computed(() => {
  if (linhaDe.value !== 'equipe') {
    const p = props.pessoas.find(x => String(x.id) === linhaDe.value);
    if (p) return seriePorDia(p);
  }
  const base = seriePorDia(props.pessoas[0]);
  return {
    ...base,
    valores: base.rotulos.map((_, i) =>
      props.pessoas.reduce((s, p) => s + (p.days_detail?.[i]?.msgs || 0), 0)
    ),
  };
});
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <AqSecao
    id="ag2-equipe"
    titulo="A equipe lado a lado"
    subtitulo="Toque numa pessoa para ver tudo dela embaixo"
    icone="i-lucide-users"
  >
    <template #acoes>
      <div class="p3-seg" role="group" aria-label="Quem entra na conta">
        <button
          type="button"
          class="p3-seg-item"
          :aria-pressed="!admins ? 'true' : 'false'"
          @click="emit('admins', false)"
        >
          Só a equipe
        </button>
        <button
          type="button"
          class="p3-seg-item"
          :aria-pressed="admins ? 'true' : 'false'"
          title="Inclui os administradores (Guilherme, Dr. Henrique)"
          @click="emit('admins', true)"
        >
          Com administradores
        </button>
      </div>
    </template>
    <div class="flex flex-col gap-6">
      <div class="ag2-pessoas" role="group" aria-label="Escolher a pessoa">
        <button
          v-for="c in cartoes"
          :key="c.p.id"
          type="button"
          class="ag2-pessoa"
          :aria-pressed="
            escolhida && escolhida.id === c.p.id ? 'true' : 'false'
          "
          @click="emit('escolher', c.p)"
        >
          <span class="ag2-pessoa-topo">
            <span
              class="ag2-avatar"
              :class="{ 'ag2-avatar-celular': c.p.phone }"
              aria-hidden="true"
            >
              <span v-if="c.p.phone" class="i-lucide-smartphone" />
              <template v-else>{{ iniciais(c.p.name) }}</template>
            </span>
            <span class="flex flex-col min-w-0">
              <span class="ag2-nome">{{ c.p.name }}</span>
              <span class="ag2-meta">
                {{ n(c.p.messages) }} mensagens · {{ n(c.p.in_hours) }} no
                horário
              </span>
            </span>
          </span>
          <span class="ag2-pessoa-meio">
            <P3Anel
              :pct="c.ate30"
              :tamanho="76"
              :espessura="9"
              sub="até 30 min"
              vazio="—"
              decorativo
            />
            <span class="ag2-fatos">
              <span class="ag2-fato">
                <span>Paciente espera</span>
                <b :class="{ 'ag2-ruim': (c.p.reply?.mediana_min ?? 0) > 30 }">
                  {{ minutos(c.p.reply?.mediana_min) }}
                </b>
              </span>
              <span class="ag2-fato">
                <span>Dias sem mensagem</span>
                <b :class="{ 'ag2-ruim': c.p.days_absent }">
                  {{ c.p.days_absent || 0 }} de {{ c.p.days || 0 }}
                </b>
              </span>
              <span class="ag2-fato">
                <span>Andaram no funil</span>
                <b>{{ n(c.p.moved_count) }}</b>
              </span>
            </span>
          </span>
          <span class="ag2-alertas">
            <span v-for="a in c.alertas" :key="a.chave" class="ag2-alerta">
              <span class="i-lucide-triangle-alert" aria-hidden="true" />
              {{ a.texto }}
            </span>
            <span v-if="!c.alertas.length" class="ag2-alerta ag2-alerta-ok">
              <span class="i-lucide-check" aria-hidden="true" />
              nada fora do ritmo
            </span>
          </span>
        </button>
      </div>

      <section class="p3-vidro p3-vidro-pad flex flex-col gap-4">
        <div class="flex flex-wrap items-center justify-between gap-3">
          <h3 class="ag2-caixa-h !m-0">Mensagens escritas por dia</h3>
          <div class="p3-seg" role="group" aria-label="De quem é a linha">
            <button
              type="button"
              class="p3-seg-item"
              :aria-pressed="linhaDe === 'equipe' ? 'true' : 'false'"
              @click="linhaDe = 'equipe'"
            >
              Equipe toda
            </button>
            <button
              v-for="p in pessoas"
              :key="p.id"
              type="button"
              class="p3-seg-item"
              :aria-pressed="linhaDe === String(p.id) ? 'true' : 'false'"
              @click="linhaDe = String(p.id)"
            >
              {{ String(p.name).split(/[\s,]+/)[0] }}
            </button>
          </div>
        </div>
        <CompareLine
          :values="serie.valores"
          :labels="serie.rotulos"
          :weekends="serie.fimDeSemana"
          :height="220"
          :legend="false"
          base-note=""
          current-label="mensagens"
          unit="mensagens"
          color="#2563eb"
        />
      </section>
    </div>
  </AqSecao>
</template>
