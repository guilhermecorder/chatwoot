<script setup>
// 🧾 Kit informado na mão (LIFE · 30/11, pedido do Guilherme): "ele abre o painel do outro fornecedor… já vai ter o
// preço também… simplesmente preencher isso: a informação do produto, o preço, e aí ele já calcula tudo na DRE".
// O vendedor cola a descrição do kit (ex.: "12 placas ZN 650 inversor de 7,5K"), confere os campos, digita o preço
// e o kit vira a opção escolhida: o DRE e a proposta saem com ele, igual a um kit cotado pelo sistema.
import { computed, reactive, ref, watch } from 'vue';
import {
  parseKitText,
  manualOption,
  manualKitProblem,
  parseMoney,
  formatMoney as reais,
} from 'dashboard/helper/proposalBuilder';

const props = defineProps({
  podeEditar: { type: Boolean, default: false },
  // kWp que o consumo do cliente pede (para mostrar se o kit cobre)
  potenciaNecessaria: { type: Number, default: 0 },
  tipoInicial: { type: String, default: 'micro' },
});
const emit = defineEmits(['usar']);

const FORNECEDORES = ['AVT', 'Belenergy', 'Cordeiro', 'Bluesun'];
const TIPOS = [
  { id: 'micro', nome: 'Micro inversor' },
  { id: 'string', nome: 'Inversor string' },
];

const texto = ref('');
const kit = reactive({
  fornecedor: '',
  placas: '',
  marca: '',
  watts: '',
  tipo: props.tipoInicial === 'string' ? 'string' : 'micro',
  inversorQtd: 1,
  inversorMarca: '',
  inversorKw: '',
  preco: '',
  frete: '',
});
const outro = ref(false);

// colou a descrição: preenche o que der para ler (o vendedor confere e corrige)
watch(texto, novo => {
  const lido = parseKitText(novo);
  [
    'placas',
    'marca',
    'watts',
    'inversorQtd',
    'inversorMarca',
    'inversorKw',
  ].forEach(campo => {
    if (lido[campo] !== undefined && lido[campo] !== '')
      kit[campo] = lido[campo];
  });
  if (/micro/i.test(novo)) kit.tipo = 'micro';
  else if (/inversor/i.test(novo)) kit.tipo = 'string';
});

const escolherFornecedor = nome => {
  outro.value = false;
  kit.fornecedor = nome;
};
const escolherOutro = () => {
  outro.value = true;
  kit.fornecedor = '';
};

const kwp = computed(
  () =>
    Math.round(((Number(kit.placas) || 0) * (Number(kit.watts) || 0)) / 10) /
    100
);
const cobertura = computed(() =>
  props.potenciaNecessaria > 0 && kwp.value > 0
    ? Math.round((kwp.value / props.potenciaNecessaria) * 100)
    : null
);
const total = computed(() => parseMoney(kit.preco) + parseMoney(kit.frete));
const problema = computed(() => manualKitProblem(kit));

const usar = () => {
  if (problema.value || !props.podeEditar) return;
  emit('usar', manualOption(kit));
};

const TXT = {
  titulo: 'Kit cotado no portal do fornecedor',
  sub: 'Cotou no portal da AVT, Belenergy ou outro? Cole a descrição, confira e digite o preço. O DRE e a proposta saem com esse kit.',
  colar: 'Descrição do kit',
  colarDica: 'Ex.: 12 placas ZN 650 inversor de 7,5K',
  fornecedor: 'Fornecedor',
  outro: 'Outro',
  outroNome: 'Nome do fornecedor',
  placas: 'Placas',
  marca: 'Marca da placa',
  watts: 'Potência da placa (W)',
  tipo: 'Tipo de inversor',
  invQtd: 'Qtd. de inversores',
  invMarca: 'Marca do inversor',
  invKw: 'Potência (kW)',
  preco: 'Preço do kit (R$)',
  precoDica: 'Kit + estrutura, como está no portal',
  frete: 'Frete (R$)',
  freteDica: 'Deixe vazio se já está no preço',
  sistema: 'Sistema',
  cobre: 'do que o consumo pede',
  total: 'Custo do kit',
  usar: 'Usar este kit',
  zero: '0,00',
  ponto: '·',
};
</script>

