<script setup>
// 🎧 item 455 — TUDO DA PESSOA ESCOLHIDA, em sanfonas (ele: "coloca a
// sanfona em alguns lugares para a gente conseguir organizar melhor").
// Os 10 números que na LIFE ficavam numa fileira só ("horizontalização…
// polui") viram três cartões: Resposta ao paciente · Presença · Intervalos.
// Depois: o ritmo (linha por dia + barras por hora), com quem conversa e
// quem andou no funil, o que ela fez no sistema, mês/semana/dia e os maiores
// intervalos.
import { computed } from 'vue';
import AqSecao from 'dashboard/components-next/cevico/aquisicao/AqSecao.vue';
import CompareLine from 'dashboard/components-next/cevico/CompareLine.vue';
import MiniBars from 'dashboard/components-next/cevico/MiniBars.vue';
import P3Anel from 'dashboard/components-next/cevico/painel3/P3Anel.vue';
import Ag2Conversas from './Ag2Conversas.vue';
import Ag2Calendario from './Ag2Calendario.vue';
import {
  alertasPessoa,
  minutos,
  pct,
  resumoPessoa,
  rotuloDia,
  seriePorDia,
} from 'dashboard/helper/cevicoAgentes2';

const props = defineProps({
  pessoa: { type: Object, required: true },
  dados: { type: Object, default: null },
});

const n = v => Number(v || 0).toLocaleString('pt-BR');
const abre = computed(() => props.dados?.open_hour ?? 8);
const fecha = computed(() => props.dados?.close_hour ?? 17);
const p = computed(() => props.pessoa);
const r = computed(() => resumoPessoa(p.value, abre.value, fecha.value));
const ate30 = computed(() => pct(p.value.reply?.ate_30_min, p.value.reply?.n));
const alertas = computed(() => alertasPessoa(p.value));
const primeiroNome = computed(() => String(p.value.name).split(/[\s,]+/)[0]);

const RESPOSTA = computed(() => [
  {
    k: 'med',
    rot: 'Espera típica',
    num: minutos(p.value.reply?.mediana_min),
    sub: 'mediana',
    ruim: (p.value.reply?.mediana_min ?? 0) > 30,
  },
  {
    k: 'acima',
    rot: 'Mais de 4 h',
    num: n(p.value.reply?.acima_4h),
    sub: `de ${n(p.value.reply?.n)}`,
    ruim: (p.value.reply?.acima_4h || 0) > 0,
  },
]);
const PRESENCA = computed(() => [
  {
    k: 'entra',
    rot: 'Entra no sistema',
    num: p.value.login_median || '—',
    sub: p.value.login_median ? 'típico' : 'registra a partir de hoje',
  },
  {
    k: 'resp',
    rot: '1ª resposta',
    num: p.value.first_reply_median || '—',
    sub: 'típico',
  },
  {
    k: 'ini',
    rot: 'Começa e termina',
    num: r.value.comeca ? `${r.value.comeca}–${r.value.termina}` : '—',
    sub: 'típico',
  },
  {
    k: 'ativo',
    rot: 'Em atividade',
    num: minutos(r.value.porDia),
    sub: 'por dia trabalhado',
  },
]);
const INTERVALOS = computed(() => [
  {
    k: 'med',
    rot: 'Maior intervalo',
    num: minutos(p.value.avg_max_gap),
    sub: 'média, no horário',
    ruim: (p.value.avg_max_gap ?? 0) > 120,
  },
  {
    k: '24',
    rot: 'Maior (24 h)',
    num: minutos(p.value.avg_max_gap_24h),
    sub: 'média, o dia todo',
  },
  {
    k: 'aus',
    rot: 'Dias sem nada',
    num: `${p.value.days_absent || 0} de ${p.value.days || 0}`,
    sub: 'dias úteis',
    ruim: (p.value.days_absent || 0) > 0,
  },
]);

const porDia = computed(() => seriePorDia(p.value));
const HORAS = Array.from({ length: 18 }, (_, i) => 6 + i);
const porHora = computed(() => ({
  valores: HORAS.map(h => r.value.porHora[h] || 0),
  rotulos: HORAS.map(h => `${h}h`),
}));

