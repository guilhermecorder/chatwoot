<script setup>
// 🧭 item 446 — VISÃO GERAL do Meu Painel · Aquisição (o desenho dele no
// iPad): uma grade com as colunas = Resultados (a soma) e cada fonte que o
// servidor mandar; as linhas = as 8 etapas da jornada (número, seta contra
// antes e uma barrinha), depois o INVESTIMENTO, o custo por etapa (o custo
// por AGENDAMENTO em destaque: é a conversão que importa) e a faixa do
// RETORNO (ROAS). No cabeçalho de cada coluna: ícone + palavra + cor e a
// linhazinha dos agendamentos por dia.
//   Barrinha da coluna Resultados = quanto da entrada chegou até a etapa (o
//   funil afinando); nas fontes = quanto do total da etapa veio dela.
// Embaixo, três gráficos: de onde vêm os agendamentos, para onde vai a
// verba e a linha investido × agendamentos no período.
import { computed } from 'vue';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import P3Donut from 'dashboard/components-next/cevico/painel3/P3Donut.vue';
import AqLinhas from './AqLinhas.vue';
import {
  COR_AGENDAMENTO,
  COR_VERBA,
  CUSTOS,
  celulaEtapa,
  colunasDoBoard,
  etapasDoBoard,
  faixaRoas,
  fatiasPorFonte,
  formatarDinheiro,
  formatarNumero,
  formatarVezes,
  rotuloDia,
  varCurta,
} from 'dashboard/helper/cevicoAquisicao';
import { variacao } from 'dashboard/helper/cevicoPainel3Funil';

const props = defineProps({
  board: { type: Object, default: null },
  carregando: { type: Boolean, default: false },
});

const colunas = computed(() => colunasDoBoard(props.board));
const etapas = computed(() => etapasDoBoard(props.board));

const grade = computed(() =>
  etapas.value.map(e => ({
    ...e,
    celulas: colunas.value.map(c => {
      const cel = celulaEtapa(props.board, c.key, e.key);
      return { key: c.key, ...cel, vc: varCurta(cel.variacao) };
    }),
  }))
);

const valorOuNulo = v =>
  v === null || v === undefined || Number.isNaN(Number(v)) ? null : Number(v);

const investimento = computed(() =>
  colunas.value.map(c => {
    const inv = valorOuNulo(c.dados.investimento);
    const v = varCurta(
      variacao(inv, valorOuNulo(c.dados.investimento_anterior))
    );
    // gastar mais não é bom nem ruim: seta neutra
    return {
      key: c.key,
      texto: inv ? formatarDinheiro(inv) : '—',
      titulo: inv ? '' : 'Sem investimento (orgânico)',
      vc: v ? { ...v, classe: 'p3-var-igual' } : null,
    };
  })
);

const custos = computed(() =>
  CUSTOS.map(k => ({
    ...k,
    celulas: colunas.value.map(c => ({
      key: c.key,
      texto: formatarDinheiro(c.dados.custo_por?.[k.key]),
    })),
  }))
);

const roas = computed(() => {
  const porKey = Object.fromEntries(
    faixaRoas(props.board).map(r => [r.key, r])
  );
  return colunas.value.map(c => ({
    ...porKey[c.key],
    cor: c.cor,
    texto: formatarVezes(porKey[c.key]?.roas),
    receita: porKey[c.key]?.receita
      ? formatarDinheiro(porKey[c.key].receita)
      : '',
  }));
});

// a linhazinha do cabeçalho: agendamentos por dia da coluna
const linhaDe = c => [
  {
    key: 'agendaram',
    label: 'Agendamentos',
    values: (c.dados.serie || []).map(p => valorOuNulo(p.agendaram) ?? 0),
    cor: c.cor,
  },
];

