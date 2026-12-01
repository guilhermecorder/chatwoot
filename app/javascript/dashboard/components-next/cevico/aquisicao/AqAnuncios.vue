<script setup>
// 🧭 item 446 → 448 — ANÚNCIOS (análise de criativo, Meta), sanfona do
// Detalhe por fonte. A tabela larga virou um RANKING de cartões à
// esquerda: posição, miniatura, nome (até 2 linhas, o inteiro no title),
// AGENDAMENTOS grande com a barra contra o que mais agendou e os números
// que têm valor (investido, custo por agendamento, CTR, gancho, retenção,
// leads, cirurgias). A pílula na faixa ordena (Agendamentos, Custo por
// agend., CTR, Gancho). Anúncio sem verba e sem resultado fica escondido.
// À direita, o anúncio ESCOLHIDO (a parte que ele gostou): miniatura
// grande, os anéis do gancho e da retenção, os números e a curva de
// retenção do vídeo (por segundo quando a Meta manda; senão 3s · 25% · 50%
// · 75% · 100%; sem 2 pontos, uma frase no lugar). "Central de Criativos"
// leva à análise que já existe (gancho, corpo e CTA).
import { ref, computed, watch } from 'vue';
import P3Anel from 'dashboard/components-next/cevico/painel3/P3Anel.vue';
import AqSecao from './AqSecao.vue';
import AqLinhas from './AqLinhas.vue';
import {
  CAMPOS_ANUNCIO,
  RANKINGS,
  anuncioInicial,
  cartoesDaLista,
  criteriosUteis,
  curvaDoAnuncio,
  formatarNumero,
  formatarTaxa,
  metricasDoItem,
  serieDesenhavel,
} from 'dashboard/helper/cevicoAquisicao';

const props = defineProps({
  anuncios: { type: Array, default: () => [] },
  // { key, label, cor, icone }
  fonte: { type: Object, required: true },
});

const LIMITE = 6;
const criterio = ref(RANKINGS[0].key);
const mostrarTudo = ref(false);
const verTodos = ref(false);

const criterios = computed(() => criteriosUteis(RANKINGS, props.anuncios));
const criterioOk = computed(() =>
  criterios.value.some(c => c.key === criterio.value)
    ? criterio.value
    : criterios.value[0].key
);
const lista = computed(() =>
  cartoesDaLista(props.anuncios, {
    criterio: criterioOk.value,
    criterios: RANKINGS,
    campos: CAMPOS_ANUNCIO,
    mostrarTudo: mostrarTudo.value,
  })
);
const visiveis = computed(() =>
  verTodos.value ? lista.value.cartoes : lista.value.cartoes.slice(0, LIMITE)
);
const resto = computed(() => lista.value.cartoes.length - LIMITE);

// o escolhido: abre no que mais agendou (entre os que aparecem)
const escolhido = ref(null);
const inicial = () => {
  verTodos.value = false;
  mostrarTudo.value = false;
  const a = anuncioInicial(lista.value.cartoes.map(c => c.item));
  escolhido.value = a ? (a.id ?? a.nome) : null;
};
watch(() => props.anuncios, inicial, { immediate: true });
const alvoCartao = computed(
  () => lista.value.cartoes.find(c => c.key === escolhido.value) || null
);
const alvo = computed(() => alvoCartao.value?.item || null);

// miniaturas da Meta vencem: a que não carregar vira o ícone
const quebradas = ref(new Set());
const quebrou = k => {
  quebradas.value = new Set([...quebradas.value, k]);
};
const temFoto = c => c?.item?.miniatura && !quebradas.value.has(c.key);
const iconeFormato = a =>
  a?.formato === 'video' ? 'i-lucide-clapperboard' : 'i-lucide-image';

const num = v =>
  v === null || v === undefined || Number.isNaN(Number(v)) ? null : Number(v);
