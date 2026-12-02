<script setup>
// 🧭 item 451 (02/12) — o DETALHE do anúncio escolhido (ambiente Anúncios).
// Ele (02/12): o painel da direita "esticava até o fim" da lista de 88
// anúncios. Agora o detalhe tem altura própria (quem o põe ao lado o deixa
// parado com sticky; no celular ele entra logo abaixo do cartão escolhido).
// Dentro: miniatura, nome, AGENDAMENTOS, os anéis do gancho (3 s) e da
// retenção, os quadradinhos com folga, a CURVA de retenção com eixo em
// segundos e escala em %, e embaixo dela a MICROANÁLISE das quedas
// (quedasDaCurva no helper): os 2–3 trechos que mais perdem gente, pintados
// e numerados na própria curva, e uma frase curta.
import { ref, computed, watch } from 'vue';
import P3Anel from 'dashboard/components-next/cevico/painel3/P3Anel.vue';
import AqLinhas from './AqLinhas.vue';
import {
  CAMPOS_ANUNCIO_DETALHE,
  curvaDoAnuncio,
  formatarNumero,
  formatarTaxa,
  metricasDoItem,
  quedasDaCurva,
  serieDesenhavel,
} from 'dashboard/helper/cevicoAquisicao';

const props = defineProps({
  // o anúncio (já com taxa_agendamento e ctr_link: anunciosCampeoes)
  anuncio: { type: Object, required: true },
  // { key, label, cor, icone }
  fonte: { type: Object, required: true },
  medalha: { type: Number, default: null },
});

const num = v =>
  v === null || v === undefined || Number.isNaN(Number(v)) ? null : Number(v);

// miniatura da Meta vence: a que não carregar vira o ícone
const quebrada = ref(false);
watch(
  () => props.anuncio?.miniatura,
  () => {
    quebrada.value = false;
  }
);
const iconeFormato = computed(() =>
  props.anuncio?.formato === 'video'
    ? 'i-lucide-clapperboard'
    : 'i-lucide-image'
);

const aneis = computed(() =>
  [
    { key: 'gancho', rotulo: 'Gancho (3 s)', pct: num(props.anuncio?.gancho) },
    {
      key: 'retencao',
      rotulo: 'Retenção média',
      pct: num(props.anuncio?.retencao_media),
    },
  ].filter(a => a.pct !== null && a.pct > 0)
);
const numeros = computed(() =>
  metricasDoItem(props.anuncio, CAMPOS_ANUNCIO_DETALHE)
);

const curva = computed(() => curvaDoAnuncio(props.anuncio));
const quedas = computed(() => quedasDaCurva(curva.value));
const temCurva = computed(() => serieDesenhavel(curva.value.values));
const series = computed(() => [
  {
    key: 'retencao',
    label: 'Assistindo',
    values: curva.value.values,
    cor: props.fonte.cor,
    format: formatarTaxa,
    eixo: 'esq',
  },
]);
const faixas = computed(() =>
  quedas.value.trechos.map(t => ({ de: t.de, ate: t.ate }))
);
const agendaram = computed(() => num(props.anuncio?.agendaram) ?? 0);
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <section
    class="p3-vidro aq-ad"
    :style="{ '--aq-c': fonte.cor }"
    aria-live="polite"
    aria-label="Anúncio escolhido"
  >
    <div class="aq-ad-cab">
      <img
        v-if="anuncio.miniatura && !quebrada"
        :src="anuncio.miniatura"
        alt=""
        class="aq-ad-foto"
        @error="quebrada = true"
      />
      <span v-else class="aq-ad-foto aq-ad-sem" aria-hidden="true">
        <span :class="iconeFormato" />
      </span>
      <span class="aq-ad-textos">
        <span
          v-if="medalha"
          class="aq-medalha"
          :class="`aq-medalha-${medalha}`"
        >
          <span class="i-lucide-medal" aria-hidden="true" />
          {{ medalha }}º
        </span>
        <span class="aq-ad-nome" :title="anuncio.nome">
          {{ anuncio.nome || '—' }}
        </span>
        <small v-if="anuncio.campanha" class="aq-ad-camp">
          {{ anuncio.campanha }}
        </small>
      </span>
    </div>

    <div class="aq-ad-ag">
      <span class="aq-rot">
        <span class="i-lucide-calendar-check" aria-hidden="true" />
        Agendamentos
      </span>
      <b>{{ formatarNumero(agendaram) }}</b>
    </div>

    <div v-if="aneis.length" class="aq-ad-aneis">
      <P3Anel
        v-for="a in aneis"
        :key="a.key"
        :pct="a.pct"
        :tamanho="92"
        :rotulo="a.rotulo"
      />
    </div>

    <dl v-if="numeros.length" class="aq-qs aq-ad-nums">
      <div
        v-for="n in numeros"
        :key="n.key"
        class="aq-q aq-q-p"
        :class="{ 'aq-q-chave': n.chave }"
      >
        <dt class="aq-q-rot">{{ n.label }}</dt>
        <dd class="aq-q-num">{{ n.texto }}</dd>
      </div>
    </dl>

    <div class="aq-ad-curva">
      <h4 class="aq-ad-h4">
        <span class="i-lucide-activity" aria-hidden="true" />
        Curva de retenção
      </h4>
      <template v-if="temCurva">
        <AqLinhas
          :series="series"
          :labels="curva.labels"
          escala="eixos"
          :teto="100"
          :marcas="5"
          :altura="200"
          :legenda="false"
          :faixas="faixas"
          descricao="Quanto do público segue assistindo, segundo a segundo"
        />
        <p v-if="quedas.frase" class="aq-ad-frase">
          <span class="i-lucide-lightbulb flex-none" aria-hidden="true" />
          {{ quedas.frase }}
        </p>
        <ol v-if="quedas.trechos.length" class="aq-ad-quedas">
          <li v-for="(t, i) in quedas.trechos" :key="`${t.de}-${t.ate}`">
            <span class="aq-ad-quedas-n" aria-hidden="true">{{ i + 1 }}</span>
            <span class="aq-ad-quedas-rot">{{ t.rotulo }}</span>
            <b>{{ t.texto }}</b>
          </li>
        </ol>
      </template>
      <p v-else class="aq-mudo m-0">
        Sem curva: anúncio de imagem ou sem dados.
      </p>
    </div>
  </section>
