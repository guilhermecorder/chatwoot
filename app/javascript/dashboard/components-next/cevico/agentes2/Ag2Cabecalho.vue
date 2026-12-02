<script setup>
// 🎧 item 455 — o CABEÇALHO do Dashboard dos Agentes 2.0, no molde do Meu
// Painel 3 ("os números principais e bem pouca informação"): à esquerda o
// título e a equipe somada em 4 números; à direita a régua de período e,
// fechado, o "como é contado".
import { ref, computed } from 'vue';
import PeriodRuler from 'dashboard/components-next/cevico/PeriodRuler.vue';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import { alertasPessoa, minutos, pct } from 'dashboard/helper/cevicoAgentes2';

const props = defineProps({
  dados: { type: Object, default: null },
  carregando: { type: Boolean, default: false },
  periodo: { type: Object, required: true },
});
const emit = defineEmits(['update:periodo', 'escolher']);

// o que olhar primeiro: cada pessoa com o que está fora do ritmo
const atencao = computed(() =>
  (props.dados?.people || [])
    .map(p => ({ p, alertas: alertasPessoa(p) }))
    .filter(x => x.alertas.length)
    .sort((a, b) => b.alertas.length - a.alertas.length)
);

const n = v => Number(v || 0).toLocaleString('pt-BR');
const equipe = computed(() => props.dados?.team || {});
const semCarga = computed(() => props.carregando && !props.dados);

const NUMEROS = computed(() => {
  const t = equipe.value;
  const ate30 = pct(t.ate_30_min, t.reply_n);
  return [
    {
      key: 'msgs',
      icone: 'i-lucide-message-square-text',
      rotulo: 'Mensagens escritas',
      valor: n(t.messages),
      sub: `${n(t.in_hours)} no horário`,
    },
    {
      key: 'resposta',
      icone: 'i-lucide-timer',
      rotulo: 'Paciente espera',
      valor: minutos(t.mediana_min),
      sub: ate30 === null ? 'sem respostas' : `${ate30}% em até 30 min`,
    },
    {
      key: 'andou',
      icone: 'i-lucide-trending-up',
      rotulo: 'Andaram no funil',
      valor: n(t.moved),
      sub: t.surgery
        ? `${n(t.booked)} agendaram · ${n(t.surgery)} cirurgias`
        : `${n(t.booked)} agendaram`,
    },
    {
      key: 'ausente',
      icone: 'i-lucide-calendar-x',
      rotulo: 'Dias sem mensagem',
      valor: n(t.days_absent),
      sub: 'dias úteis, somando todas',
    },
  ];
});

