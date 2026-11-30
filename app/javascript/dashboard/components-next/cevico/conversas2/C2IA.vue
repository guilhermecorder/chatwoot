<script setup>
// 🤖 CONVERSAS 2.0 (item 439, retorno dele de 30/11) — faixa "A IA no
// atendimento". Pedido: "algum indicador que aponte o quanto que a IA
// realmente está conseguindo cuidar, o quanto a IA está sendo assertiva, o
// quanto de agendamento está sendo feito por IA, o quanto está sendo feito por
// pessoa, quantas mensagens reais a pessoa está mandando, se essa mensagem é
// mensagem de agendamento ou se é mensagem de outra coisa". Princípio dele:
// "o mínimo do mínimo de texto possível: títulos, subtítulos e gráficos".
// Quatro mini dashboards, cada um com título curto, UM número grande, um
// gráfico e a seta contra o período anterior (seta + palavra, nunca só cor):
//   1. IA cuidou sozinha   anel + linha da evolução diária
//   2. IA acertou          anel (a definição no title)
//   3. Quem agendou        rosca IA × Equipe + "N só com a IA"
//   4. Mensagens da equipe barra Agendamento × Outro assunto + atendentes
// Busca sozinha (CrmAPI.getTriageIa), com período próprio (Hoje · 7 dias ·
// 30 dias) e recolhível; as duas escolhas ficam lembradas neste navegador.
import { ref, computed, onMounted, onUnmounted } from 'vue';
import CrmAPI from 'dashboard/api/crm';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import DonutChart from 'dashboard/components-next/cevico/DonutChart.vue';
import MiniLine from 'dashboard/components-next/cevico/MiniLine.vue';
import HBars from 'dashboard/components-next/cevico/HBars.vue';
import {
  COR_EQUIPE,
  COR_IA,
  IA_ABERTO_CHAVE,
  PERIODOS_IA,
  PERIODO_IA_CHAVE,
  blocosIa,
  formatar,
  periodoIaValido,
  semDadosIa,
} from 'dashboard/helper/cevicoConversas2';

const ler = (chave, padrao) => {
  try {
    return localStorage.getItem(chave) ?? padrao;
  } catch {
    return padrao;
  }
};
const gravar = (chave, valor) => {
  try {
    localStorage.setItem(chave, valor);
  } catch {
    // sem localStorage (janela anônima): vale só nesta visita
  }
};

const aberto = ref(ler(IA_ABERTO_CHAVE, '1') !== '0');
const periodo = ref(periodoIaValido(ler(PERIODO_IA_CHAVE, '')));
const dados = ref(null);
const carregando = ref(false);
// '' | 'falhou' | 'sem_backend' (404: o servidor ainda não tem o endereço)
const erro = ref('');
let seq = 0;

const carregar = async () => {
  seq += 1;
  const meu = seq;
  carregando.value = true;
  try {
    const { data } = await CrmAPI.getTriageIa({ preset: periodo.value });
    if (meu !== seq) return;
    dados.value = data || {};
    erro.value = '';
  } catch (error) {
    if (meu !== seq) return;
    const status = error?.response?.status;
    if (status === 404 || status === 403) erro.value = 'sem_backend';
    // falhou numa atualização: segue mostrando os últimos números bons
    else if (!dados.value) erro.value = 'falhou';
  } finally {
    if (meu === seq) carregando.value = false;
  }
};

const alternar = () => {
  aberto.value = !aberto.value;
  gravar(IA_ABERTO_CHAVE, aberto.value ? '1' : '0');
  if (aberto.value && !dados.value) carregar();
};
const trocarPeriodo = key => {
  if (key === periodo.value) return;
  periodo.value = periodoIaValido(key);
  gravar(PERIODO_IA_CHAVE, periodo.value);
  dados.value = null;
  carregar();
};
const tentarDeNovo = () => {
  erro.value = '';
  carregar();
};

// números lentos: a cada 5 min com a aba visível e a faixa aberta
let relogio = null;
onMounted(() => {
  if (aberto.value) carregar();
  relogio = setInterval(() => {
    if (aberto.value && document.visibilityState === 'visible') carregar();
  }, 300000);
});
onUnmounted(() => clearInterval(relogio));

