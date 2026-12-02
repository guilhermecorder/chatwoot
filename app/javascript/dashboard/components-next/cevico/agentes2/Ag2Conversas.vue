<script setup>
// 🎧 item 455 — COM QUEM CONVERSA E QUEM ANDOU NO FUNIL (ele: "isso aqui é
// super valioso para nós… os que andaram no funil, coloca a sanfona").
// Dois donuts (em que coluna estava o paciente quando ela respondeu; com
// quem ela fala primeiro no dia) e o cartão de quem andou: o número, o anel
// da taxa, a ficha "Agendou" e a lista recolhida (6 à vista, "ver todos").
import { ref, computed } from 'vue';
import { useRoute } from 'vue-router';
import AqSecao from 'dashboard/components-next/cevico/aquisicao/AqSecao.vue';
import P3Donut from 'dashboard/components-next/cevico/painel3/P3Donut.vue';
import P3Anel from 'dashboard/components-next/cevico/painel3/P3Anel.vue';
import {
  corEtapa,
  fatias,
  movimentos,
  pct,
} from 'dashboard/helper/cevicoAgentes2';

const props = defineProps({
  pessoa: { type: Object, required: true },
});

const route = useRoute();
const linkConversa = id =>
  `/app/accounts/${route.params.accountId}/conversations/${id}`;

const n = v => Number(v || 0).toLocaleString('pt-BR');
const filtro = ref('todos');
const todos = ref(false);
const VISTA = 8;
const lista = computed(() => movimentos(props.pessoa, filtro.value));
const mostrados = computed(() =>
  todos.value ? lista.value : lista.value.slice(0, VISTA)
);
const taxa = computed(() =>
  pct(props.pessoa.moved_count, props.pessoa.conversations)
);
const quando = iso =>
  new Date(iso).toLocaleString('pt-BR', {
    day: '2-digit',
    month: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
  });
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <AqSecao
    id="ag2-conversas"
    titulo="Com quem conversa"
    subtitulo="Em que etapa estava o paciente e quem andou depois"
    icone="i-lucide-messages-square"
  >
    <div class="ag2-tres">
      <section class="p3-vidro p3-vidro-pad">
        <h3 class="ag2-caixa-h">Etapa de quem ela respondeu</h3>
        <P3Donut
          :slices="fatias(pessoa.stage_mix)"
          :size="150"
          :thickness="18"
          unit="pacientes"
        />
      </section>
      <section class="p3-vidro p3-vidro-pad">
        <h3 class="ag2-caixa-h">Com quem fala primeiro no dia</h3>
        <P3Donut
          :slices="fatias(pessoa.firsts)"
          :size="150"
          :thickness="18"
          unit="dias"
        />
      </section>
      <section class="p3-vidro p3-vidro-pad flex flex-col gap-4">
        <h3 class="ag2-caixa-h !m-0">
          Andaram no funil <small>· até 48 h depois da resposta</small>
        </h3>
        <div class="ag2-andou-topo">
          <P3Anel
            :pct="taxa"
            :tamanho="84"
            :espessura="10"
            tom="verde"
            vazio="—"
            descricao="dos pacientes respondidos andaram"
          />
          <div class="flex flex-col gap-1">
            <span class="ag2-andou-num">{{ n(pessoa.moved_count) }}</span>
            <span class="ag2-meta">
              de {{ n(pessoa.conversations) }} pacientes respondidos
            </span>
            <span class="ag2-meta">
              <b class="text-[#15803d] dark:text-[#4ade80]">{{
                n(pessoa.booked_count)
              }}</b>
              agendaram consulta
            </span>
            <span v-if="pessoa.surgery_count" class="ag2-meta">
              <b class="text-[#15803d] dark:text-[#4ade80]">{{
                n(pessoa.surgery_count)
              }}</b>
              marcaram cirurgia
            </span>
          </div>
        </div>
        <div class="p3-seg self-start" role="group" aria-label="Filtrar">
          <button
            type="button"
            class="p3-seg-item"
            :aria-pressed="filtro === 'todos' ? 'true' : 'false'"
            @click="filtro = 'todos'"
          >
            Todos
          </button>
          <button
            type="button"
            class="p3-seg-item"
            :aria-pressed="filtro === 'agendou' ? 'true' : 'false'"
            @click="filtro = 'agendou'"
          >
            <span class="i-lucide-calendar-check" aria-hidden="true" />
            Agendou
          </button>
          <button
            v-if="pessoa.surgery_count"
            type="button"
            class="p3-seg-item"
            :aria-pressed="filtro === 'cirurgia' ? 'true' : 'false'"
            @click="filtro = 'cirurgia'"
          >
            <span class="i-lucide-scissors" aria-hidden="true" />
            Cirurgia
          </button>
        </div>
      </section>
    </div>
    <section class="p3-vidro p3-vidro-pad mt-4 flex flex-col gap-3">
      <h3 class="ag2-caixa-h !m-0">
        Quem andou
        <small v-if="filtro === 'todos' && pessoa.moved_count > lista.length">
          · os {{ lista.length }} mais recentes de {{ n(pessoa.moved_count) }}
        </small>
        <small v-else>
          · {{ lista.length }}
          {{ lista.length === 1 ? 'paciente' : 'pacientes' }}
        </small>
      </h3>
      <ul class="ag2-movs">
        <li
          v-for="m in mostrados"
          :key="`${m.display_id}-${m.moved.at}`"
          class="ag2-mov"
        >
          <a :href="linkConversa(m.display_id)" class="ag2-link">
            {{ m.name || `#${m.display_id}` }}
          </a>
          <span
            class="ag2-etapa"
            :style="{ '--ag2-etapa': corEtapa(m.moved.from_key) }"
          >
            {{ m.moved.from }}
          </span>
          <b
            class="ag2-etapa ag2-etapa-para"
            :style="{ '--ag2-etapa': corEtapa(m.moved.to_key) }"
          >
            <span
              class="i-lucide-arrow-down-right text-xs"
              aria-hidden="true"
            />
            {{ m.moved.to }}
          </b>
          <span class="ag2-meta">{{ quando(m.moved.at) }}</span>
        </li>
      </ul>
      <p v-if="!lista.length" class="ag2-meta m-0">
        {{
          filtro === 'todos'
            ? 'Nenhum cartão andou depois das respostas.'
            : 'Ninguém neste filtro até 48 h depois das respostas.'
        }}
      </p>
      <button
        v-if="lista.length > VISTA"
        type="button"
        class="p3-botao self-start"
        :aria-expanded="todos"
        @click="todos = !todos"
      >
        <span
          :class="todos ? 'i-lucide-chevron-up' : 'i-lucide-chevron-down'"
          aria-hidden="true"
        />
        {{ todos ? 'Ver menos' : `Ver todos (${lista.length})` }}
      </button>
    </section>
  </AqSecao>
</template>