</template>

<style scoped>
.cv-page.p3 .p3-vidro.aq-ad {
  display: flex;
  flex-direction: column;
  gap: 18px;
  min-width: 0;
  padding: 20px;
  border-radius: 24px;
  border-top: 4px solid var(--aq-c);
}
@media (max-width: 479px) {
  .cv-page.p3 .p3-vidro.aq-ad {
    padding: 16px 12px;
  }
}
.aq-ad-cab {
  display: flex;
  align-items: center;
  gap: 14px;
  min-width: 0;
}
.aq-ad-foto {
  flex: none;
  width: 76px;
  height: 76px;
  border-radius: 18px;
  object-fit: cover;
  background: rgb(var(--p3-azul-rgb) / 0.08);
  border: 1px solid rgb(var(--p3-azul-rgb) / 0.14);
}
.aq-ad-sem {
  display: inline-grid;
  place-items: center;
  font-size: 1.3rem;
  color: var(--p3-tinta-2);
}
.aq-ad-textos {
  display: flex;
  flex: 1;
  flex-direction: column;
  align-items: flex-start;
  gap: 4px;
  min-width: 0;
}
.aq-ad-nome {
  display: -webkit-box;
  overflow: hidden;
  font-size: 1rem;
  font-weight: 800;
  line-height: 1.25;
  overflow-wrap: anywhere;
  color: var(--p3-tinta);
  -webkit-line-clamp: 3;
  -webkit-box-orient: vertical;
}
.aq-ad-camp {
  max-width: 100%;
  overflow: hidden;
  font-size: 0.74rem;
  font-weight: 600;
  white-space: nowrap;
  text-overflow: ellipsis;
  color: var(--p3-tinta-2);
}
.aq-ad-ag {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  gap: 12px;
  padding: 14px 16px;
  border-radius: 18px;
  background: color-mix(in srgb, var(--aq-c) 10%, transparent);
  border: 1px solid color-mix(in srgb, var(--aq-c) 30%, transparent);
}
.aq-ad-ag b {
  font-size: 2.1rem;
  font-weight: 800;
  line-height: 1;
  font-variant-numeric: tabular-nums;
  color: var(--p3-tinta);
}
.aq-ad-aneis {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-around;
  gap: 16px;
}
.aq-ad-curva {
  display: flex;
  flex-direction: column;
  gap: 12px;
  min-width: 0;
}
.aq-ad-h4 {
  display: flex;
  align-items: center;
  gap: 8px;
  margin: 0;
  font-size: 0.9rem;
  font-weight: 800;
  color: var(--p3-tinta);
}
.aq-ad-frase {
  display: flex;
  align-items: flex-start;
  gap: 8px;
  margin: 0;
  padding: 10px 12px;
  border-radius: 14px;
  font-size: 0.84rem;
  font-weight: 700;
  line-height: 1.4;
  color: var(--p3-tinta);
  background: color-mix(in srgb, var(--aq-c) 9%, transparent);
}
.aq-ad-quedas {
  display: flex;
  flex-direction: column;
  gap: 6px;
  margin: 0;
  padding: 0;
  list-style: none;
}
.aq-ad-quedas li {
  display: flex;
  align-items: center;
  gap: 10px;
  font-size: 0.8rem;
  font-weight: 600;
  color: var(--p3-tinta-2);
}
.aq-ad-quedas b {
  margin-left: auto;
  font-weight: 800;
  font-variant-numeric: tabular-nums;
  white-space: nowrap;
  color: var(--p3-tinta);
}
.aq-ad-quedas-n {
  display: inline-grid;
  flex: none;
  place-items: center;
  width: 20px;
  height: 20px;
  border-radius: 9999px;
  font-size: 0.7rem;
  font-weight: 800;
  color: #fff;
  background: var(--aq-c);
}
:global(.dark .aq-ad-ag) {
  background: color-mix(in srgb, var(--aq-c) 18%, transparent);
  border-color: color-mix(in srgb, var(--aq-c) 45%, transparent);
}
:global(.dark .aq-ad-frase) {
  background: color-mix(in srgb, var(--aq-c) 20%, transparent);
}
:global(.dark .aq-ad-camp),
:global(.dark .aq-ad-quedas li) {
  color: #cbd5e1;
}
</style>