const b = computed(() => blocosIa(dados.value));
const vazio = computed(() => !!dados.value && semDadosIa(dados.value));
const primeiraVez = computed(() => !dados.value && carregando.value);
const pctTexto = v => (v === null ? '' : `${v}%`);
const DEFINICAO_CUIDOU =
  'Das conversas respondidas, quantas só a IA e os robôs responderam, sem nenhuma mensagem digitada por uma pessoa.';
const HBARS_SERIES = [{ label: 'Mensagens', color: COR_EQUIPE }];
const linhasAtendentes = computed(() =>
  b.value.mensagens.atendentes.map(p => ({
    key: p.nome,
    label: p.nome,
    values: [p.total],
    hint: `${formatar(p.agendamento)} de agendamento, ${formatar(p.outro)} de outro assunto`,
  }))
);
const pctAgenda = computed(() => {
  const m = b.value.mensagens;
  return m.total ? (m.agendamento * 100) / m.total : 0;
});
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <section v-if="erro !== 'sem_backend'" aria-labelledby="c2-ia-titulo">
    <div class="c2-ia-topo">
      <h2 id="c2-ia-titulo" class="p3-titulo m-0">
        <button
          type="button"
          class="c2-ia-toggle"
          :aria-expanded="aberto"
          aria-controls="c2-ia-corpo"
          @click="alternar"
        >
          A IA no atendimento
          <span
            class="c2-ia-chevron"
            :class="aberto ? 'i-lucide-chevron-up' : 'i-lucide-chevron-down'"
            aria-hidden="true"
          />
        </button>
        <span v-if="aberto" class="p3-l2">Quanto ela resolve sozinha.</span>
      </h2>
      <div
        v-if="aberto"
        class="p3-seg"
        role="group"
        aria-label="Período dos números da IA"
      >
        <button
          v-for="p in PERIODOS_IA"
          :key="p.key"
          type="button"
          class="p3-seg-item"
          :aria-pressed="periodo === p.key"
          @click="trocarPeriodo(p.key)"
        >
          {{ p.rotulo }}
        </button>
      </div>
    </div>

    <div v-if="aberto" id="c2-ia-corpo">
      <div v-if="primeiraVez" class="c2-ia-grade" aria-busy="true">
        <SkeletonPiece
          v-for="i in 4"
          :key="i"
          variant="block"
          class="h-44"
          :order="i"
        />
      </div>
      <div
        v-else-if="erro === 'falhou'"
        class="p3-vidro p3-vidro-pad flex flex-wrap items-center gap-3"
      >
        <p class="p3-sub m-0">Não consegui carregar os números da IA.</p>
        <button type="button" class="p3-botao" @click="tentarDeNovo">
          <span class="i-lucide-refresh-cw" aria-hidden="true" />
          Tentar de novo
        </button>
      </div>
      <div v-else-if="vazio" class="p3-vidro p3-vidro-pad">
        <p class="p3-sem-base m-0">Sem base ainda</p>
      </div>
      <div
        v-else-if="dados"
        class="c2-ia-grade"
        :class="{ 'c2-ia-atualizando': carregando }"
      >
        <!-- 1. quanto a IA cuidou sozinha -->
        <article class="p3-vidro c2-ia-card p3-ia" :title="DEFINICAO_CUIDOU">
          <p class="c2-ia-nome">
            <span class="i-lucide-bot" aria-hidden="true" />
            IA cuidou sozinha
          </p>
          <div class="c2-ia-linha1">
            <div
              v-if="b.cuidou.pct !== null"
              class="p3-anel c2-ia-anel"
              :style="{ '--p3-p': b.cuidou.pct, '--p3-anel-cor': COR_IA }"
              role="img"
              :aria-label="`${b.cuidou.pct}% só com a IA`"
            >
              <span class="c2-ia-anel-num">{{ pctTexto(b.cuidou.pct) }}</span>
            </div>
            <p v-else class="p3-sem-base m-0">Sem base ainda</p>
            <div class="c2-ia-lado">
              <span class="c2-ia-miudo tabular-nums">
                {{ formatar(b.cuidou.soIa) }} de {{ formatar(b.cuidou.base) }}
              </span>
              <span class="p3-var" :class="b.cuidou.variacao.classe">
                <span :class="b.cuidou.variacao.icone" aria-hidden="true" />
                {{ b.cuidou.variacao.texto }}
              </span>
            </div>
          </div>
          <MiniLine
            v-if="b.cuidou.linha.length > 1"
            :values="b.cuidou.linha"
            :labels="b.cuidou.dias"
            :color="COR_IA"
            :top="100"
            :format="v => `${v}%`"
            :height="56"
            compact
            empty-text="sem conversas"
          />
        </article>

        <!-- 2. assertividade -->
        <article class="p3-vidro c2-ia-card p3-ia" :title="b.acertou.definicao">
          <p class="c2-ia-nome">
            <span class="i-lucide-target" aria-hidden="true" />
            IA acertou
            <span class="i-lucide-info c2-ia-info" aria-hidden="true" />
          </p>
          <div class="c2-ia-linha1">
            <div
              v-if="b.acertou.pct !== null"
              class="p3-anel c2-ia-anel"
              :style="{ '--p3-p': b.acertou.pct, '--p3-anel-cor': COR_IA }"
              role="img"
              :aria-label="`${b.acertou.pct}% sem precisar de gente`"
            >
              <span class="c2-ia-anel-num">{{ pctTexto(b.acertou.pct) }}</span>
            </div>
            <p v-else class="p3-sem-base m-0">Sem base ainda</p>
            <div class="c2-ia-lado">
              <span class="c2-ia-miudo tabular-nums">
                {{ formatar(b.acertou.resolveu) }} de
                {{ formatar(b.acertou.base) }}
              </span>
              <span class="p3-var" :class="b.acertou.variacao.classe">
                <span :class="b.acertou.variacao.icone" aria-hidden="true" />
                {{ b.acertou.variacao.texto }}
              </span>
            </div>
          </div>
          <p class="sr-only">{{ b.acertou.definicao }}</p>
        </article>

        <!-- 3. quem agendou -->
        <article class="p3-vidro c2-ia-card p3-cq">
          <p class="c2-ia-nome">
            <span class="i-lucide-calendar-check" aria-hidden="true" />
            Quem agendou
          </p>
          <div class="c2-ia-linha1">
            <p class="p3-num m-0">{{ formatar(b.agendou.total) }}</p>
            <span class="p3-var" :class="b.agendou.variacao.classe">
              <span :class="b.agendou.variacao.icone" aria-hidden="true" />
              {{ b.agendou.variacao.texto }}
            </span>
          </div>
          <DonutChart
            :slices="b.agendou.fatias"
            :size="104"
            :thickness="14"
            unit="consultas"
            empty-text="nenhuma"
          />
          <p v-if="b.agendou.total" class="c2-ia-miudo m-0">
            <span class="i-lucide-bot" aria-hidden="true" />
            <strong class="tabular-nums">{{ formatar(b.agendou.soIa) }}</strong>
            só com a IA
          </p>
        </article>

        <!-- 4. mensagens da equipe -->
        <article class="p3-vidro c2-ia-card p3-gente p3-cq">
          <p class="c2-ia-nome">
            <span class="i-lucide-message-square-text" aria-hidden="true" />
            Mensagens da equipe
          </p>
          <div class="c2-ia-linha1">
            <p class="p3-num m-0">{{ formatar(b.mensagens.total) }}</p>
            <span class="p3-var" :class="b.mensagens.variacao.classe">
              <span :class="b.mensagens.variacao.icone" aria-hidden="true" />
              {{ b.mensagens.variacao.texto }}
            </span>
          </div>
          <template v-if="b.mensagens.total">
            <div
              class="c2-ia-barra"
              role="img"
              :aria-label="`${b.mensagens.agendamento} de agendamento e ${b.mensagens.outro} de outro assunto`"
            >
              <span
                class="c2-ia-barra-agenda"
                :style="{ width: `${pctAgenda}%`, background: COR_EQUIPE }"
              />
            </div>
            <ul class="c2-ia-legenda">
              <li>
                <span
                  class="c2-ia-ponto"
                  :style="{ background: COR_EQUIPE }"
                  aria-hidden="true"
                />
                <span class="i-lucide-calendar" aria-hidden="true" />
                Agendamento
                <strong class="tabular-nums">
                  {{ formatar(b.mensagens.agendamento) }}
                </strong>
              </li>
              <li>
                <span
                  class="c2-ia-ponto c2-ia-ponto-outro"
                  aria-hidden="true"
                />
                <span class="i-lucide-message-circle" aria-hidden="true" />
                Outro assunto
                <strong class="tabular-nums">
                  {{ formatar(b.mensagens.outro) }}
                </strong>
              </li>
            </ul>
            <HBars
              :rows="linhasAtendentes"
              :series="HBARS_SERIES"
              :label-width="6"
              :highlight-max="false"
            />
          </template>
        </article>
      </div>
    </div>
  </section>
