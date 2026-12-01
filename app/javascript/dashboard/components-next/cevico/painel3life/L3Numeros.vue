<script setup>
// ☀️🧊 MEU PAINEL 3 da LIFE (30/11) — os NÚMEROS DA JORNADA, no molde do
// P3Numeros + P3BlocoFunil + P3Macro da CEVICO: a Jornada da venda (as 11
// etapas) em três blocos — chegada → orçamento, orçamento → proposta,
// proposta → instalação —, cada etapa numerada com a variação contra o
// período anterior de mesmo tamanho e o mini gráfico, e o cartão escuro com
// a conversão do bloco. Embaixo, os macroindicadores e a tabela por fonte.
// Uma régua de período manda em tudo e fica lembrada no navegador. Tocar numa
// etapa abre quem está nela (com atalho para a conversa).
import { ref, computed, watch } from 'vue';
import CrmAPI from 'dashboard/api/crm';
import PeriodRuler from 'dashboard/components-next/cevico/PeriodRuler.vue';
import PatientListPopup from 'dashboard/components-next/cevico/PatientListPopup.vue';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import P3Anel from 'dashboard/components-next/cevico/painel3/P3Anel.vue';
import { useAccount } from 'dashboard/composables/useAccount';
import { periodRangeFor } from 'dashboard/helper/cevicoPeriod';
import { textoVariacao } from 'dashboard/helper/cevicoPainel3Funil';
import {
  BLOCOS_LIFE,
  formatarTaxa,
  montarBlocoLife,
  montarMacroLife,
  periodoAnterior,
} from 'dashboard/helper/lifePainel3';

const { accountId } = useAccount();

// ── o período: começa em 7 dias e lembra a última escolha ──
const PERIODO_STORE = 'life_p3_periodo';
const lerPeriodo = () => {
  try {
    const salvo = JSON.parse(window.localStorage.getItem(PERIODO_STORE));
    if (salvo?.preset === 'custom' && salvo.from && salvo.to) return salvo;
    if (salvo?.preset)
      return { preset: salvo.preset, ...periodRangeFor(salvo.preset) };
  } catch {
    // navegador sem armazenamento ou valor estragado: 7 dias
  }
  return { preset: 'last7', ...periodRangeFor('last7') };
};
const periodo = ref(lerPeriodo());

// ── os dados: o período e o anterior ──
const journey = ref(null);
const anterior = ref(null);
const carregando = ref(true);
const erro = ref(false);
let seq = 0;
const pedir = p =>
  CrmAPI.getHome({
    only: 'quote_journey',
    preset: p.preset,
    from: p.from,
    to: p.to,
  }).then(({ data }) => data?.quote_journey || null);
const carregar = async () => {
  seq += 1;
  const meu = seq;
  carregando.value = true;
  erro.value = false;
  const antes = periodoAnterior(periodo.value);
  try {
    const [atual, velho] = await Promise.all([
      pedir(periodo.value),
      antes ? pedir(antes).catch(() => null) : Promise.resolve(null),
    ]);
    if (meu !== seq) return;
    journey.value = atual;
    anterior.value = velho;
  } catch {
    if (meu === seq) erro.value = true;
  } finally {
    if (meu === seq) carregando.value = false;
  }
};
watch(
  periodo,
  v => {
    try {
      window.localStorage.setItem(PERIODO_STORE, JSON.stringify(v));
    } catch {
      // sem armazenamento: vale só nesta visita
    }
    carregar();
  },
  { deep: true, immediate: true }
);

const blocos = computed(() =>
  journey.value
    ? BLOCOS_LIFE.map(b => montarBlocoLife(journey.value, anterior.value, b))
    : []
);
const macro = computed(() =>
  journey.value ? montarMacroLife(journey.value, anterior.value) : []
);
const fontes = computed(() => journey.value?.sources || []);
const passos = computed(() => journey.value?.steps || []);
const idx = key => passos.value.findIndex(s => s.key === key);

const numerosDaFonte = f => [
  { rotulo: 'Novos', valor: f.counts[idx('leads')] },
  { rotulo: 'Orçam.', valor: f.counts[idx('enviado')] },
  { rotulo: 'Contrato', valor: f.counts[idx('fechado')] },
];
const n = v =>
  v === null || v === undefined ? '—' : Number(v).toLocaleString('pt-BR');
const tv = v => textoVariacao(v);

