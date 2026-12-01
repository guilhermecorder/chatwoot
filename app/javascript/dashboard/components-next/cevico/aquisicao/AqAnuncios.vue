<script setup>
// 🧭 item 446 — RESULTADO POR ANÚNCIO (análise de criativo, Meta).
// Dados à esquerda: miniatura + nome, investido, CTR, gancho (quantos
// pararam nos 3 primeiros segundos), retenção média, leads, agendamentos e
// custo por agendamento. Gráficos à direita, do anúncio ESCOLHIDO: os anéis
// do gancho e da retenção, a curva de retenção do vídeo (por segundo quando
// a Meta manda; senão 3s · 25% · 50% · 75% · 100%) e o ranking dos
// anúncios pelo critério da pílula. Tocar num anúncio (tabela ou barra)
// troca o escolhido. "Abrir na Central de Criativos" leva à análise que já
// existe (gancho, corpo e CTA).
import { ref, computed, watch } from 'vue';
import P3Anel from 'dashboard/components-next/cevico/painel3/P3Anel.vue';
import AqTabela from './AqTabela.vue';
import AqBarras from './AqBarras.vue';
import AqLinhas from './AqLinhas.vue';
import {
  CAMPOS_ANUNCIO,
  RANKINGS,
  anuncioInicial,
  camposVisiveis,
  curvaDoAnuncio,
  formatarDinheiro,
  formatarNumero,
  formatarTaxa,
  ranking,
} from 'dashboard/helper/cevicoAquisicao';

const props = defineProps({
  anuncios: { type: Array, default: () => [] },
  // { key, label, cor, icone }
  fonte: { type: Object, required: true },
});

const chave = a => a.id ?? a.nome;
const escolhido = ref(null);
const inicial = () => {
  const a = anuncioInicial(props.anuncios);
  escolhido.value = a ? chave(a) : null;
};
watch(() => props.anuncios, inicial, { immediate: true });

const alvo = computed(
  () => props.anuncios.find(a => chave(a) === escolhido.value) || null
);
const campos = computed(() => camposVisiveis(CAMPOS_ANUNCIO, props.anuncios));

// miniaturas da Meta vencem: a que não carregar vira o ícone
const quebradas = ref(new Set());
const quebrou = a => {
  quebradas.value = new Set([...quebradas.value, chave(a)]);
};
const temFoto = a => a?.miniatura && !quebradas.value.has(chave(a));

const curva = computed(() => {
  const c = curvaDoAnuncio(alvo.value);
  return {
    labels: c.labels,
    series: [
      {
        key: 'retencao',
        label: 'Assistindo',
        values: c.values,
        cor: props.fonte.cor,
        format: formatarTaxa,
      },
    ],
  };
});

const num = v =>
  v === null || v === undefined || Number.isNaN(Number(v)) ? null : Number(v);
const numerosAlvo = computed(() => {
  const a = alvo.value || {};
  return [
    { key: 'ctr', rotulo: 'CTR', texto: formatarTaxa(a.ctr_link) },
    { key: 'leads', rotulo: 'Leads', texto: formatarNumero(a.leads) },
    { key: 'ag', rotulo: 'Agendam.', texto: formatarNumero(a.agendaram) },
    {
      key: 'custo',
      rotulo: 'Custo/agend.',
      texto: formatarDinheiro(a.custo_agendamento),
    },
  ];
});