const aberta = ref(false);
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <header class="p3-duo" aria-labelledby="ag2-titulo">
    <section class="p3-vidro p3-vidro-fundo p3-vidro-pad flex flex-col gap-6">
      <div class="flex flex-wrap items-start justify-between gap-4">
        <h1 id="ag2-titulo" class="p3-titulo m-0 min-w-0 flex-1 basis-52">
          Dashboard dos
          <span class="p3-l2">Agentes 2.0</span>
        </h1>
        <router-link
          :to="{ name: 'agents_dashboard_reports' }"
          class="p3-botao"
          title="Abrir o Dashboard dos Agentes de antes"
        >
          <span class="i-lucide-history" aria-hidden="true" />
          Versão 1
        </router-link>
      </div>
      <div class="flex flex-col gap-3 mt-auto">
        <p class="p3-rotulo m-0">A equipe no período</p>
        <div class="p3-quatro">
          <div
            v-for="c in NUMEROS"
            :key="c.key"
            class="p3-lente flex flex-col gap-2"
          >
            <span class="p3-rotulo inline-flex items-center gap-1.5">
              <span :class="c.icone" aria-hidden="true" />
              {{ c.rotulo }}
            </span>
            <SkeletonPiece v-if="semCarga" variant="line" class="!h-8 w-20" />
            <span v-else class="p3-num ag2-cab-num">{{ c.valor }}</span>
            <span v-if="!semCarga" class="ag2-cab-sub">{{ c.sub }}</span>
          </div>
        </div>
      </div>
    </section>

    <section class="p3-vidro p3-vidro-pad flex flex-col gap-5">
      <PeriodRuler
        class="self-start max-w-full"
        :model-value="periodo"
        glass
        @update:model-value="v => emit('update:periodo', v)"
      />
      <p class="p3-sub m-0 flex items-center gap-2">
        <span class="i-lucide-clock-3 flex-none" aria-hidden="true" />
        Horário comercial: {{ dados?.hours || 'seg a sex, 8h às 17h' }}
      </p>
      <div v-if="dados?.people?.length" class="flex flex-col gap-2">
        <h2 class="ag2-caixa-h !m-0">O que olhar primeiro</h2>
        <ul class="ag2-lista">
          <li v-for="x in atencao" :key="x.p.id">
            <button
              type="button"
              class="ag2-link"
              @click="emit('escolher', x.p)"
            >
              {{ x.p.name }}
            </button>
            <span class="ag2-alertas">
              <span v-for="a in x.alertas" :key="a.chave" class="ag2-alerta">
                {{ a.texto }}
              </span>
            </span>
          </li>
          <li v-if="!atencao.length">
            <span class="ag2-alerta ag2-alerta-ok">
              <span class="i-lucide-check" aria-hidden="true" />
              Ninguém fora do ritmo no período
            </span>
          </li>
        </ul>
      </div>
      <h2 class="m-0">
        <button
          type="button"
          class="ag2-cab-sanfona"
          :aria-expanded="aberta"
          aria-controls="ag2-cab-regras"
          @click="aberta = !aberta"
        >
          <span class="i-lucide-info flex-none" aria-hidden="true" />
          <span class="flex-1 min-w-0">Como é contado</span>
          <span
            class="i-lucide-chevron-down ag2-cab-seta"
            :class="{ 'ag2-cab-seta-fechada': !aberta }"
            aria-hidden="true"
          />
        </button>
      </h2>
      <ul v-show="aberta" id="ag2-cab-regras" class="ag2-cab-regras">
        <li>
          Só conta o que a pessoa escreveu. IA, robôs, campanhas e lembretes
          ficam de fora.
        </li>
        <li>
          Espera do paciente: do momento em que ele escreve até a resposta dela,
          contando só o horário comercial.
        </li>
        <li>
          Intervalo: o maior tempo sem nenhuma mensagem dela dentro do horário
          comercial de cada dia.
        </li>
        <li>
          Andou no funil: até 48 h depois da resposta dela, o cartão do paciente
          foi para Envio de Orçamento, Agendamento, Consulta Confirmada ou
          Cirurgia Agendada. O que anda sozinho pela Agenda (consulta realizada,
          pós-operatório) não conta.
        </li>
        <li>
          Entrada no sistema: o primeiro acesso do dia. Registrado a partir
          desta versão.
        </li>
        <li>
          Por padrão a conta é só da equipe. Os administradores entram pela
          chavinha "Com administradores".
        </li>
      </ul>
    </section>
  </header>
</template>

<style scoped>
.cv-page.p3 .ag2-cab-num {
  font-size: clamp(1.6rem, 1.2rem + 1.2vw, 2.4rem);
}
.cv-page.p3 .ag2-cab-sub {
  font-size: 0.74rem;
  font-weight: 600;
  color: rgba(255, 255, 255, 0.78);
}
.cv-page.p3 .ag2-cab-sanfona {
  display: flex;
  width: 100%;
  align-items: center;
  gap: 10px;
  padding: 10px 14px;
  border-radius: 16px;
  font-size: 0.9rem;
  font-weight: 800;
  text-align: left;
  color: var(--p3-tinta);
  background: rgb(var(--p3-azul-rgb) / 0.06);
  border: 1px solid rgb(var(--p3-azul-rgb) / 0.14);
}
.cv-page.p3 .ag2-cab-seta {
  transition: transform 0.2s ease;
}
.cv-page.p3 .ag2-cab-seta-fechada {
  transform: rotate(-90deg);
}
.cv-page.p3 .ag2-cab-regras {
  display: flex;
  flex-direction: column;
  gap: 8px;
  margin: 0;
  padding-left: 18px;
  list-style: disc;
  font-size: 0.82rem;
  line-height: 1.45;
  color: var(--p3-tinta-2);
}
</style>