// 📈 mini gráfico (linha + área num quadro de 100 × 30)
const W = 100;
const H = 30;
const spark = valores => {
  if (!valores || valores.length < 2) return null;
  const max = Math.max(1, ...valores);
  const pts = valores.map((v, i) => [
    (i / (valores.length - 1)) * W,
    H - 2 - (v / max) * (H - 6),
  ]);
  const linha = pts.map(p => `${p[0].toFixed(1)},${p[1].toFixed(1)}`).join(' ');
  return { linha, area: `0,${H} ${linha} ${W},${H}` };
};

// 👥 quem está na etapa
const popup = ref(null);
const abrirEtapa = async tile => {
  popup.value = { title: tile.rotulo, subtitle: 'Carregando', people: [] };
  try {
    const { data } = await CrmAPI.getHome({
      only: 'quote_journey_people',
      step: tile.chave,
      preset: periodo.value.preset,
      from: periodo.value.from,
      to: periodo.value.to,
    });
    if (popup.value?.title !== tile.rotulo) return;
    const people = data.people || [];
    const parou = people.filter(p => p.parou).length;
    popup.value = {
      title: tile.rotulo,
      subtitle: parou ? `${parou} parou aqui` : '',
      people,
    };
  } catch {
    if (popup.value) popup.value.subtitle = 'Não consegui carregar agora.';
  }
};
const direita = p => (p.parou ? 'parou aqui' : p.etapa);
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <section
    class="p3-secao l3n"
    aria-labelledby="l3n-titulo"
    :aria-busy="carregando"
  >
    <header class="l3n-topo">
      <h2 id="l3n-titulo" class="p3-titulo">
        Os números da jornada
        <span class="p3-l2">Do primeiro contato à instalação.</span>
      </h2>
      <div class="l3n-regua">
        <PeriodRuler v-model="periodo" glass />
      </div>
    </header>

    <div v-if="erro" class="p3-vidro p3-vidro-pad l3n-erro" role="status">
      <p class="p3-sub m-0">Não consegui carregar os números agora.</p>
      <button type="button" class="p3-botao" @click="carregar">
        <span class="i-lucide-rotate-cw" aria-hidden="true" />
        Tentar de novo
      </button>
    </div>

    <div v-else-if="!journey" class="l3n-blocos">
      <div v-for="i in 3" :key="i" class="p3-vidro p3-vidro-pad l3n-esqueleto">
        <SkeletonPiece variant="title" :order="i" />
        <div class="p3-quatro">
          <SkeletonPiece
            v-for="j in 4"
            :key="j"
            variant="tile"
            :order="i + j"
          />
        </div>
      </div>
    </div>

    <template v-else>
      <div class="l3n-blocos" :class="{ 'l3n-atualizando': carregando }">
        <section
          v-for="b in blocos"
          :key="b.key"
          class="p3-vidro p3-vidro-pad"
          :aria-labelledby="`l3n-bloco-${b.key}`"
        >
          <h3 :id="`l3n-bloco-${b.key}`" class="l3n-bloco-titulo">
            <span>{{ b.de }}</span>
            <span class="i-lucide-arrow-right l3n-seta" aria-hidden="true" />
            <span class="sr-only">até</span>
            <span>{{ b.para }}</span>
          </h3>
          <div class="p3-duo p3-duo-3-2">
            <div class="p3-quatro l3n-etapas">
              <button
                v-for="t in b.tiles"
                :key="t.chave"
                type="button"
                class="p3-etapa l3n-etapa"
                title="Ver quem está nesta etapa"
                @click="abrirEtapa(t)"
              >
                <span class="l3n-etapa-topo">
                  <span class="p3-etapa-n">{{ t.n }}</span>
                  <span class="p3-var" :class="tv(t.variacao).classe">
                    <span :class="tv(t.variacao).icone" aria-hidden="true" />
                    {{ tv(t.variacao).texto }}
                  </span>
                </span>
                <span class="l3n-etapa-rotulo">{{ t.rotulo }}</span>
                <span class="p3-num">{{ n(t.valor) }}</span>
                <span class="l3n-etapa-medida">
                  {{ t.medida }} · antes {{ n(t.anterior) }}
                </span>
                <svg
                  v-if="spark(t.serie)"
                  class="l3n-spark"
                  :viewBox="`0 0 ${W} ${H}`"
                  preserveAspectRatio="none"
                  aria-hidden="true"
                >
                  <polygon
                    class="l3n-spark-area"
                    :points="spark(t.serie).area"
                  />
                  <polyline
                    class="l3n-spark-linha"
                    :points="spark(t.serie).linha"
                    vector-effect="non-scaling-stroke"
                  />
                </svg>
              </button>
            </div>

            <div class="p3-conv">
              <span class="l3n-conv-rotulo">Conversão do bloco</span>
              <span v-if="b.principal.atual === null" class="p3-sem-base">
                Sem base ainda
              </span>
              <span v-else class="p3-num p3-num-g">
                {{ formatarTaxa(b.principal.atual) }}
              </span>
              <span class="l3n-conv-frase">{{ b.frase }}</span>
              <span class="l3n-conv-antes">
                <span>antes {{ formatarTaxa(b.principal.anterior) }}</span>
                <span class="p3-var" :class="tv(b.principal.variacao).classe">
                  <span
                    :class="tv(b.principal.variacao).icone"
                    aria-hidden="true"
                  />
                  {{ tv(b.principal.variacao).texto }}
                </span>
              </span>
              <span class="l3n-conv-passos">
                <span v-for="p in b.linhas" :key="p.key" class="p3-conv-linha">
                  <span>{{ p.texto }}</span>
                  <strong>{{ formatarTaxa(p.taxa) }}</strong>
                </span>
              </span>
            </div>
          </div>
        </section>
      </div>

      <!-- MACROINDICADORES -->
      <div class="l3n-macro" :class="{ 'l3n-atualizando': carregando }">
        <h2 class="p3-titulo l3n-macro-titulo">
          Macroindicadores
          <span class="p3-l2">O resumo para bater o olho.</span>
        </h2>
        <div class="p3-duo">
          <section
            v-for="m in macro"
            :key="m.key"
            class="p3-vidro p3-vidro-pad l3n-macro-cartao"
          >
            <h3 class="p3-h3 m-0">{{ m.titulo }}</h3>
            <!-- 💎 item 442 da CEVICO: a taxa grande vira um anel de vidro -->
            <div class="l3n-macro-anel">
              <P3Anel
                :pct="m.atual"
                :variacao="m.atual === null ? null : m.variacao"
                :tamanho="128"
                :espessura="13"
                vazio="Sem base"
                :descricao="m.titulo"
              />
              <span class="l3n-macro-antes">
                antes {{ formatarTaxa(m.anterior) }}
              </span>
            </div>
            <div>
              <div class="p3-linha">
                <span>{{ passos[idx(m.de)]?.label }}</span>
                <span class="l3n-par">
                  no período <strong>{{ n(m.deN) }}</strong>
                  <span class="l3n-antes-n">
                    antes <strong>{{ n(m.deAntes) }}</strong>
                  </span>
                </span>
              </div>
              <div class="p3-linha">
                <span>{{ passos[idx(m.para)]?.label }}</span>
                <span class="l3n-par">
                  no período <strong>{{ n(m.paraN) }}</strong>
                  <span class="l3n-antes-n">
                    antes <strong>{{ n(m.paraAntes) }}</strong>
                  </span>
                </span>
              </div>
            </div>
          </section>
        </div>

        <!-- POR FONTE -->
        <section v-if="fontes.length" class="p3-vidro p3-vidro-pad">
          <h3 class="p3-h3 l3n-fonte-h">Por fonte</h3>
          <div class="l3n-fontes">
            <div v-for="f in fontes" :key="f.key" class="p3-etapa l3n-fonte">
              <span class="l3n-etapa-rotulo">{{ f.label }}</span>
              <span class="p3-num p3-num-p">
                {{ formatarTaxa(f.lead_to_sent) }}
              </span>
              <span class="l3n-etapa-medida">recebem orçamento</span>
              <span class="l3n-fonte-linha">
                <span v-for="x in numerosDaFonte(f)" :key="x.rotulo">
                  {{ x.rotulo }}
                  <b>{{ n(x.valor) }}</b>
                </span>
              </span>
            </div>
          </div>
        </section>
      </div>
    </template>

    <PatientListPopup
      v-if="popup"
      :title="popup.title"
      :subtitle="popup.subtitle"
      :people="popup.people"
      :account-id="accountId"
      :right="direita"
      noun="contato"
      grad="linear-gradient(135deg, #0b1a40, #2563eb)"
      icon="i-lucide-route"
      empty-text="Ninguém nesta etapa no período."
      @close="popup = null"
    />
  </section>