const ex = computed(() => p.value.extras || null);
const SISTEMA = computed(() => {
  const e = ex.value || {};
  return [
    {
      k: 'cons',
      icone: 'i-lucide-calendar-check',
      rot: 'Consultas que agendou',
      num: n(e.appointments_created),
    },
    {
      k: 'cir',
      icone: 'i-lucide-scissors',
      rot: 'Cirurgias que agendou',
      num: n(e.surgeries_created),
    },
    {
      k: 'radar',
      icone: 'i-lucide-radar',
      rot: 'Avisos do Radar',
      num: n(e.radar_responded),
      sub:
        e.radar_avg_response_min !== null &&
        e.radar_avg_response_min !== undefined
          ? `respondidos em ${minutos(e.radar_avg_response_min)}`
          : 'respondidos',
    },
    {
      k: 'lig',
      icone: 'i-lucide-phone',
      rot: 'Ligações atendidas',
      num: n(e.calls_answered),
      sub: e.calls_talk_minutes
        ? `${minutos(e.calls_talk_minutes)} falando`
        : '',
    },
    {
      k: 'atr',
      icone: 'i-lucide-inbox',
      rot: 'Conversas atribuídas',
      num: n(e.conversations_assigned),
    },
    {
      k: 'res',
      icone: 'i-lucide-circle-check',
      rot: 'Conversas resolvidas',
      num: n(e.conversations_resolved),
    },
  ];
});
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <div class="flex flex-col">
    <section class="p3-vidro p3-vidro-pad p3-secao ag2-faixa">
      <span class="ag2-avatar" aria-hidden="true">
        <span v-if="p.phone" class="i-lucide-smartphone" />
        <template v-else>{{ primeiroNome.slice(0, 1).toUpperCase() }}</template>
      </span>
      <h2 class="ag2-faixa-nome">{{ p.name }}</h2>
      <span class="ag2-meta">
        {{ n(p.messages) }} mensagens escritas · {{ n(p.in_hours) }} no horário
        · {{ n(p.conversations) }} pacientes
      </span>
      <span class="ag2-alertas">
        <span v-for="a in alertas" :key="a.chave" class="ag2-alerta">
          <span class="i-lucide-triangle-alert" aria-hidden="true" />
          {{ a.texto }}
        </span>
      </span>
    </section>

    <!-- 1 · rotina: três cartões -->
    <AqSecao
      id="ag2-rotina"
      class="p3-secao"
      titulo="Rotina no horário"
      :subtitulo="`Como ${primeiroNome} responde, quando aparece e quanto some`"
      icone="i-lucide-clock-3"
    >
      <div class="flex flex-col gap-4">
        <div class="ag2-grupos">
          <section class="p3-vidro p3-vidro-pad ag2-grupo">
            <h3 class="ag2-grupo-h">
              <span><span class="i-lucide-timer" aria-hidden="true" /></span>
              Resposta ao paciente
            </h3>
            <div class="ag2-anel-linha">
              <P3Anel
                :pct="ate30"
                :tamanho="104"
                :espessura="11"
                rotulo="em até 30 min"
                vazio="—"
              />
              <ul class="p3-quads">
                <li
                  v-for="q in RESPOSTA"
                  :key="q.k"
                  class="p3-quad"
                  :class="{ 'ag2-quad-ruim': q.ruim }"
                >
                  <span class="p3-quad-rot">{{ q.rot }}</span>
                  <span class="p3-quad-num">{{ q.num }}</span>
                  <span class="p3-quad-sub">{{ q.sub }}</span>
                </li>
              </ul>
            </div>
          </section>
          <section class="p3-vidro p3-vidro-pad ag2-grupo">
            <h3 class="ag2-grupo-h">
              <span><span class="i-lucide-log-in" aria-hidden="true" /></span>
              Presença
            </h3>
            <ul class="p3-quads">
              <li v-for="q in PRESENCA" :key="q.k" class="p3-quad">
                <span class="p3-quad-rot">{{ q.rot }}</span>
                <span class="p3-quad-num">{{ q.num }}</span>
                <span class="p3-quad-sub">{{ q.sub }}</span>
              </li>
            </ul>
          </section>
          <section class="p3-vidro p3-vidro-pad ag2-grupo">
            <h3 class="ag2-grupo-h">
              <span
                ><span class="i-lucide-hourglass" aria-hidden="true"
              /></span>
              Intervalos
            </h3>
            <ul class="p3-quads">
              <li
                v-for="q in INTERVALOS"
                :key="q.k"
                class="p3-quad"
                :class="{ 'ag2-quad-ruim': q.ruim }"
              >
                <span class="p3-quad-rot">{{ q.rot }}</span>
                <span class="p3-quad-num">{{ q.num }}</span>
                <span class="p3-quad-sub">{{ q.sub }}</span>
              </li>
            </ul>
          </section>
        </div>

        <section class="p3-vidro p3-vidro-pad ag2-horas">
          <div class="flex flex-col gap-2">
            <h3 class="ag2-caixa-h !m-0">
              Horas em que mais responde <small>· o dia todo</small>
            </h3>
            <ul class="ag2-fichas">
              <li v-for="x in r.mais" :key="x.h" class="ag2-ficha">
                {{ x.h }}h
                <b>{{ x.n }}</b>
              </li>
              <li v-if="!r.mais.length" class="ag2-meta">—</li>
            </ul>
          </div>
          <div class="flex flex-col gap-2">
            <h3 class="ag2-caixa-h !m-0">
              Horas em que menos responde <small>· no horário comercial</small>
            </h3>
            <ul class="ag2-fichas">
              <li
                v-for="x in r.menos"
                :key="x.h"
                class="ag2-ficha ag2-ficha-ruim"
              >
                {{ x.h }}h
                <b>{{ x.n }}</b>
              </li>
            </ul>
          </div>
        </section>
      </div>
    </AqSecao>

    <!-- 2 · ritmo: linha por dia e barras por hora -->
    <AqSecao
      id="ag2-ritmo"
      class="p3-secao"
      titulo="Ritmo do período"
      subtitulo="Mensagens por dia e por hora do dia"
      icone="i-lucide-activity"
    >
      <div class="ag2-dois">
        <section class="p3-vidro p3-vidro-pad">
          <h3 class="ag2-caixa-h">Mensagens por dia</h3>
          <CompareLine
            :values="porDia.valores"
            :labels="porDia.rotulos"
            :weekends="porDia.fimDeSemana"
            :height="210"
            :legend="false"
            base-note=""
            current-label="mensagens"
            unit="mensagens"
            color="#2563eb"
          />
        </section>
        <section class="p3-vidro p3-vidro-pad">
          <h3 class="ag2-caixa-h">
            Mensagens por hora do dia <small>· somando o período</small>
          </h3>
          <MiniBars
            :values="porHora.valores"
            :labels="porHora.rotulos"
            color="#2563eb"
            :height="210"
          />
        </section>
      </div>
    </AqSecao>

    <!-- 3 · com quem conversa e quem andou no funil -->
    <Ag2Conversas class="p3-secao" :pessoa="p" />

    <!-- 4 · o que fez no sistema -->
    <AqSecao
      v-if="ex"
      id="ag2-sistema"
      class="p3-secao"
      titulo="No sistema"
      subtitulo="Agendamentos, Radar, ligações e conversas"
      icone="i-lucide-layout-dashboard"
    >
      <ul class="p3-quads">
        <li v-for="q in SISTEMA" :key="q.k" class="p3-quad">
          <span class="p3-quad-rot inline-flex items-center gap-1.5">
            <span :class="q.icone" aria-hidden="true" />
            {{ q.rot }}
          </span>
          <span class="p3-quad-num">{{ q.num }}</span>
          <span v-if="q.sub" class="p3-quad-sub">{{ q.sub }}</span>
        </li>
      </ul>
    </AqSecao>

    <!-- 5 · mês, semana e dia -->
    <Ag2Calendario class="p3-secao" :pessoa="p" :abre="abre" :fecha="fecha" />

    <!-- 6 · maiores intervalos -->
    <AqSecao
      id="ag2-intervalos"
      class="p3-secao"
      titulo="Maiores intervalos"
      subtitulo="Os maiores tempos sem mensagem no horário comercial"
      icone="i-lucide-hourglass"
    >
      <div class="ag2-dois">
        <section class="p3-vidro p3-vidro-pad">
          <h3 class="ag2-caixa-h">Sem nenhuma mensagem</h3>
          <ul class="ag2-lista ag2-intervalos">
            <li v-for="(g, i) in p.gaps" :key="i">
              <span>{{ rotuloDia(g.day) }}</span>
              <span class="tabular-nums">{{ g.from }}–{{ g.to }}</span>
              <b :class="{ 'ag2-ruim': g.minutes >= 180 }">{{
                minutos(g.minutes)
              }}</b>
            </li>
            <li v-if="!p.gaps?.length">Nenhum intervalo no período.</li>
          </ul>
        </section>
        <section class="p3-vidro p3-vidro-pad">
          <h3 class="ag2-caixa-h">
            Dias úteis sem nenhuma mensagem
            <small>· {{ p.days_absent || 0 }} de {{ p.days || 0 }}</small>
          </h3>
          <ul class="ag2-fichas">
            <li
              v-for="d in p.absent_days || []"
              :key="d"
              class="ag2-ficha ag2-ficha-ruim"
            >
              <b>{{ rotuloDia(d) }}</b>
            </li>
            <li v-if="!(p.absent_days || []).length" class="ag2-meta">
              Escreveu em todos os dias úteis.
            </li>
          </ul>
        </section>
      </div>
    </AqSecao>
  </div>
</template>