// ── os três gráficos de baixo ──
const fatiasAgend = computed(() => fatiasPorFonte(props.board, 'agendaram'));
const fatiasVerba = computed(() => fatiasPorFonte(props.board, 'investimento'));
const serieTotal = computed(() => {
  const s = props.board?.colunas?.total?.serie || [];
  return {
    labels: s.map(p => rotuloDia(p.dia)),
    series: [
      {
        key: 'investimento',
        label: 'Investido',
        values: s.map(p => valorOuNulo(p.investimento) ?? 0),
        cor: COR_VERBA,
        format: formatarDinheiro,
      },
      {
        key: 'agendaram',
        label: 'Agendamentos',
        values: s.map(p => valorOuNulo(p.agendaram) ?? 0),
        cor: COR_AGENDAMENTO,
        format: formatarNumero,
      },
    ],
  };
});
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <section aria-labelledby="aq-vg-titulo">
    <h2 id="aq-vg-titulo" class="p3-titulo mb-4">
      Visão geral
      <span class="p3-l2">Cada fonte, etapa por etapa.</span>
    </h2>

    <div v-if="!board && carregando" class="p3-vidro p3-vidro-pad">
      <div class="flex flex-col gap-3">
        <SkeletonPiece
          v-for="i in 8"
          :key="i"
          variant="block"
          class="h-10"
          :order="i"
        />
      </div>
    </div>

    <template v-else-if="board">
      <div class="p3-vidro aq-vg-vidro">
        <div class="aq-vg-rolo">
          <table class="aq-grade">
            <thead>
              <tr>
                <th scope="col" class="aq-grade-etapa aq-grade-canto">
                  <span class="p3-rotulo">Etapa</span>
                </th>
                <th
                  v-for="c in colunas"
                  :key="c.key"
                  scope="col"
                  class="aq-grade-col"
                  :class="{ 'aq-grade-total': c.total }"
                  :style="{ '--aq-c': c.cor }"
                >
                  <span class="aq-grade-fonte">
                    <span class="aq-grade-bola" aria-hidden="true">
                      <span :class="c.icone" />
                    </span>
                    <span class="aq-grade-nome">{{ c.label }}</span>
                  </span>
                  <AqLinhas
                    class="aq-grade-linha"
                    compacto
                    :altura="26"
                    :series="linhaDe(c)"
                    :descricao="`Agendamentos por dia: ${c.label}`"
                  />
                </th>
              </tr>
            </thead>
            <tbody>
              <!-- as 8 etapas da jornada -->
              <tr
                v-for="e in grade"
                :key="e.key"
                :class="{ 'aq-grade-chave': e.chave }"
              >
                <th scope="row" class="aq-grade-etapa">
                  <span class="aq-grade-etapa-in">
                    <span :class="e.icone" aria-hidden="true" />
                    {{ e.label }}
                    <span
                      v-if="e.chave"
                      class="aq-grade-estrela"
                      title="A conversão principal"
                    >
                      <span class="i-lucide-star" aria-hidden="true" />
                      principal
                    </span>
                  </span>
                </th>
                <td
                  v-for="(cel, ci) in e.celulas"
                  :key="cel.key"
                  :class="{ 'aq-grade-total': colunas[ci].total }"
                  :style="{ '--aq-c': colunas[ci].cor }"
                >
                  <span class="aq-cel">
                    <b class="aq-cel-num">{{ formatarNumero(cel.valor) }}</b>
                    <span
                      v-if="cel.vc"
                      class="p3-var aq-cel-var"
                      :class="cel.vc.classe"
                      :title="cel.vc.palavra"
                      :aria-label="cel.vc.palavra"
                    >
                      <span :class="cel.vc.icone" aria-hidden="true" />
                      {{ cel.vc.texto }}
                    </span>
                  </span>
                  <span class="aq-cel-barra" aria-hidden="true">
                    <span :style="{ width: `${cel.barra}%` }" />
                  </span>
                </td>
              </tr>

              <!-- dinheiro -->
              <tr class="aq-grade-sep">
                <th scope="row" class="aq-grade-etapa">
                  <span class="aq-grade-etapa-in">
                    <span class="i-lucide-wallet" aria-hidden="true" />
                    Investimento
                  </span>
                </th>
                <td
                  v-for="(inv, ci) in investimento"
                  :key="inv.key"
                  :class="{ 'aq-grade-total': colunas[ci].total }"
                  :title="inv.titulo || undefined"
                >
                  <span class="aq-cel">
                    <b class="aq-cel-num aq-cel-din">{{ inv.texto }}</b>
                    <span
                      v-if="inv.vc"
                      class="p3-var aq-cel-var"
                      :class="inv.vc.classe"
                      :title="inv.vc.palavra"
                      :aria-label="inv.vc.palavra"
                    >
                      <span :class="inv.vc.icone" aria-hidden="true" />
                      {{ inv.vc.texto }}
                    </span>
                  </span>
                </td>
              </tr>
              <tr
                v-for="k in custos"
                :key="`custo-${k.key}`"
                :class="{ 'aq-grade-custo-chave': k.chave }"
              >
                <th scope="row" class="aq-grade-etapa">
                  <span class="aq-grade-etapa-in">
                    <span
                      :class="k.chave ? 'i-lucide-target' : 'i-lucide-coins'"
                      aria-hidden="true"
                    />
                    {{ k.label }}
                  </span>
                </th>
                <td
                  v-for="(cel, ci) in k.celulas"
                  :key="cel.key"
                  :class="{ 'aq-grade-total': colunas[ci].total }"
                >
                  <b
                    class="aq-cel-din"
                    :class="{ 'aq-cel-custo': k.chave && cel.texto !== '—' }"
                  >
                    {{ cel.texto }}
                  </b>
                </td>
              </tr>
              <!-- a faixa do retorno -->
              <tr class="aq-grade-roas">
                <th scope="row" class="aq-grade-etapa">
                  <span class="aq-grade-etapa-in">
                    <span class="i-lucide-trending-up" aria-hidden="true" />
                    Retorno (ROAS)
                  </span>
                </th>
                <td
                  v-for="(r, ci) in roas"
                  :key="r.key"
                  :class="{ 'aq-grade-total': colunas[ci].total }"
                  :style="{ '--aq-c': r.cor }"
                >
                  <span v-if="r.roas" class="aq-roas">
                    <span class="aq-roas-faixa">
                      <span :style="{ width: `${r.barra}%` }" />
                    </span>
                    <b>retorno {{ r.texto }}</b>
                    <small v-if="r.receita">{{ r.receita }}</small>
                  </span>
                  <span v-else class="aq-cel-nada">—</span>
                </td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>

      <div class="aq-vg-graficos">
        <section class="p3-vidro p3-vidro-pad flex flex-col gap-4">
          <h3 class="p3-h3 m-0">Agendamentos por fonte</h3>
          <P3Donut
            :slices="fatiasAgend"
            unit="agendamentos"
            empty-text="nenhum no período"
          />
        </section>
        <section class="p3-vidro p3-vidro-pad flex flex-col gap-4">
          <h3 class="p3-h3 m-0">Investimento por fonte</h3>
          <P3Donut
            :slices="fatiasVerba"
            :format="formatarDinheiro"
            unit="investido"
            empty-text="sem verba no período"
          />
        </section>
        <section class="p3-vidro p3-vidro-pad flex flex-col gap-4">
          <h3 class="p3-h3 m-0">Investido × agendamentos</h3>
          <AqLinhas
            :series="serieTotal.series"
            :labels="serieTotal.labels"
            :altura="190"
            descricao="Investido e agendamentos por dia, todas as fontes"
          />
        </section>
      </div>
    </template>
  </section>
