<script setup>
// 🧊 item 438 — MACROINDICADORES do Meu Painel 3: o resumo para bater o olho.
// 📊 retorno dele de 30/11 ("pequenos gráficos, dashboards, gráfico de
// linha, coisa para ter noção mesmo"): cada cartão é um pequeno painel, com o
// mínimo de palavras, em três zonas (empilham na tela estreita).
// 💎 item 442: anel e donut com gradiente e vidro (P3Anel, P3Donut).
// 🔗 item 451 (02/12, ele: barra horizontal "eu odeio… só ocupa espaço… no
// máximo 5% das vezes"; "menos número solto e mais gráfico"; "subiu X%…
// isso não me interessa"): ZERO barra deitada.
//   1. a taxa grande num ANEL, com o "antes" discreto (sem seta);
//   2. UM gráfico de linha com eixo e escala e CHIPS para ele escolher o
//      indicador, o total do escolhido em destaque e os anéis pequenos da
//      conversão entre as etapas (P3LinhaEscolha). Os números são os MESMOS
//      dos blocos de cima (montarMacro lê montarBloco);
//   3. o dinheiro sem barras: "Quanto gastamos" (rosca), custo por lead por
//      canal e "Quanto custou cada" em quadradinhos com número e respiro, e o
//      retorno com investido e faturado em quadradinhos.
// A zona 3 é o ÚNICO lugar do Painel 3 com valor em R$ (GET
// crm/acquisition_cost): só aparece com o nó `cifrao` (podeVerDinheiro).
// Quem não vê dinheiro (ou o Financeiro não respondeu) não vê a zona 3: as
// outras duas ocupam a largura, sem cadeado nem aviso. Embaixo, a satisfação.
import { computed } from 'vue';
import SkeletonPiece from 'dashboard/components-next/cevico/SkeletonPiece.vue';
import {
  montarMacro,
  custosGasto,
  custosPorEtapa,
  formatarDinheiro,
  formatarTaxa,
  fatiasGasto,
  custoPorLeadCanal,
  retornoDoGasto,
  formatarVezes,
} from 'dashboard/helper/cevicoPainel3Funil';
import P3Anel from './P3Anel.vue';
import P3Donut from './P3Donut.vue';
import P3LinhaEscolha from './P3LinhaEscolha.vue';
import P3Satisfacao from './P3Satisfacao.vue';

const props = defineProps({
  journey: { type: Object, default: null },
  // GET crm/acquisition_cost (null = sem permissão, falhou ou carregando)
  custo: { type: Object, default: null },
  custoCarregando: { type: Boolean, default: false },
  podeVerDinheiro: { type: Boolean, default: false },
  // a chavinha de fonte está na CEVICO (o gasto é da CEVICO)
  fonteCevico: { type: Boolean, default: true },
  satisfacao: { type: Object, default: null },
  satisfacaoCarregando: { type: Boolean, default: false },
});

const TITULO_CUSTOS = {
  gasto: 'Quanto gastamos',
  porEtapa: 'Quanto custou cada',
};
const ROTULO_CUSTO = {
  por_lead: 'Por lead',
  por_agendamento: 'Por agendamento',
  por_cirurgia: 'Por cirurgia',
};
const dinheiro = v => formatarDinheiro(v);

