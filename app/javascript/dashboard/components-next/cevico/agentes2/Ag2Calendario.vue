<script setup>
// 🎧 item 455 — MÊS · SEMANA · DIA (ele, sobre a tela da LIFE: "o da semana,
// o do mês e tal, isso aqui tudo eu acho que ficou muito bom. A gente pode
// só deixar cada vez mais organizado"). Mesma ideia da LIFE no vidro do
// Painel 3:
//   Mês    = calendário de seg a dom; cada dia mostra quantas mensagens e
//            das quantas às quantas; dia útil sem nada fica vermelho; tocar
//            abre o Dia.
//   Semana = mapa dia da semana × hora (a área clara é o horário comercial)
//            + quanto o paciente espera pela hora em que escreveu.
//   Dia    = barras por hora, entrada no sistema, blocos de trabalho, maior
//            intervalo e os pacientes com quem conversou (etapa e se andou).
import { ref, computed } from 'vue';
import { useRoute } from 'vue-router';
import AqSecao from 'dashboard/components-next/cevico/aquisicao/AqSecao.vue';
import {
  SEMANA,
  calendario,
  corEtapa,
  diaDaSemana,
  diaEscolhido,
  diaVizinho,
  estadoDia,
  faixaHoras,
  intensidade,
  linhasSemana,
  minutos,
  noComercial,
  rotuloDia,
} from 'dashboard/helper/cevicoAgentes2';

const props = defineProps({
  pessoa: { type: Object, required: true },
  abre: { type: Number, default: 8 },
  fecha: { type: Number, default: 17 },
});

const route = useRoute();
const linkConversa = id =>
  `/app/accounts/${route.params.accountId}/conversations/${id}`;

const VISOES = [
  { k: 'mes', rot: 'Mês', icone: 'i-lucide-calendar-days' },
  { k: 'semana', rot: 'Semana', icone: 'i-lucide-grid-3x3' },
  { k: 'dia', rot: 'Dia', icone: 'i-lucide-sun' },
];
const visao = ref('mes');
const chaveDia = ref('');

// ── mês ──
const semanas = computed(() => calendario(props.pessoa));
const maxDia = computed(() =>
  Math.max(1, ...(props.pessoa.days_detail || []).map(d => d.msgs))
);
const estiloDia = d => {
  const i = intensidade(d?.msgs, maxDia.value);
  return d?.msgs ? { '--ag2-i': i.toFixed(2) } : null;
};
const forte = d => intensidade(d?.msgs, maxDia.value) > 0.62;
const abrirDia = d => {
  chaveDia.value = d.day;
  visao.value = 'dia';
};

// ── semana ──
const horas = computed(() => faixaHoras(props.pessoa.heat));
const linhas = computed(() => linhasSemana(props.pessoa));
const maxHeat = computed(() =>
  Math.max(1, ...(props.pessoa.heat || []).flat())
);
const celula = (w, h) => props.pessoa.heat?.[w]?.[h] || 0;
const estiloCelula = v =>
  v ? { '--ag2-i': intensidade(v, maxHeat.value).toFixed(2) } : null;
const esperaPorHora = computed(() => props.pessoa.reply?.by_hour || []);