</template>

<style scoped>
.cv-page.p3 .p3-vidro.aq-vg-vidro {
  padding: 8px;
}
.aq-vg-rolo {
  max-width: 100%;
  overflow-x: auto;
  border-radius: 24px;
  -webkit-overflow-scrolling: touch;
}
.aq-grade {
  width: 100%;
  min-width: 760px;
  table-layout: fixed;
  border-collapse: separate;
  border-spacing: 0;
  font-variant-numeric: tabular-nums;
  color: var(--p3-tinta);
}
.aq-grade th,
.aq-grade td {
  padding: 12px 10px;
  vertical-align: middle;
  text-align: left;
  border-bottom: 1px solid rgb(var(--p3-azul-rgb) / 0.08);
}
.aq-grade tbody tr:last-child th,
.aq-grade tbody tr:last-child td {
  border-bottom: 0;
}

/* a primeira coluna (a etapa) fica presa quando a grade rola de lado */
.aq-grade-etapa {
  position: sticky;
  left: 0;
  z-index: 1;
  width: 150px;
  min-width: 130px;
  font-size: 0.82rem;
  font-weight: 600;
  background: #fff;
}
.aq-grade-etapa-in {
  display: inline-flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 6px;
}
.aq-grade-canto {
  z-index: 2;
}
.aq-grade-estrela {
  display: inline-flex;
  align-items: center;
  gap: 3px;
  padding: 1px 7px;
  border-radius: 9999px;
  font-size: 0.64rem;
  font-weight: 800;
  color: #fff;
  background: linear-gradient(135deg, #1d4ed8, #3b82f6);
}

/* cabeçalho da coluna: bolinha da cor com o ícone + palavra + linhazinha */
.aq-grade-col {
  min-width: 100px;
  vertical-align: bottom;
}
.aq-grade-fonte {
  display: flex;
  align-items: center;
  gap: 8px;
  font-size: 0.8rem;
  font-weight: 700;
  line-height: 1.2;
}
.aq-grade-bola {
  display: inline-grid;
  flex: none;
  place-items: center;
  width: 28px;
  height: 28px;
  border-radius: 10px;
  font-size: 0.9rem;
  color: #fff;
  background: var(--aq-c);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.4);
}
.aq-grade-linha {
  margin-top: 8px;
}