</template>

<style scoped>
.l3n-topo {
  display: flex;
  flex-direction: column;
  gap: 16px;
  margin-bottom: 28px;
}
.l3n-regua {
  max-width: 100%;
  min-width: 0;
}
.l3n-blocos {
  display: flex;
  flex-direction: column;
  gap: 24px;
}
.l3n-erro {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 12px 20px;
}
.l3n-esqueleto {
  display: flex;
  flex-direction: column;
  gap: 24px;
}
.l3n-atualizando {
  opacity: 0.6;
  transition: opacity 0.2s ease;
}
.l3n-bloco-titulo {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 4px 10px;
  margin: 0 0 24px;
  font-size: clamp(1.15rem, 1rem + 0.6vw, 1.45rem);
  line-height: 1.2;
  font-weight: 700;
  letter-spacing: -0.015em;
  color: var(--p3-tinta);
}
.l3n-seta {
  flex: none;
  font-size: 1.1em;
  color: var(--p3-azul);
}
.l3n-etapas {
  align-content: start;
}
.l3n-etapa {
  min-width: 0;
  font: inherit;
  color: inherit;
}
.l3n-etapa-topo {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 6px;
}
.l3n-etapa-rotulo {
  font-size: 0.82rem;
  font-weight: 600;
  line-height: 1.3;
  color: var(--p3-tinta-2);
  overflow-wrap: anywhere;
}
.l3n-etapa-medida {
  font-size: 0.72rem;
  line-height: 1.3;
  color: var(--p3-tinta-2);
}
.l3n-spark {
  display: block;
  width: 100%;
  height: 32px;
  margin-top: 2px;
  overflow: visible;
}
.l3n-spark-area {
  fill: rgb(var(--p3-azul-rgb) / 0.12);
}
.l3n-spark-linha {
  fill: none;
  stroke: #3b82f6;
  stroke-width: 2;
  stroke-linejoin: round;
}
.l3n-conv-rotulo,
.l3n-conv-antes {
  font-size: 0.8rem;
  font-weight: 600;
  color: rgba(255, 255, 255, 0.82);
}
.l3n-conv-frase {
  margin-top: -6px;
  font-size: 0.95rem;
  font-weight: 600;
  line-height: 1.3;
  overflow-wrap: anywhere;
}
.l3n-conv-antes {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 4px 12px;
}
.p3-conv .p3-var.p3-var-igual {
  color: rgba(255, 255, 255, 0.82);
}
.l3n-conv-passos {
  display: flex;
  flex-direction: column;
  gap: 10px;
}
.l3n-macro {
  display: flex;
  flex-direction: column;
  gap: 20px;
  margin-top: 56px;
}
.p3-titulo.l3n-macro-titulo {
  margin: 0 0 4px;
  font-size: clamp(1.3rem, 1rem + 1vw, 1.9rem);
}
.l3n-macro-cartao {
  display: flex;
  flex-direction: column;
  gap: 10px;
  container-type: inline-size;
}
.l3n-macro-anel {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 8px;
  padding: 6px 0 10px;
}
.l3n-macro-antes {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 4px 12px;
  font-size: 0.8rem;
  color: var(--p3-tinta-2);
}
.l3n-par {
  display: inline-flex;
  flex-wrap: wrap;
  justify-content: flex-end;
  gap: 2px 16px;
  font-size: 0.78rem;
  color: var(--p3-tinta-2);
}
.l3n-par strong {
  color: var(--p3-tinta);
  font-size: 0.95rem;
}
.l3n-antes-n {
  opacity: 0.8;
}
.l3n-fonte-h {
  margin: 0 0 16px;
}
.l3n-fontes {
  display: grid;
  gap: 12px;
  grid-template-columns: repeat(auto-fill, minmax(min(100%, 190px), 1fr));
}
.l3n-fonte-linha {
  display: flex;
  flex-wrap: wrap;
  gap: 4px 12px;
  font-size: 0.74rem;
  color: var(--p3-tinta-2);
}
.l3n-fonte-linha b {
  color: var(--p3-tinta);
  font-variant-numeric: tabular-nums;
}
@media (prefers-reduced-motion: reduce) {
  .l3n-atualizando {
    transition: none;
  }
}
</style>