</template>

<style scoped>
.c2-ia-topo {
  display: flex;
  flex-wrap: wrap;
  align-items: flex-end;
  justify-content: space-between;
  gap: 12px;
  margin-bottom: 16px;
}
.c2-ia-toggle {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  color: inherit;
  font: inherit;
  letter-spacing: inherit;
  text-align: left;
  cursor: pointer;
}
.c2-ia-toggle:focus-visible {
  outline: 2px solid var(--p3-azul);
  outline-offset: 3px;
  border-radius: 8px;
}
.c2-ia-chevron {
  flex: none;
  font-size: 1.1em;
  color: var(--p3-tinta-2);
}

/* 1 coluna no celular, 2 × 2 no meio, 4 lado a lado no computador */
.c2-ia-grade {
  display: grid;
  gap: 12px;
  grid-template-columns: minmax(0, 1fr);
}
@container p3 (min-width: 560px) {
  .c2-ia-grade {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }
}
@container p3 (min-width: 1180px) {
  .c2-ia-grade {
    grid-template-columns: repeat(4, minmax(0, 1fr));
  }
}
.c2-ia-atualizando {
  opacity: 0.75;
  transition: opacity 0.2s ease;
}
.c2-ia-card {
  min-width: 0;
  display: flex;
  flex-direction: column;
  gap: 12px;
  padding: 18px;
}
.c2-ia-nome {
  display: flex;
  align-items: center;
  gap: 7px;
  margin: 0;
  font-size: 0.86rem;
  font-weight: 800;
  letter-spacing: -0.005em;
  color: var(--p3-m-letra, var(--p3-tinta));
}
.c2-ia-info {
  font-size: 0.85em;
  opacity: 0.6;
}
.c2-ia-linha1 {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 10px 14px;
  min-width: 0;
}
.c2-ia-lado {
  display: flex;
  flex-direction: column;
  gap: 6px;
  min-width: 0;
}
.c2-ia-miudo {
  display: inline-flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 4px;
  font-size: 0.8rem;
  color: var(--p3-tinta-2);
}
/* o anel do kit, um pouco maior, com o número no meio */
:global(.cv-page.p3 .c2-ia-anel.p3-anel) {
  width: 84px;
  height: 84px;
}
.c2-ia-anel-num {
  font-size: 1.35rem;
  font-weight: 800;
  letter-spacing: -0.03em;
  font-variant-numeric: tabular-nums;
  color: var(--p3-tinta);
}

/* barra Agendamento × Outro assunto (roxo cheio × roxo claro, com ícone e
   palavra na legenda: nada de verde × vermelho) */
.c2-ia-barra {
  height: 12px;
  border-radius: 9999px;
  overflow: hidden;
  background: #c4b5fd;
}
.c2-ia-barra-agenda {
  display: block;
  height: 100%;
  border-radius: 9999px 0 0 9999px;
}
.c2-ia-legenda {
  display: flex;
  flex-wrap: wrap;
  gap: 4px 14px;
  margin: 0;
  padding: 0;
  list-style: none;
  font-size: 0.8rem;
  color: var(--p3-tinta);
}
.c2-ia-legenda li {
  display: inline-flex;
  align-items: center;
  gap: 6px;
}
.c2-ia-ponto {
  flex: none;
  width: 10px;
  height: 10px;
  border-radius: 3px;
}
.c2-ia-ponto-outro {
  background: #c4b5fd;
}
@media (prefers-reduced-motion: reduce) {
  .c2-ia-atualizando {
    transition: none;
  }
}
</style>