const criterio = ref(RANKINGS[0].key);
const barras = computed(() =>
  ranking(props.anuncios, criterio.value, props.fonte.cor)
);
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <section class="aq-bloco" aria-label="Resultado por anúncio">
    <div class="aq-bloco-topo">
      <h3 class="p3-h3 aq-bloco-titulo">
        <span class="i-lucide-clapperboard" aria-hidden="true" />
        Resultado por anúncio
      </h3>
      <router-link :to="{ name: 'creatives_reports' }" class="p3-botao">
        <span class="i-lucide-external-link" aria-hidden="true" />
        Abrir na Central de Criativos
      </router-link>
    </div>
    <p v-if="!anuncios.length" class="p3-vidro p3-vidro-pad p3-sub m-0">
      Nenhum anúncio rodou no período.
    </p>
    <div v-else class="p3-duo p3-duo-3-2">
      <div class="p3-vidro aq-bloco-tabela">
        <AqTabela
          :campos="campos"
          :linhas="anuncios"
          rotulo-nome="Anúncio"
          :escolhido="escolhido"
          descricao="Resultado por anúncio"
          @escolher="k => (escolhido = k)"
        >
          <template #nome="{ linha }">
            <span class="aq-ad">
              <img
                v-if="temFoto(linha)"
                :src="linha.miniatura"
                alt=""
                loading="lazy"
                class="aq-ad-foto"
                @error="quebrou(linha)"
              />
              <span v-else class="aq-ad-foto aq-ad-sem" aria-hidden="true">
                <span
                  :class="
                    linha.formato === 'video'
                      ? 'i-lucide-clapperboard'
                      : 'i-lucide-image'
                  "
                />
              </span>
              <span class="aq-ad-nome">
                {{ linha.nome || '—' }}
                <small v-if="linha.campanha">{{ linha.campanha }}</small>
              </span>
            </span>
          </template>
        </AqTabela>
      </div>

      <div class="flex min-w-0 flex-col gap-5">
        <!-- o anúncio escolhido -->
        <section
          v-if="alvo"
          class="p3-vidro p3-vidro-pad flex flex-col gap-4"
          aria-live="polite"
        >
          <div class="aq-ad aq-ad-grande">
            <img
              v-if="temFoto(alvo)"
              :src="alvo.miniatura"
              alt=""
              class="aq-ad-foto"
              @error="quebrou(alvo)"
            />
            <span v-else class="aq-ad-foto aq-ad-sem" aria-hidden="true">
              <span class="i-lucide-clapperboard" />
            </span>
            <span class="aq-ad-nome">
              {{ alvo.nome || '—' }}
              <small v-if="alvo.campanha">{{ alvo.campanha }}</small>
            </span>
          </div>
          <div class="aq-aneis">
            <P3Anel
              :pct="num(alvo.gancho)"
              :tamanho="88"
              rotulo="Gancho"
              vazio="—"
            />
            <P3Anel
              :pct="num(alvo.retencao_media)"
              :tamanho="88"
              rotulo="Retenção média"
              vazio="—"
            />
          </div>
          <dl class="aq-ad-nums">
            <div v-for="n in numerosAlvo" :key="n.key">
              <dt class="p3-rotulo">{{ n.rotulo }}</dt>
              <dd>{{ n.texto }}</dd>
            </div>
          </dl>
          <div class="flex flex-col gap-2">
            <h4 class="p3-rotulo m-0 inline-flex items-center gap-1.5">
              <span class="i-lucide-activity" aria-hidden="true" />
              Curva de retenção
            </h4>
            <AqLinhas
              :series="curva.series"
              :labels="curva.labels"
              escala="comum"
              :teto="100"
              :altura="150"
              vazio="sem curva (anúncio de imagem ou sem dados)"
              descricao="Quanto do público segue assistindo o vídeo"
            />
          </div>
        </section>

        <!-- ranking -->
        <section class="p3-vidro p3-vidro-pad flex flex-col gap-3">
          <div class="flex flex-wrap items-center justify-between gap-2">
            <h4 class="p3-rotulo m-0 inline-flex items-center gap-1.5">
              <span class="i-lucide-trophy" aria-hidden="true" />
              Ranking
            </h4>
            <div
              class="p3-seg aq-seg-mini"
              role="group"
              aria-label="Ordenar por"
            >
              <button
                v-for="r in RANKINGS"
                :key="r.key"
                type="button"
                class="p3-seg-item"
                :aria-pressed="criterio === r.key"
                @click="criterio = r.key"
              >
                {{ r.label }}
              </button>
            </div>
          </div>
          <AqBarras
            :linhas="barras"
            :escolhido="escolhido"
            clicavel
            vazio="nenhum anúncio neste critério"
            @escolher="k => (escolhido = k)"
          />
        </section>
      </div>
    </div>
  </section>
</template>

<style scoped>
.aq-bloco-topo {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 8px 16px;
  margin-bottom: 12px;
}
.aq-bloco-titulo {
  display: flex;
  align-items: center;
  gap: 8px;
  margin: 0;
}
.cv-page.p3 .p3-vidro.aq-bloco-tabela {
  padding: 6px;
  align-self: start;
}
.aq-ad {
  display: flex;
  align-items: center;
  gap: 10px;
  min-width: 0;
}
.aq-ad-foto {
  flex: none;
  width: 38px;
  height: 38px;
  border-radius: 10px;
  object-fit: cover;
  background: rgb(var(--p3-azul-rgb) / 0.08);
}
.aq-ad-sem {
  display: inline-grid;
  place-items: center;
  color: var(--p3-tinta-2);
}
.aq-ad-nome {
  display: flex;
  flex-direction: column;
  min-width: 0;
  font-weight: 700;
  overflow-wrap: anywhere;
}
.aq-ad-nome small {
  font-size: 0.68rem;
  font-weight: 600;
  color: var(--p3-tinta-2);
}
.aq-ad-grande .aq-ad-foto {
  width: 64px;
  height: 64px;
  border-radius: 16px;
}
.aq-ad-grande .aq-ad-nome {
  font-size: 0.95rem;
}
.aq-aneis {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-around;
  gap: 16px;
}
.aq-ad-nums {
  display: grid;
  grid-template-columns: repeat(4, minmax(0, 1fr));
  gap: 8px;
  margin: 0;
}
.aq-ad-nums > div {
  display: flex;
  flex-direction: column;
  gap: 4px;
  padding: 10px;
  border-radius: 14px;
  background: rgb(var(--p3-azul-rgb) / 0.06);
}
.aq-ad-nums dd {
  margin: 0;
  font-size: 0.95rem;
  font-weight: 800;
  font-variant-numeric: tabular-nums;
  white-space: nowrap;
}
@media (max-width: 479px) {
  .aq-ad-nums {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }
}
.cv-page.p3 .aq-seg-mini .p3-seg-item {
  height: 26px;
  padding: 0 10px;
  font-size: 0.72rem;
}
:global(.dark .aq-ad-nums > div) {
  background: rgba(255, 255, 255, 0.05);
}
</style>