<template>
  <section class="km">
    <header class="km-head">
      <span class="km-ico"><i class="i-lucide-clipboard-pen-line" /></span>
      <div class="min-w-0 flex-1">
        <h3 class="km-title">{{ TXT.titulo }}</h3>
        <p class="km-sub">{{ TXT.sub }}</p>
      </div>
    </header>

    <label class="km-field">
      <span class="km-lab">{{ TXT.colar }}</span>
      <input
        v-model="texto"
        class="km-input"
        :placeholder="TXT.colarDica"
        :disabled="!podeEditar"
      />
    </label>

    <div class="km-field">
      <span class="km-lab">{{ TXT.fornecedor }}</span>
      <div class="km-chips">
        <button
          v-for="f in FORNECEDORES"
          :key="f"
          type="button"
          class="km-chip"
          :class="{ 'km-chip-on': !outro && kit.fornecedor === f }"
          :disabled="!podeEditar"
          @click="escolherFornecedor(f)"
        >
          {{ f }}
        </button>
        <button
          type="button"
          class="km-chip"
          :class="{ 'km-chip-on': outro }"
          :disabled="!podeEditar"
          @click="escolherOutro"
        >
          {{ TXT.outro }}
        </button>
      </div>
      <input
        v-if="outro"
        v-model="kit.fornecedor"
        class="km-input"
        maxlength="40"
        :placeholder="TXT.outroNome"
      />
    </div>

    <div class="km-grid">
      <label class="km-field">
        <span class="km-lab">{{ TXT.placas }}</span>
        <input
          v-model.number="kit.placas"
          class="km-input"
          type="number"
          min="1"
        />
      </label>
      <label class="km-field">
        <span class="km-lab">{{ TXT.marca }}</span>
        <input v-model="kit.marca" class="km-input" maxlength="40" />
      </label>
      <label class="km-field">
        <span class="km-lab">{{ TXT.watts }}</span>
        <input
          v-model.number="kit.watts"
          class="km-input"
          type="number"
          min="100"
        />
      </label>
    </div>

    <div class="km-field">
      <span class="km-lab">{{ TXT.tipo }}</span>
      <div class="km-chips">
        <button
          v-for="t in TIPOS"
          :key="t.id"
          type="button"
          class="km-chip"
          :class="{ 'km-chip-on': kit.tipo === t.id }"
          :disabled="!podeEditar"
          @click="kit.tipo = t.id"
        >
          {{ t.nome }}
        </button>
      </div>
    </div>

    <div class="km-grid">
      <label class="km-field">
        <span class="km-lab">{{ TXT.invQtd }}</span>
        <input
          v-model.number="kit.inversorQtd"
          class="km-input"
          type="number"
          min="1"
        />
      </label>
      <label class="km-field">
        <span class="km-lab">{{ TXT.invMarca }}</span>
        <input v-model="kit.inversorMarca" class="km-input" maxlength="40" />
      </label>
      <label class="km-field">
        <span class="km-lab">{{ TXT.invKw }}</span>
        <input v-model="kit.inversorKw" class="km-input" inputmode="decimal" />
      </label>
    </div>

    <div class="km-grid km-grid-2">
      <label class="km-field">
        <span class="km-lab">{{ TXT.preco }}</span>
        <input
          v-model="kit.preco"
          class="km-input km-money"
          inputmode="decimal"
          :placeholder="TXT.zero"
        />
        <span class="km-dica">{{ TXT.precoDica }}</span>
      </label>
      <label class="km-field">
        <span class="km-lab">{{ TXT.frete }}</span>
        <input
          v-model="kit.frete"
          class="km-input km-money"
          inputmode="decimal"
          :placeholder="TXT.zero"
        />
        <span class="km-dica">{{ TXT.freteDica }}</span>
      </label>
    </div>

    <footer class="km-foot">
      <div class="km-resumo">
        <span v-if="kwp > 0" class="km-pill">
          {{ TXT.sistema }} <b>{{ `${String(kwp).replace('.', ',')} kWp` }}</b>
          <template v-if="cobertura !== null">
            {{ TXT.ponto }}
            <b :class="cobertura >= 110 ? 'km-ok' : 'km-bad'">
              {{ `${cobertura}%` }}
            </b>
            {{ TXT.cobre }}
          </template>
        </span>
        <span v-if="total > 0" class="km-pill">
          {{ TXT.total }} <b>{{ reais(total) }}</b>
        </span>
      </div>
      <p v-if="problema" class="km-falta">{{ problema }}</p>
      <button
        type="button"
        class="km-btn"
        :disabled="!podeEditar || !!problema"
        @click="usar"
      >
        <span class="i-lucide-check" />
        {{ TXT.usar }}
      </button>
    </footer>
  </section>