const paineis = computed(() =>
  montarMacro(props.journey).map(m => {
    const custos =
      m.custos === 'gasto'
        ? custosGasto(props.custo)
        : custosPorEtapa(props.custo, props.journey, {
            fonteCevico: props.fonteCevico,
          });
    const porLead =
      m.custos === 'gasto' ? custoPorLeadCanal(props.custo) : null;
    return {
      ...m,
      antes:
        m.principal.anterior === null ? '' : formatarTaxa(m.principal.anterior),
      custosDados: custos,
      custosTitulo: TITULO_CUSTOS[m.custos],
      fatias: m.custos === 'gasto' ? fatiasGasto(custos) : [],
      // quadradinhos do "Quanto custou cada"
      custoCada:
        m.custos === 'porEtapa' && custos
          ? custos.itens.map(i => ({
              ...i,
              rotulo: ROTULO_CUSTO[i.chave] || i.rotulo,
            }))
          : [],
      // custo por lead de cada canal + a média, em quadradinhos
      porLead: porLead
        ? [
            ...porLead.itens,
            ...(porLead.media === null
              ? []
              : [
                  {
                    chave: 'media',
                    rotulo: 'Média',
                    valor: porLead.media,
                    titulo: 'Google + Meta ÷ leads dos anúncios no período.',
                    destaque: true,
                  },
                ]),
          ]
        : null,
      retorno: m.custos === 'porEtapa' ? retornoDoGasto(props.custo) : null,
      // a zona aparece carregando ou com dados; falhou = some
      comCustos: props.podeVerDinheiro && (props.custoCarregando || !!custos),
    };
  })
);
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <div class="p3n-macro p3g-macro">
    <h2 class="p3-titulo p3n-macro-titulo">
      Macroindicadores
      <span class="p3-l2">O resumo para bater o olho.</span>
    </h2>

    <section
      v-for="m in paineis"
      :key="m.key"
      class="p3-vidro p3-vidro-pad"
      :aria-labelledby="`p3n-macro-${m.key}`"
    >
      <h3 :id="`p3n-macro-${m.key}`" class="p3-h3 p3n-macro-h">
        {{ m.titulo }}
      </h3>
      <div class="p3g-grade" :class="{ 'p3g-grade-custos': m.comCustos }">
        <!-- 1. a taxa grande, num anel -->
        <div class="p3g-zona p3g-zona-anel" :title="m.nota">
          <P3Anel
            :pct="m.principal.atual"
            :rotulo="m.principal.frase"
            :antes="m.antes"
            vazio="Sem base ainda"
            :tamanho="136"
            :espessura="13"
          />
        </div>

        <!-- 2. a linha com chips + os anéis de conversão -->
        <div class="p3g-zona">
          <P3LinhaEscolha
            :linhas="m.linhas"
            :padrao="m.linhaPadrao || ''"
            :aneis="m.aneis"
            :journey="journey"
            :rotulo="`Indicador: ${m.titulo}`"
          />
        </div>

        <!-- 3. o dinheiro (só para quem vê dinheiro) -->
        <div v-if="m.comCustos" class="p3g-zona p3g-zona-custos">
          <h4 class="p3-rotulo p3g-h4">{{ m.custosTitulo }}</h4>
          <template v-if="m.custosDados">
            <div v-if="m.custos === 'gasto'" class="p3g-gasto">
              <P3Donut
                :slices="m.fatias"
                :size="140"
                :thickness="16"
                :format="dinheiro"
                unit="no período"
                empty-text="Sem gasto no período"
              />
            </div>
            <ul v-else class="p3-quads">
              <li
                v-for="c in m.custoCada"
                :key="c.chave"
                class="p3-quad"
                :title="c.titulo"
              >
                <span class="p3-quad-rot">{{ c.rotulo }}</span>
                <b class="p3-quad-num">{{ dinheiro(c.valor) }}</b>
              </li>
            </ul>

            <!-- custo por lead de cada canal -->
            <div v-if="m.porLead" class="p3g-extra">
              <h4 class="p3-rotulo p3g-h4">Custo por lead</h4>
              <ul class="p3-quads">
                <li
                  v-for="c in m.porLead"
                  :key="c.chave"
                  class="p3-quad"
                  :class="{ 'p3-quad-forte': c.destaque }"
                  :title="c.titulo"
                >
                  <span class="p3-quad-rot">{{ c.rotulo }}</span>
                  <b class="p3-quad-num">{{ dinheiro(c.valor) }}</b>
                </li>
              </ul>
            </div>

            <!-- o retorno: faturado ÷ investido -->
            <div v-if="m.retorno" class="p3g-extra">
              <h4 class="p3-rotulo p3g-h4">Retorno</h4>
              <ul class="p3-quads">
                <li
                  class="p3-quad p3-quad-forte"
                  title="Receita das cirurgias do período ÷ gasto total (o retorno do Financeiro)."
                >
                  <span class="p3-quad-rot">Cada R$ 1 voltou</span>
                  <b class="p3-quad-num">
                    {{ formatarVezes(m.retorno.retorno) }}
                  </b>
                </li>
                <li
                  class="p3-quad"
                  title="Google + Meta + WhatsApp + IA no período."
                >
                  <span class="p3-quad-rot">Investido</span>
                  <b class="p3-quad-num">{{ dinheiro(m.retorno.investido) }}</b>
                </li>
                <li
                  class="p3-quad"
                  title="Receita das cirurgias do período, sem parceiros (a mesma do Financeiro)."
                >
                  <span class="p3-quad-rot">Faturado</span>
                  <b class="p3-quad-num">{{ dinheiro(m.retorno.faturado) }}</b>
                </li>
              </ul>
            </div>
          </template>
          <div v-else class="p3g-esqueleto">
            <SkeletonPiece variant="block" class="p3g-esqueleto-roda" />
            <SkeletonPiece v-for="i in 3" :key="i" variant="line" :order="i" />
          </div>
        </div>
      </div>
    </section>

    <P3Satisfacao :dados="satisfacao" :carregando="satisfacaoCarregando" />
  </div>
</template>

<style scoped>
.p3n-macro {
  display: flex;
  flex-direction: column;
  gap: 24px;
}
.p3-raiz .p3-titulo.p3n-macro-titulo {
  margin: 0 0 4px;
  font-size: clamp(1.3rem, 1rem + 1vw, 1.9rem);
}
.p3n-macro-h {
  margin: 0 0 24px;
}
</style>