// ── dia ──
const dia = computed(() => diaEscolhido(props.pessoa, chaveDia.value));
const VISTA_DIA = 8;
const todasDoDia = ref(false);
const conversasDia = computed(() => {
  const lista = dia.value?.conversas || [];
  return todasDoDia.value ? lista : lista.slice(0, VISTA_DIA);
});
const andar = passo => {
  const v = diaVizinho(props.pessoa, dia.value?.day, passo);
  if (v) chaveDia.value = v.day;
};
const horasDia = computed(() =>
  faixaHoras(dia.value ? [dia.value.by_hour] : [])
);
const maxHoraDia = computed(() => Math.max(1, ...(dia.value?.by_hour || [0])));
const altura = h =>
  `${Math.round(((dia.value?.by_hour?.[h] || 0) * 100) / maxHoraDia.value)}%`;
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <AqSecao
    id="ag2-agenda"
    titulo="Mês, semana e dia"
    subtitulo="Quando ela escreve, dia a dia e hora a hora"
    icone="i-lucide-calendar-range"
  >
    <section class="p3-vidro p3-vidro-pad flex flex-col gap-5">
      <div class="p3-seg self-start" role="group" aria-label="Visão">
        <button
          v-for="v in VISOES"
          :key="v.k"
          type="button"
          class="p3-seg-item"
          :aria-pressed="visao === v.k ? 'true' : 'false'"
          @click="visao = v.k"
        >
          <span :class="v.icone" aria-hidden="true" />
          {{ v.rot }}
        </button>
      </div>

      <!-- MÊS -->
      <div v-if="visao === 'mes'" class="flex flex-col gap-3">
        <p class="ag2-meta m-0">
          Cada dia: mensagens escritas e das quantas às quantas. Toque no dia
          para abrir.
        </p>
        <div class="ag2-cal">
          <span v-for="w in SEMANA" :key="w.wday" class="ag2-cal-sem">
            {{ w.rotulo }}
          </span>
          <template v-for="(semana, si) in semanas" :key="si">
            <button
              v-for="(d, di) in semana"
              :key="`${si}-${di}`"
              type="button"
              class="ag2-dia"
              :class="[
                `ag2-dia-${estadoDia(d)}`,
                { 'ag2-dia-forte': forte(d) },
              ]"
              :style="estiloDia(d)"
              :disabled="!d"
              :aria-label="d ? `${rotuloDia(d.day)}: ${d.msgs} mensagens` : ''"
              @click="d && abrirDia(d)"
            >
              <template v-if="d">
                <small>{{ d.day.slice(8) }}</small>
                <b>{{ d.msgs || '' }}</b>
                <small v-if="d.msgs" class="ag2-dia-horas">
                  {{ d.first }}–{{ d.last }}
                </small>
                <small v-else-if="d.today">hoje</small>
                <small v-else-if="!d.business">sem expediente</small>
                <small v-else>nenhuma mensagem</small>
              </template>
            </button>
          </template>
        </div>
      </div>

      <!-- SEMANA -->
      <div v-else-if="visao === 'semana'" class="flex flex-col gap-4">
        <p class="ag2-meta m-0">
          Mensagens por dia da semana e hora, somando o período. A área clara é
          o horário comercial.
        </p>
        <div class="ag2-mapa-rola">
          <table class="ag2-mapa">
            <thead>
              <tr>
                <th />
                <th v-for="h in horas" :key="h">{{ h }}h</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="w in linhas" :key="w.wday">
                <th>{{ w.rotulo }}</th>
                <td
                  v-for="h in horas"
                  :key="h"
                  :class="{
                    'ag2-comercial': noComercial(w.wday, h, abre, fecha),
                    'ag2-tem': celula(w.wday, h),
                    'ag2-forte': intensidade(celula(w.wday, h), maxHeat) > 0.62,
                  }"
                  :style="estiloCelula(celula(w.wday, h))"
                  :title="`${w.rotulo} ${h}h: ${celula(w.wday, h)} mensagens`"
                >
                  {{ celula(w.wday, h) || '' }}
                </td>
              </tr>
            </tbody>
          </table>
        </div>
        <template v-if="esperaPorHora.length">
          <h3 class="ag2-caixa-h !m-0">
            Quanto o paciente espera, pela hora em que escreveu
            <small>· contando só o horário comercial</small>
          </h3>
          <ul class="ag2-fichas">
            <li
              v-for="x in esperaPorHora"
              :key="x.hour"
              class="ag2-ficha"
              :class="{ 'ag2-ficha-ruim': x.mediana_min > 60 }"
              :title="`${x.n} respostas`"
            >
              {{ x.hour }}h
              <b>{{ minutos(x.mediana_min) }}</b>
            </li>
          </ul>
        </template>
      </div>

      <!-- DIA -->
      <div v-else-if="dia" class="flex flex-col gap-4">
        <div class="ag2-dia-cab">
          <button
            type="button"
            class="p3-botao"
            title="Dia anterior"
            @click="andar(-1)"
          >
            <span class="i-lucide-chevron-left" aria-hidden="true" />
          </button>
          <h4>{{ rotuloDia(dia.day) }}</h4>
          <button
            type="button"
            class="p3-botao"
            title="Dia seguinte"
            @click="andar(1)"
          >
            <span class="i-lucide-chevron-right" aria-hidden="true" />
          </button>
          <span class="ag2-meta">
            <template v-if="dia.entrou">entrou {{ dia.entrou }} · </template>
            <template v-if="dia.msgs">
              {{ dia.msgs }} mensagens · das {{ dia.first }} às {{ dia.last }} ·
              {{ minutos(dia.active_min) }} em atividade
            </template>
            <template v-else>
              {{ dia.business ? 'nenhuma mensagem' : 'sem expediente' }}
            </template>
          </span>
        </div>

        <div
          class="ag2-barras"
          role="img"
          :aria-label="`Mensagens por hora em ${rotuloDia(dia.day)}`"
        >
          <span
            v-for="h in horasDia"
            :key="h"
            class="ag2-barra"
            :class="{
              'ag2-barra-fora': !noComercial(
                diaDaSemana(dia.day),
                h,
                abre,
                fecha
              ),
            }"
            :title="`${h}h: ${dia.by_hour[h]} mensagens`"
          >
            <b>{{ dia.by_hour[h] || '' }}</b>
            <i :style="{ height: altura(h) }" />
            <small>{{ h }}h</small>
          </span>
        </div>

        <div class="ag2-dois">
          <section class="flex flex-col gap-2">
            <h3 class="ag2-caixa-h !m-0">
              Com quem conversou <small>· {{ dia.conversas.length }}</small>
            </h3>
            <ul class="ag2-lista">
              <li v-for="c in conversasDia" :key="c.display_id">
                <span class="ag2-meta tabular-nums">{{ c.first }}</span>
                <a :href="linkConversa(c.display_id)" class="ag2-link">
                  {{ c.name || `#${c.display_id}` }}
                </a>
                <span
                  class="ag2-etapa"
                  :style="{ '--ag2-etapa': corEtapa(c.stage?.key) }"
                >
                  {{ c.stage?.label }}
                </span>
                <span class="ag2-meta">{{ c.msgs }} msg</span>
                <span v-if="c.moved" class="ag2-selo">
                  <span class="i-lucide-trending-up" aria-hidden="true" />
                  andou
                </span>
              </li>
              <li v-if="!dia.conversas.length">Nenhuma conversa neste dia.</li>
            </ul>
            <button
              v-if="dia.conversas.length > VISTA_DIA"
              type="button"
              class="p3-botao self-start"
              :aria-expanded="todasDoDia"
              @click="todasDoDia = !todasDoDia"
            >
              <span
                :class="
                  todasDoDia ? 'i-lucide-chevron-up' : 'i-lucide-chevron-down'
                "
                aria-hidden="true"
              />
              {{
                todasDoDia ? 'Ver menos' : `Ver todas (${dia.conversas.length})`
              }}
            </button>
          </section>
          <section class="flex flex-col gap-4">
            <div class="flex flex-col gap-2">
              <h3 class="ag2-caixa-h !m-0">
                Blocos de trabalho
                <small>· mensagens com até 30 min entre uma e outra</small>
              </h3>
              <ul class="ag2-lista ag2-intervalos">
                <li v-for="(s, si) in dia.sessions" :key="si">
                  <span class="tabular-nums">{{ s.from }}–{{ s.to }}</span>
                  <span class="tabular-nums">{{ s.n }} msg</span>
                  <b>{{ minutos(s.minutes) }}</b>
                </li>
                <li v-if="!dia.sessions.length">—</li>
              </ul>
            </div>
            <div class="flex flex-col gap-2">
              <h3 class="ag2-caixa-h !m-0">Maior intervalo no horário</h3>
              <ul class="ag2-lista ag2-intervalos">
                <li v-if="dia.max_gap">
                  <span class="tabular-nums">
                    {{ dia.max_gap.from }}–{{ dia.max_gap.to }}
                  </span>
                  <b class="ag2-ruim">{{ minutos(dia.max_gap.minutes) }}</b>
                </li>
                <li v-else>Sem intervalo no horário comercial.</li>
              </ul>
            </div>
          </section>
        </div>
      </div>
    </section>
  </AqSecao>
</template>