const aneis = computed(() =>
  [
    { key: 'gancho', rotulo: 'Gancho', pct: num(alvo.value?.gancho) },
    {
      key: 'retencao',
      rotulo: 'Retenção média',
      pct: num(alvo.value?.retencao_media),
    },
  ].filter(a => a.pct !== null && a.pct > 0)
);
const numerosAlvo = computed(() =>
  alvo.value
    ? metricasDoItem(
        alvo.value,
        CAMPOS_ANUNCIO.filter(
          c => !['gancho', 'retencao_media'].includes(c.key)
        )
      )
    : []
);
const curva = computed(() => {
  const c = curvaDoAnuncio(alvo.value);
  return {
    ok: serieDesenhavel(c.values),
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
const plural = n => (n === 1 ? 'agendamento' : 'agendamentos');
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <AqSecao
    id="anuncios"
    :nivel="3"
    titulo="Anúncios"
    subtitulo="Os criativos que mais agendaram."
    icone="i-lucide-clapperboard"
  >
    <template #acoes>
      <div
        v-if="criterios.length > 1"
        class="p3-seg aq-seg-mini"
        role="group"
        aria-label="Ordenar por"
      >
        <button
          v-for="c in criterios"
          :key="c.key"
          type="button"
          class="p3-seg-item"
          :aria-pressed="criterioOk === c.key"
          @click="criterio = c.key"
        >
          {{ c.label }}
        </button>
      </div>
      <router-link
        :to="{ name: 'creatives_reports' }"
        class="p3-botao"
        title="Abrir na Central de Criativos"
      >
        <span class="i-lucide-external-link" aria-hidden="true" />
        Criativos
      </router-link>
    </template>

    <p v-if="!lista.cartoes.length" class="aq-vazio">
      <span class="i-lucide-inbox" aria-hidden="true" />
      Nenhum anúncio rodou no período.
    </p>
    <div v-else class="p3-duo p3-duo-3-2 aq-an-duo">
      <div class="min-w-0">
        <ol class="aq-itens aq-itens-um" :style="{ '--aq-c': fonte.cor }">
          <li v-for="c in visiveis" :key="c.key">
            <button
              type="button"
              class="aq-it aq-an-it"
              :class="{ 'aq-it-on': escolhido === c.key }"
              :aria-pressed="escolhido === c.key"
              @click="escolhido = c.key"
            >
              <span class="aq-an-linha">
                <span
                  class="aq-it-pos"
                  :class="{ 'aq-it-pos-1': c.posicao === 1 }"
                >
                  {{ c.posicao }}
                </span>
                <img
                  v-if="temFoto(c)"
                  :src="c.item.miniatura"
                  alt=""
                  loading="lazy"
                  class="aq-an-foto"
                  @error="quebrou(c.key)"
                />
                <span v-else class="aq-an-foto aq-an-sem" aria-hidden="true">
                  <span :class="iconeFormato(c.item)" />
                </span>
                <span class="aq-an-textos">
                  <span class="aq-it-nome" :title="c.nome">{{ c.nome }}</span>
                  <small
                    v-if="c.item.campanha"
                    class="aq-an-camp"
                    :title="c.item.campanha"
                  >
                    {{ c.item.campanha }}
                  </small>
                </span>
                <span class="aq-it-ag aq-an-ag">
                  <b>{{ formatarNumero(c.agendaram) }}</b>
                  <small>{{ plural(c.agendaram) }}</small>
                </span>
              </span>
              <span class="aq-it-trilho" aria-hidden="true">
                <span :style="{ width: `${c.barra}%` }" />
              </span>
              <span v-if="c.metricas.length" class="aq-it-nums">
                <span
                  v-for="m in c.metricas"
                  :key="m.key"
                  class="aq-it-num"
                  :class="{
                    'aq-it-num-chave': m.chave,
                    'aq-it-num-foco': m.foco,
                  }"
                >
                  <small>{{ m.label }}</small>
                  <b>{{ m.texto }}</b>
                </span>
              </span>
            </button>
          </li>
        </ol>
        <div
          v-if="resto > 0 || lista.escondidos"
          class="flex flex-wrap items-center gap-2 mt-3"
        >
          <button
            v-if="resto > 0"
            type="button"
            class="p3-botao"
            :aria-expanded="verTodos"
            @click="verTodos = !verTodos"
          >
            <span
              :class="
                verTodos ? 'i-lucide-chevron-up' : 'i-lucide-chevron-down'
              "
              aria-hidden="true"
            />
            {{ verTodos ? 'Ver menos' : `Ver todos (+${resto})` }}
          </button>
          <button
            v-if="lista.escondidos"
            type="button"
            class="p3-botao"
            :aria-pressed="mostrarTudo"
            @click="mostrarTudo = !mostrarTudo"
          >
            <span
              :class="mostrarTudo ? 'i-lucide-eye-off' : 'i-lucide-eye'"
              aria-hidden="true"
            />
            {{
              mostrarTudo
                ? 'Esconder sem resultado'
                : `Mostrar sem resultado (${lista.escondidos})`
            }}
          </button>
        </div>
      </div>

      <!-- o anúncio escolhido -->
      <section
        v-if="alvoCartao"
        class="p3-vidro aq-an-alvo"
        :style="{ '--aq-c': fonte.cor }"
        aria-live="polite"
        aria-label="Anúncio escolhido"
      >
        <div class="aq-an-alvo-cab">
          <img
            v-if="temFoto(alvoCartao)"
            :src="alvo.miniatura"
            alt=""
            class="aq-an-foto aq-an-foto-g"
            @error="quebrou(alvoCartao.key)"
          />
          <span
            v-else
            class="aq-an-foto aq-an-foto-g aq-an-sem"
            aria-hidden="true"
          >
            <span :class="iconeFormato(alvo)" />
          </span>
          <span class="aq-an-textos">
            <span class="aq-an-alvo-nome" :title="alvoCartao.nome">
              {{ alvoCartao.nome }}
            </span>
            <small v-if="alvo.campanha" class="aq-an-camp">
              {{ alvo.campanha }}
            </small>
          </span>
        </div>
        <div class="aq-an-alvo-ag">
          <span class="aq-rot">
            <span class="i-lucide-calendar-check" aria-hidden="true" />
            Agendamentos
          </span>
          <b>{{ formatarNumero(alvoCartao.agendaram) }}</b>
        </div>
        <div v-if="aneis.length" class="aq-an-aneis">
          <P3Anel
            v-for="a in aneis"
            :key="a.key"
            :pct="a.pct"
            :tamanho="92"
            :rotulo="a.rotulo"
          />
        </div>
        <dl v-if="numerosAlvo.length" class="aq-an-nums">
          <div
            v-for="n in numerosAlvo"
            :key="n.key"
            class="aq-tile"
            :class="{ 'aq-tile-chave': n.chave }"
          >
            <dt class="aq-rot">{{ n.label }}</dt>
            <dd class="aq-tile-num">{{ n.texto }}</dd>
          </div>
        </dl>
        <div class="flex flex-col gap-2">
          <h4 class="aq-an-h4">
            <span class="i-lucide-activity" aria-hidden="true" />
            Curva de retenção
          </h4>
          <AqLinhas
            v-if="curva.ok"
            :series="curva.series"
            :labels="curva.labels"
            escala="comum"
            :teto="100"
            :altura="160"
            descricao="Quanto do público segue assistindo o vídeo"
          />
          <p v-else class="aq-mudo m-0">
            Sem curva: anúncio de imagem ou sem dados.
          </p>
        </div>
      </section>
    </div>
  </AqSecao>
</template>

<style scoped>
.aq-an-duo {
  align-items: start;
}
.aq-an-linha {
  display: flex;
  align-items: center;
  gap: 10px;
  min-width: 0;
}
.aq-an-foto {
  flex: none;
  width: 48px;
  height: 48px;
  border-radius: 12px;
  object-fit: cover;
  background: rgb(var(--p3-azul-rgb) / 0.08);
  border: 1px solid rgb(var(--p3-azul-rgb) / 0.14);
}
.aq-an-foto-g {
  width: 72px;
  height: 72px;
  border-radius: 18px;
}
.aq-an-sem {
  display: inline-grid;
  place-items: center;
  font-size: 1.1rem;
  color: var(--p3-tinta-2);
}
.aq-an-textos {
  display: flex;
  flex: 1;
  flex-direction: column;
  gap: 2px;
  min-width: 0;
}
.aq-an-camp {
  overflow: hidden;
  font-size: 0.72rem;
  font-weight: 600;
  white-space: nowrap;
  text-overflow: ellipsis;
  color: var(--p3-tinta-2);
}
.aq-an-ag {
  flex: none;
  align-items: flex-end;
  text-align: right;
}

/* o escolhido (fica parado ao lado no computador) */
.cv-page.p3 .p3-vidro.aq-an-alvo {
  display: flex;
  flex-direction: column;
  gap: 16px;
  min-width: 0;
  padding: 20px;
  border-radius: 24px;
  border-top: 4px solid var(--aq-c);
}
@media (min-width: 1024px) {
  .cv-page.p3 .p3-vidro.aq-an-alvo {
    position: sticky;
    top: 16px;
  }
}
.aq-an-alvo-cab {
  display: flex;
  align-items: center;
  gap: 12px;
  min-width: 0;
}
.aq-an-alvo-nome {
  font-size: 1rem;
  font-weight: 800;
  line-height: 1.25;
  overflow-wrap: anywhere;
  color: var(--p3-tinta);
}
.aq-an-alvo-ag {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  gap: 12px;
  padding: 12px 14px;
  border-radius: 16px;
  background: color-mix(in srgb, var(--aq-c) 10%, transparent);
  border: 1px solid color-mix(in srgb, var(--aq-c) 30%, transparent);
}
.aq-an-alvo-ag b {
  font-size: 2rem;
  font-weight: 800;
  line-height: 1;
  font-variant-numeric: tabular-nums;
  color: var(--p3-tinta);
}
.aq-an-aneis {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-around;
  gap: 16px;
}
.aq-an-nums {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(min(100%, 104px), 1fr));
  gap: 8px;
  margin: 0;
}
.aq-an-h4 {
  display: flex;
  align-items: center;
  gap: 8px;
  margin: 0;
  font-size: 0.86rem;
  font-weight: 800;
  color: var(--p3-tinta);
}
:global(.dark .aq-an-alvo-ag) {
  background: color-mix(in srgb, var(--aq-c) 18%, transparent);
  border-color: color-mix(in srgb, var(--aq-c) 45%, transparent);
}
</style>