/* a coluna da soma, levemente destacada */
.aq-grade .aq-grade-total {
  background: rgb(202 138 4 / 0.07);
}

/* célula de etapa: número + seta, barrinha embaixo */
.aq-cel {
  display: flex;
  flex-wrap: wrap;
  align-items: baseline;
  gap: 2px 8px;
}
.aq-cel-num {
  font-size: 1.05rem;
  font-weight: 800;
  letter-spacing: -0.015em;
  white-space: nowrap;
}
.aq-cel-din {
  font-size: 0.92rem;
  font-weight: 700;
  white-space: nowrap;
}
.cv-page.p3 .aq-cel-var {
  font-size: 0.68rem;
}
.aq-cel-barra {
  display: block;
  height: 6px;
  margin-top: 8px;
  border-radius: 9999px;
  overflow: hidden;
  background: rgb(var(--p3-azul-rgb) / 0.08);
}
.aq-cel-barra > span {
  display: block;
  height: 100%;
  border-radius: inherit;
  background: linear-gradient(
    90deg,
    color-mix(in srgb, var(--aq-c) 45%, #fff),
    var(--aq-c)
  );
  transition: width 0.4s ease;
}
.aq-cel-nada {
  color: var(--p3-tinta-2);
}

/* a linha do agendamento: a conversão que importa */
.aq-grade-chave th,
.aq-grade-chave td {
  background-color: rgb(37 99 235 / 0.07);
}
.aq-grade-chave .aq-cel-num {
  font-size: 1.25rem;
  color: #1d4ed8;
}
.aq-grade .aq-grade-chave .aq-grade-etapa {
  background: #eef3fe;
  box-shadow: inset 3px 0 0 #2563eb;
}

/* o dinheiro começa com um fio mais forte */
.aq-grade-sep th,
.aq-grade-sep td {
  border-top: 2px solid rgb(var(--p3-azul-rgb) / 0.16);
}
.aq-grade-custo-chave th,
.aq-grade-custo-chave td {
  background-color: rgb(37 99 235 / 0.07);
}
.aq-grade .aq-grade-custo-chave .aq-grade-etapa {
  background: #eef3fe;
  box-shadow: inset 3px 0 0 #2563eb;
}
.aq-cel-custo {
  display: inline-block;
  padding: 3px 10px;
  border-radius: 9999px;
  font-size: 0.95rem;
  color: #fff;
  background: linear-gradient(135deg, #1d4ed8, #3b82f6);
  box-shadow: 0 6px 12px -8px rgb(37 99 235 / 0.9);
}

/* a faixa do retorno */
.aq-roas {
  display: flex;
  flex-direction: column;
  gap: 4px;
  font-size: 0.8rem;
}
.aq-roas b {
  white-space: nowrap;
}
.aq-roas small {
  font-size: 0.7rem;
  color: var(--p3-tinta-2);
  white-space: nowrap;
}
.aq-roas-faixa {
  display: block;
  height: 12px;
  border-radius: 9999px;
  overflow: hidden;
  background: rgb(var(--p3-azul-rgb) / 0.08);
}
.aq-roas-faixa > span {
  display: block;
  height: 100%;
  border-radius: inherit;
  background: linear-gradient(
    90deg,
    color-mix(in srgb, var(--aq-c) 40%, #fff),
    var(--aq-c)
  );
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.5);
}

/* os três gráficos de baixo */
.aq-vg-graficos {
  display: grid;
  gap: 20px;
  margin-top: 20px;
  grid-template-columns: repeat(auto-fit, minmax(min(100%, 300px), 1fr));
}

/* escuro: miolo preto, fios claros */
:global(.dark .aq-grade-etapa) {
  background: #0b1020;
}
:global(.dark .aq-grade .aq-grade-chave .aq-grade-etapa),
:global(.dark .aq-grade .aq-grade-custo-chave .aq-grade-etapa) {
  background: #121d3b;
  box-shadow: inset 3px 0 0 #60a5fa;
}
:global(.dark .aq-grade-chave .aq-cel-num) {
  color: #93c5fd;
}
:global(.dark .aq-grade th),
:global(.dark .aq-grade td) {
  border-bottom-color: rgba(255, 255, 255, 0.07);
}
:global(.dark .aq-cel-barra),
:global(.dark .aq-roas-faixa) {
  background: rgba(255, 255, 255, 0.07);
}
@media (prefers-reduced-motion: reduce) {
  .aq-cel-barra > span {
    transition: none;
  }
}
</style>