</template>

<style scoped>
.km {
  display: flex;
  flex-direction: column;
  gap: 18px;
  padding: 22px;
  border-radius: 20px;
  background: rgba(255, 255, 255, 0.94);
  border: 1px solid rgb(124 58 237 / 0.28);
  box-shadow:
    inset 0 1px 0 rgba(255, 255, 255, 0.95),
    0 14px 30px -22px rgb(91 33 182 / 0.55);
  color: #0f172a;
}
.dark .km {
  background: rgba(10, 11, 14, 0.86);
  border-color: rgb(167 139 250 / 0.35);
  color: #f8fafc;
}
.km-head {
  display: flex;
  align-items: flex-start;
  gap: 12px;
}
.km-ico {
  flex-shrink: 0;
  width: 40px;
  height: 40px;
  border-radius: 13px;
  display: grid;
  place-items: center;
  color: #fff;
  background: linear-gradient(135deg, #5b21b6, #8b5cf6);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.35);
}
.km-ico > i {
  width: 20px;
  height: 20px;
}
.km-title {
  margin: 0;
  font-size: 17px;
  font-weight: 800;
  letter-spacing: -0.01em;
}
.km-sub {
  margin: 3px 0 0;
  font-size: 13px;
  line-height: 1.4;
  color: #475569;
}
.dark .km-sub {
  color: #cbd5e1;
}
.km-grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(150px, 1fr));
  gap: 12px;
}
.km-field {
  display: flex;
  flex-direction: column;
  gap: 6px;
}
.km-lab {
  font-size: 11px;
  font-weight: 800;
  letter-spacing: 0.06em;
  text-transform: uppercase;
  color: #334155;
}
.dark .km-lab {
  color: #cbd5e1;
}
.km-input {
  height: 44px !important;
  margin: 0 !important;
  padding: 0 12px !important;
  border-radius: 12px !important;
  font-size: 15px !important;
  border: 1px solid rgb(15 23 42 / 0.18) !important;
  background: #fff !important;
}
.dark .km-input {
  background: #0f1113 !important;
  border-color: rgb(255 255 255 / 0.16) !important;
}
.km-money {
  font-weight: 800 !important;
  font-variant-numeric: tabular-nums;
}
.km-dica {
  font-size: 11px;
  color: #64748b;
}
.km-chips {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
}
.km-chip {
  height: 36px;
  padding: 0 14px;
  border-radius: 999px;
  font-size: 13px;
  font-weight: 700;
  color: inherit;
  border: 1px solid rgb(15 23 42 / 0.16);
  background: transparent;
}
.dark .km-chip {
  border-color: rgb(255 255 255 / 0.18);
}
.km-chip-on {
  color: #fff;
  border-color: transparent;
  background: linear-gradient(135deg, #5b21b6, #8b5cf6);
}
.km-foot {
  display: flex;
  flex-direction: column;
  gap: 10px;
  padding-top: 14px;
  border-top: 1px solid rgb(15 23 42 / 0.08);
}
.dark .km-foot {
  border-top-color: rgb(255 255 255 / 0.08);
}
.km-resumo {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
}
.km-pill {
  font-size: 13px;
  padding: 6px 11px;
  border-radius: 10px;
  background: rgb(124 58 237 / 0.09);
}
.km-pill b {
  font-weight: 900;
}
.km-ok {
  color: #047857;
}
.km-bad {
  color: #b91c1c;
}
.km-falta {
  margin: 0;
  font-size: 13px;
  font-weight: 700;
  color: #b45309;
}
.km-btn {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 8px;
  align-self: flex-start;
  height: 44px;
  padding: 0 20px;
  border-radius: 14px;
  font-size: 14px;
  font-weight: 800;
  color: #fff;
  background: linear-gradient(135deg, #5b21b6, #8b5cf6);
  border: 1px solid rgba(255, 255, 255, 0.3);
  box-shadow:
    inset 0 1px 0 rgba(255, 255, 255, 0.35),
    0 10px 20px -12px rgb(91 33 182 / 0.9);
}
.km-btn:disabled {
  opacity: 0.45;
}
.km-btn > span {
  width: 17px;
  height: 17px;
}
</style>
