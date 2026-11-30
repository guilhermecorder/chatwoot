<script setup>
// 👥 SUA ÓTICA — CLIENTES DA LOJA (30/11/2026). A base de clientes inteira
// (a relação do SavWin, uma ficha por pessoa) lida e organizada: quanto tempo
// faz da última compra (a mesma régua das colunas do funil de pós-venda),
// idade, valor, recorrência, bairros, aniversários, os recortes que mais
// valem a pena chamar e a lista de pessoas com filtros. Só leitura: quem
// fala com o cliente é a Reativação em lotes, com aprovação.
import { ref, reactive, computed, watch, onMounted } from 'vue';
import { useRoute } from 'vue-router';
import { useCevicoPalette } from 'dashboard/composables/useCevicoPalette';
import CevicoHero from 'dashboard/components-next/cevico/CevicoHero.vue';
import SkeletonScreen from 'dashboard/components-next/cevico/SkeletonScreen.vue';
import CrmAPI from 'dashboard/api/crm';
import OticaBarList from './OticaBarList.vue';
import { fmtDate, INPUT, LABEL } from './oticaFormat';

const route = useRoute();
const accountId = computed(() => route.params.accountId);

const pal = useCevicoPalette({
  scope: 'otica:clientes',
  blocks: [{ id: 'pagina', label: 'Página', icon: 'i-lucide-users-round' }],
});
const pageStyle = computed(() => pal.cvVars.value);

const isLoading = ref(true);
const loadError = ref('');
const data = ref(null);

const int = v => Number(v || 0).toLocaleString('pt-BR');
const brl = v =>
  `R$ ${Number(v || 0).toLocaleString('pt-BR', { maximumFractionDigits: 0 })}`;
const pct = v => `${Number(v || 0).toLocaleString('pt-BR')}%`;
const months = v =>
  v
    ? `${Number(v).toLocaleString('pt-BR', { maximumFractionDigits: 0 })} meses`
    : '—';

// ── filtros da lista ────────────────────────────────────────────────────
const EMPTY = {
  segment: '',
  age: '',
  sex: '',
  neighborhood: '',
  ticket: '',
  purchases: '',
  phone: '',
  birthday: '',
  q: '',
  sort: 'recent',
};
const filters = reactive({ ...EMPTY });
const list = ref({ people: [], total: 0, page: 1, pages: 0 });
const listLoading = ref(false);
const listEl = ref(null);
const presetTitle = ref('');

const activeCount = computed(
  () =>
    Object.keys(EMPTY).filter(k => k !== 'sort' && filters[k] !== EMPTY[k])
      .length
);

let seq = 0;
const loadPeople = async (page = 1) => {
  seq += 1;
  const mine = seq;
  listLoading.value = true;
  try {
    const params = Object.fromEntries(
      Object.entries(filters).filter(([, v]) => v !== '')
    );
    const { data: res } = await CrmAPI.getOticaCustomerPeople({
      ...params,
      page,
    });
    if (mine === seq) list.value = res;
  } catch (e) {
    if (mine === seq) list.value = { people: [], total: 0, page: 1, pages: 0 };
  } finally {
    if (mine === seq) listLoading.value = false;
  }
};

let timer = null;
watch(filters, () => {
  clearTimeout(timer);
  timer = setTimeout(() => loadPeople(1), 250);
});

const scrollToList = () =>
  listEl.value?.scrollIntoView({ behavior: 'smooth', block: 'start' });

const setFilters = (next, title = '') => {
  Object.assign(filters, EMPTY, next);
  presetTitle.value = title;
  scrollToList();
};
const toggle = (key, value) => {
  filters[key] = filters[key] === value ? '' : value;
  presetTitle.value = '';
  scrollToList();
};
const clearFilters = () => {
  Object.assign(filters, EMPTY);
  presetTitle.value = '';
};

// ── dados → linhas dos gráficos ─────────────────────────────────────────
const t = computed(() => data.value?.totals || {});
const noPhone = computed(() => {
  const n = t.value.no_phone || {};
  return (n.fixo || 0) + (n.vazio || 0) + (n.invalido || 0);
});

const stageCards = computed(() => {
  const stages = data.value?.funnel?.stages || [];
  return name =>
    stages.find(s => s.name.toLowerCase().includes(name.toLowerCase()));
});

const recencyRows = computed(() =>
  (data.value?.recency || []).map(r => ({
    key: r.key,
    label: r.range,
    value: r.people,
    text: int(r.people),
    sub: `${int(r.with_phone)} com celular`,
    dot: r.color,
    on: filters.segment === r.key,
    title: `${r.label} (${r.range}): ${int(r.people)} pessoas, ${int(r.with_phone)} com celular, ${brl(r.revenue)} já gastos na loja`,
  }))
);
const ageRows = computed(() =>
  (data.value?.ages || []).map(r => ({
    key: r.key,
    label: r.label,
    value: r.people,
    text: `${int(r.people)} · ${pct(r.share)}`,
    sub: r.median_ticket ? `última compra: ${brl(r.median_ticket)}` : '',
    on: filters.age === r.key,
    title: `${r.label}: ${int(r.people)} pessoas (${pct(r.share)}). Valor típico da última compra: ${brl(r.median_ticket)}. Voltaram a comprar: ${pct(r.repeat_share)}`,
  }))
);
const ticketRows = computed(() =>
  (data.value?.tickets || []).map(r => ({
    key: r.key,
    label: r.label,
    value: r.people,
    text: `${int(r.people)} · ${pct(r.share)}`,
    on: filters.ticket === r.key,
  }))
);
const purchaseRows = computed(() =>
  (data.value?.purchases || []).map(r => ({
    key: r.key,
    label: r.label,
    value: r.people,
    text: `${int(r.people)} · ${pct(r.share)}`,
    sub: `${pct(r.revenue_share)} do faturamento`,
    on: filters.purchases === r.key,
  }))
);
const neighborhoodRows = computed(() =>
  (data.value?.neighborhoods || []).map(r => ({
    key: r.key,
    label: r.label,
    value: r.people,
    text: int(r.people),
    sub: `${pct(r.active_24m_share)} ativos`,
    on: filters.neighborhood === r.key,
    title: `${r.label}: ${int(r.people)} pessoas, ${brl(r.revenue)} já gastos, ${pct(r.active_24m_share)} compraram nos últimos 2 anos`,
  }))
);
const birthdayRows = computed(() =>
  (data.value?.birthdays?.months || []).map(r => ({
    key: String(r.month),
    label: r.current ? `${r.label} (este mês)` : r.label,
    value: r.people,
    text: int(r.people),
    on: filters.birthday === String(r.month),
  }))
);
const yearRows = computed(() =>
  (data.value?.years || []).map(r => ({
    key: String(r.year),
    label: String(r.year),
    value: r.new_customers,
    text: int(r.new_customers),
  }))
);
const sexes = computed(() => data.value?.sexes || []);

const matrixMax = computed(() =>
  Math.max(1, ...(data.value?.matrix?.rows || []).flatMap(r => r.cells))
);
const cellStyle = n => ({
  background: `rgba(30, 122, 76, ${n ? 0.06 + (0.5 * n) / matrixMax.value : 0})`,
});

const sexLabel = { f: 'Mulher', m: 'Homem' };
const segmentLabel = computed(() => {
  const map = { fora: 'sem compra' };
  (data.value?.recency || []).forEach(r => {
    map[r.key] = r.range;
  });
  return map;
});
const phoneNote = {
  fixo: 'só telefone fixo',
  vazio: 'sem telefone',
  invalido: 'número inválido',
};
const fmtPhone = p => {
  const d = String(p || '').replace(/\D/g, '');
  if (d.length !== 13) return p || '';
  return `(${d.slice(2, 4)}) ${d.slice(4, 9)}-${d.slice(9)}`;
};

const load = async () => {
  isLoading.value = true;
  loadError.value = '';
  try {
    const { data: res } = await CrmAPI.getOticaCustomerBase();
    data.value = res;
    if (!res.empty) loadPeople(1);
  } catch (e) {
    loadError.value = 'Não consegui carregar a base de clientes.';
  } finally {
    isLoading.value = false;
  }
};
onMounted(load);
</script>

<template>
  <div
    class="cv-page flex flex-col h-full w-full overflow-y-auto bg-n-surface-1"
    :style="pageStyle"
  >
    <div class="max-w-7xl mx-auto w-full p-4 sm:p-8">
      <CevicoHero
        :pal="pal"
        title="Clientes da loja"
        subtitle="Todo mundo que já comprou na loja, organizado pelo tempo desde a última compra. É daqui que saem os lotes do pós-venda."
        icon="i-lucide-users-round"
        :palette="false"
      >
        <template v-if="data && !data.empty" #chips>
          <span class="cv-glass-chip">
            <span class="i-lucide-users-round text-xs" />
            {{ int(t.people) }} pessoas
          </span>
          <span class="cv-glass-chip">
            <span class="i-lucide-calendar-range text-xs" />
            de {{ fmtDate(t.since) }} a {{ fmtDate(t.last_purchase) }}
          </span>
        </template>
      </CevicoHero>

      <SkeletonScreen v-if="isLoading" variant="dashboard" />

      <div
        v-else-if="loadError"
        class="cv-block cv-strip cv-red px-4 py-3.5 mb-8 flex items-center gap-3"
      >
        <p class="text-xs text-n-slate-11 flex-1">{{ loadError }}</p>
        <button class="cv-btn cv-btn-sm" @click="load">Tentar de novo</button>
      </div>

      <section v-else-if="data.empty" class="cv-ag-block p-5 sm:p-7">
        <h2 class="cv-ag-block-title">A base ainda não foi importada</h2>
        <span class="cv-ag-block-sub">
          Quando a relação de clientes do SavWin entrar no sistema, a análise
          aparece aqui.
        </span>
      </section>

      <template v-else>
        <!-- 1. os números da base -->
        <div class="grid grid-cols-2 lg:grid-cols-6 gap-3 mb-6">
          <div class="cv-ag-block p-4">
            <p :class="LABEL">Pessoas na base</p>
            <p class="oc-num">{{ int(t.people) }}</p>
            <p class="oc-hint">{{ brl(t.revenue) }} já gastos na loja</p>
          </div>
          <div class="cv-ag-block p-4">
            <p :class="LABEL">Com celular válido</p>
            <p class="oc-num">{{ int(t.with_phone) }}</p>
            <p class="oc-hint">
              {{ int(t.contacts) }} celulares diferentes ·
              {{ int(noPhone) }} sem celular
            </p>
          </div>
          <div class="cv-ag-block p-4">
            <p :class="LABEL">Compraram em 12 meses</p>
            <p class="oc-num">{{ int(t.active_12m) }}</p>
            <p class="oc-hint">
              {{ pct(Math.round((t.active_12m * 1000) / t.people) / 10) }} da
              base
            </p>
          </div>
          <div class="cv-ag-block p-4">
            <p :class="LABEL">Última compra (valor típico)</p>
            <p class="oc-num">{{ brl(t.median_ticket) }}</p>
            <p class="oc-hint">média {{ brl(t.avg_ticket) }}</p>
          </div>
          <div class="cv-ag-block p-4">
            <p :class="LABEL">Voltaram a comprar</p>
            <p class="oc-num">{{ pct(t.repeat_share) }}</p>
            <p class="oc-hint">
              {{ int(t.repeat_people) }} pessoas ·
              {{ pct(t.repeat_revenue_share) }} do faturamento
            </p>
          </div>
          <div class="cv-ag-block p-4">
            <p :class="LABEL">Tempo entre uma compra e outra</p>
            <p class="oc-num">{{ months(t.median_interval_months) }}</p>
            <p class="oc-hint">de quem voltou (valor típico)</p>
          </div>
        </div>

        <!-- 2. tempo desde a última compra + onde cada faixa está no funil -->
        <section class="cv-ag-block p-5 sm:p-7 mb-6">
          <div class="flex items-start gap-3 flex-wrap mb-4">
            <div class="flex-1 min-w-[16rem]">
              <h2 class="cv-ag-block-title">
                Há quanto tempo foi a última compra
              </h2>
              <span class="cv-ag-block-sub">
                Cada faixa é uma coluna do funil de pós-venda. Clique numa faixa
                para ver as pessoas.
              </span>
            </div>
            <router-link
              class="cv-btn cv-btn-sm"
              :to="{ name: 'crm_board', params: { accountId } }"
            >
              <span class="i-lucide-kanban text-xs" /> Abrir o funil
            </router-link>
            <router-link
              class="cv-btn cv-btn-sm cv-btn-primary"
              :to="{ name: 'crm_reativacao', params: { accountId } }"
            >
              <span class="i-lucide-send text-xs" /> Reativar em lotes
            </router-link>
          </div>
          <div class="grid grid-cols-1 lg:grid-cols-5 gap-6">
            <div class="lg:col-span-3">
              <OticaBarList
                :rows="recencyRows"
                clickable
                @pick="r => toggle('segment', r.key)"
              />
            </div>
            <div class="lg:col-span-2">
              <p :class="LABEL" class="mb-2">
                No funil de pós-venda hoje ({{ int(data.funnel?.cards) }} cards)
              </p>
              <ul v-if="data.funnel" class="flex flex-col gap-1">
                <li
                  v-for="r in data.recency.filter(x => x.stage)"
                  :key="r.key"
                  class="flex items-center gap-2 text-xs"
                >
                  <span
                    class="size-2 rounded-full shrink-0"
                    :style="{ background: r.color }"
                  />
                  <span class="text-n-slate-11 flex-1 truncate">
                    {{
                      stageCards(r.stage)?.name ||
                      `${r.stage} (coluna não criada)`
                    }}
                  </span>
                  <span class="font-semibold text-n-slate-12 tabular-nums">
                    {{ int(stageCards(r.stage)?.cards) }}
                  </span>
                </li>
              </ul>
              <p v-else class="text-xs text-n-slate-10">
                O funil "Pós-venda e relacionamento" não existe nesta conta.
              </p>
              <p class="oc-hint mt-3">
                Um card por celular: a família que divide o número fica num card
                só, na faixa da compra mais recente da casa. O card muda de
                coluna sozinho quando o tempo passa.
              </p>
            </div>
          </div>
        </section>

        <!-- 3. quem chamar primeiro -->
        <section class="cv-ag-block p-5 sm:p-7 mb-6">
          <h2 class="cv-ag-block-title">Quem vale a pena chamar primeiro</h2>
          <span class="cv-ag-block-sub">
            Recortes prontos, só de quem tem celular válido.
          </span>
          <div
            class="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-3 mt-4"
          >
            <button
              v-for="o in data.opportunities"
              :key="o.key"
              class="oc-card text-left p-4"
              @click="setFilters({ ...o.filters, phone: 'sim' }, o.title)"
            >
              <p class="oc-num">{{ int(o.people) }}</p>
              <p class="text-xs font-semibold text-n-slate-12 mt-1">
                {{ o.title }}
              </p>
              <p class="text-[11px] text-n-slate-11 mt-1">{{ o.why }}</p>
              <p class="oc-hint mt-2">
                {{ int(o.contacts) }} celulares · {{ brl(o.revenue) }} já gastos
              </p>
            </button>
          </div>
        </section>

        <!-- 4. quem são -->
        <div class="grid grid-cols-1 lg:grid-cols-2 gap-6 mb-6">
          <section class="cv-ag-block p-5 sm:p-7">
            <h2 class="cv-ag-block-title">Idade</h2>
            <span class="cv-ag-block-sub">
              pessoas por faixa e o valor típico da última compra
            </span>
            <div class="mt-4">
              <OticaBarList
                :rows="ageRows"
                clickable
                @pick="r => toggle('age', r.key)"
              />
            </div>
            <div class="flex gap-3 mt-5">
              <button
                v-for="s in sexes"
                :key="s.key"
                class="oc-card flex-1 text-left p-3"
                :class="filters.sex === s.key ? 'oc-card-on' : ''"
                @click="toggle('sex', s.key)"
              >
                <p :class="LABEL">{{ s.label }}</p>
                <p class="text-base font-semibold text-n-slate-12">
                  {{ int(s.people) }}
                  <span class="text-xs font-normal text-n-slate-10">
                    {{ pct(s.share) }}
                  </span>
                </p>
                <p class="oc-hint">última compra: {{ brl(s.median_ticket) }}</p>
              </button>
            </div>
          </section>

          <section class="cv-ag-block p-5 sm:p-7">
            <h2 class="cv-ag-block-title">Quantas vezes compraram</h2>
            <span class="cv-ag-block-sub">
              e quanto do faturamento vem de cada grupo
            </span>
            <div class="mt-4">
              <OticaBarList
                :rows="purchaseRows"
                clickable
                @pick="r => toggle('purchases', r.key)"
              />
            </div>
            <h2 class="cv-ag-block-title mt-6">Valor da última compra</h2>
            <div class="mt-3">
              <OticaBarList
                :rows="ticketRows"
                clickable
                @pick="r => toggle('ticket', r.key)"
              />
            </div>
          </section>
        </div>

        <!-- 5. idade × tempo -->
        <section class="cv-ag-block p-5 sm:p-7 mb-6">
          <h2 class="cv-ag-block-title">Idade e tempo desde a última compra</h2>
          <span class="cv-ag-block-sub">
            quantas pessoas com celular há em cada cruzamento; clique para ver a
            lista
          </span>
          <div class="overflow-x-auto mt-4">
            <table class="w-full text-xs tabular-nums">
              <thead>
                <tr>
                  <th class="text-left font-medium text-n-slate-10 py-1.5 pr-3">
                    Idade
                  </th>
                  <th
                    v-for="s in data.matrix.segments"
                    :key="s.key"
                    class="text-right font-medium text-n-slate-10 py-1.5 px-2 whitespace-nowrap"
                  >
                    {{ s.label }}
                  </th>
                </tr>
              </thead>
              <tbody>
                <tr v-for="r in data.matrix.rows" :key="r.key">
                  <td class="text-n-slate-12 py-0.5 pr-3 whitespace-nowrap">
                    {{ r.label }}
                  </td>
                  <td
                    v-for="(n, i) in r.cells"
                    :key="i"
                    class="p-0.5"
                    :title="`${r.label}, ${data.matrix.segments[i].label}: ${int(n)} pessoas com celular`"
                  >
                    <button
                      class="oc-cell w-full text-right text-n-slate-12 px-2 py-1.5 rounded"
                      :style="cellStyle(n)"
                      @click="
                        setFilters(
                          {
                            age: r.key,
                            segment: data.matrix.segments[i].key,
                            phone: 'sim',
                          },
                          `${r.label}, ${data.matrix.segments[i].label}`
                        )
                      "
                    >
                      {{ int(n) }}
                    </button>
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
        </section>

        <!-- 6. onde moram, aniversários, novos por ano -->
        <div class="grid grid-cols-1 lg:grid-cols-3 gap-6 mb-6">
          <section class="cv-ag-block p-5 sm:p-7">
            <h2 class="cv-ag-block-title">Bairros</h2>
            <span class="cv-ag-block-sub">
              os 15 com mais clientes; ativo = comprou nos últimos 2 anos
            </span>
            <div class="mt-4">
              <OticaBarList
                :rows="neighborhoodRows"
                clickable
                label-width="7.5rem"
                @pick="r => toggle('neighborhood', r.key)"
              />
            </div>
          </section>
          <section class="cv-ag-block p-5 sm:p-7">
            <h2 class="cv-ag-block-title">Aniversariantes</h2>
            <span class="cv-ag-block-sub">
              com celular: {{ int(data.birthdays.this_month) }} neste mês,
              {{ int(data.birthdays.next_7_days) }} nos próximos 7 dias
            </span>
            <div class="mt-4">
              <OticaBarList
                :rows="birthdayRows"
                clickable
                label-width="6.5rem"
                @pick="r => toggle('birthday', r.key)"
              />
            </div>
          </section>
          <section class="cv-ag-block p-5 sm:p-7">
            <h2 class="cv-ag-block-title">Clientes novos por ano</h2>
            <span class="cv-ag-block-sub">pela data do cadastro na loja</span>
            <div class="mt-4">
              <OticaBarList :rows="yearRows" label-width="3rem" />
            </div>
          </section>
        </div>

        <!-- 7. a lista -->
        <section ref="listEl" class="cv-ag-block p-5 sm:p-7 mb-6 scroll-mt-4">
          <div class="flex items-start gap-3 flex-wrap">
            <div class="flex-1 min-w-[14rem]">
              <h2 class="cv-ag-block-title">
                {{ presetTitle || 'Pessoas' }}
              </h2>
              <span class="cv-ag-block-sub">
                {{ int(list.total) }} pessoas · {{ int(list.with_phone) }} com
                celular ({{ int(list.contacts) }} celulares) ·
                {{ brl(list.revenue) }} já gastos na loja
              </span>
            </div>
            <button
              v-if="activeCount"
              class="cv-btn cv-btn-sm"
              @click="clearFilters"
            >
              <span class="i-lucide-x text-xs" /> Limpar filtros
            </button>
          </div>

          <div
            class="grid grid-cols-2 md:grid-cols-4 xl:grid-cols-8 gap-2 mt-4"
          >
            <label class="col-span-2">
              <span :class="LABEL">Buscar</span>
              <input
                v-model="filters.q"
                type="search"
                :class="INPUT"
                placeholder="Nome, celular ou CPF"
              />
            </label>
            <label>
              <span :class="LABEL">Última compra</span>
              <select v-model="filters.segment" :class="INPUT">
                <option value="">Todas</option>
                <option
                  v-for="o in data.options.segments"
                  :key="o.key"
                  :value="o.key"
                >
                  {{ o.label }}
                </option>
                <option
                  v-if="filters.segment.includes(',')"
                  :value="filters.segment"
                >
                  (recorte)
                </option>
              </select>
            </label>
            <label>
              <span :class="LABEL">Idade</span>
              <select v-model="filters.age" :class="INPUT">
                <option value="">Todas</option>
                <option
                  v-for="o in data.options.ages"
                  :key="o.key"
                  :value="o.key"
                >
                  {{ o.label }}
                </option>
                <option value="sem">Sem nascimento</option>
                <option v-if="filters.age.includes(',')" :value="filters.age">
                  (recorte)
                </option>
              </select>
            </label>
            <label>
              <span :class="LABEL">Compras</span>
              <select v-model="filters.purchases" :class="INPUT">
                <option value="">Todas</option>
                <option value="1">1 vez</option>
                <option value="2+">2 ou mais</option>
                <option value="2">2 vezes</option>
                <option value="3">3 vezes</option>
                <option value="4+">4 ou mais</option>
              </select>
            </label>
            <label>
              <span :class="LABEL">Valor da última</span>
              <select v-model="filters.ticket" :class="INPUT">
                <option value="">Todos</option>
                <option
                  v-for="o in data.options.tickets"
                  :key="o.key"
                  :value="o.key"
                >
                  {{ o.label }}
                </option>
                <option
                  v-if="filters.ticket.includes(',')"
                  :value="filters.ticket"
                >
                  (recorte)
                </option>
              </select>
            </label>
            <label>
              <span :class="LABEL">Bairro</span>
              <select v-model="filters.neighborhood" :class="INPUT">
                <option value="">Todos</option>
                <option
                  v-for="n in data.options.neighborhoods"
                  :key="n"
                  :value="n"
                >
                  {{ n }}
                </option>
              </select>
            </label>
            <label>
              <span :class="LABEL">Ordem</span>
              <select v-model="filters.sort" :class="INPUT">
                <option value="recent">Compra mais recente</option>
                <option value="oldest">Compra mais antiga</option>
                <option value="total">Quem mais gastou</option>
                <option value="name">Nome</option>
              </select>
            </label>
          </div>

          <div
            class="overflow-x-auto mt-4"
            :class="listLoading ? 'opacity-50' : ''"
          >
            <table class="w-full text-xs">
              <thead>
                <tr class="text-left text-n-slate-10">
                  <th class="font-medium py-2 pr-3">Nome</th>
                  <th class="font-medium py-2 pr-3">Celular</th>
                  <th
                    class="font-medium py-2 pr-3"
                    title="A lista mostra o CPF mascarado. Para achar uma pessoa, digite o CPF inteiro na busca."
                  >
                    CPF
                  </th>
                  <th class="font-medium py-2 pr-3">Idade</th>
                  <th class="font-medium py-2 pr-3">Bairro</th>
                  <th class="font-medium py-2 pr-3">Última compra</th>
                  <th class="font-medium py-2 pr-3 text-right">Valor</th>
                  <th class="font-medium py-2 pr-3 text-right">Compras</th>
                  <th class="font-medium py-2 text-right">Total na loja</th>
                </tr>
              </thead>
              <tbody>
                <tr
                  v-for="p in list.people"
                  :key="p.id"
                  class="border-t border-n-weak"
                >
                  <td class="py-2 pr-3">
                    <router-link
                      v-if="p.contact_id"
                      class="font-medium text-n-slate-12 hover:underline"
                      :to="{
                        name: 'patient_space',
                        params: { accountId, contactId: p.contact_id },
                      }"
                    >
                      {{ p.name }}
                    </router-link>
                    <span v-else class="font-medium text-n-slate-12">
                      {{ p.name }}
                    </span>
                    <span
                      v-if="p.contact_id && !p.holder"
                      class="ml-1 text-[11px] text-n-slate-10"
                      title="Divide o celular com outra pessoa da casa; o contato do WhatsApp está no nome do titular"
                    >
                      (mesmo celular)
                    </span>
                  </td>
                  <td class="py-2 pr-3 text-n-slate-11 whitespace-nowrap">
                    {{
                      p.phone ? fmtPhone(p.phone) : phoneNote[p.phone_status]
                    }}
                  </td>
                  <td
                    class="py-2 pr-3 text-n-slate-11 whitespace-nowrap tabular-nums"
                  >
                    {{ p.document || '—' }}
                  </td>
                  <td class="py-2 pr-3 text-n-slate-11">
                    {{ p.age ?? '—' }}
                    <span v-if="sexLabel[p.sex]" class="text-n-slate-10">
                      · {{ sexLabel[p.sex] }}
                    </span>
                  </td>
                  <td class="py-2 pr-3 text-n-slate-11">
                    {{ p.neighborhood || '—' }}
                  </td>
                  <td class="py-2 pr-3 text-n-slate-11 whitespace-nowrap">
                    {{ fmtDate(p.last_purchase_on) }}
                    <span class="text-n-slate-10">
                      · {{ segmentLabel[p.segment] }}
                    </span>
                  </td>
                  <td
                    class="py-2 pr-3 text-right tabular-nums whitespace-nowrap text-n-slate-12"
                  >
                    {{
                      p.last_purchase_value ? brl(p.last_purchase_value) : '—'
                    }}
                  </td>
                  <td
                    class="py-2 pr-3 text-right tabular-nums whitespace-nowrap text-n-slate-12"
                  >
                    {{ p.purchases_count }}
                  </td>
                  <td
                    class="py-2 text-right tabular-nums whitespace-nowrap font-semibold text-n-slate-12"
                  >
                    {{ brl(p.total_spent) }}
                  </td>
                </tr>
                <tr v-if="!list.people.length && !listLoading">
                  <td colspan="9" class="py-6 text-center text-n-slate-10">
                    Ninguém neste recorte.
                  </td>
                </tr>
              </tbody>
            </table>
          </div>

          <div
            v-if="list.pages > 1"
            class="flex items-center justify-end gap-2 mt-4 text-xs text-n-slate-11"
          >
            <button
              class="cv-btn cv-btn-sm"
              :disabled="list.page <= 1"
              @click="loadPeople(list.page - 1)"
            >
              Anterior
            </button>
            <span>página {{ int(list.page) }} de {{ int(list.pages) }}</span>
            <button
              class="cv-btn cv-btn-sm"
              :disabled="list.page >= list.pages"
              @click="loadPeople(list.page + 1)"
            >
              Próxima
            </button>
          </div>
        </section>

        <!-- 8. o que o arquivo não trouxe -->
        <section class="cv-ag-block p-5 sm:p-7 mb-6">
          <h2 class="cv-ag-block-title">O que falta nesta base</h2>
          <ul class="mt-3 flex flex-col gap-1.5 text-xs text-n-slate-11">
            <li v-if="data.quality.no_lens">
              O tipo de produto comprado (lente, armação, multifocal) veio vazio
              no arquivo do SavWin. Por isso a coluna "Multifocal" do funil está
              vazia e o perfil é lido pela idade.
            </li>
            <li>
              {{ int(noPhone) }} pessoas sem celular válido (não dá para chamar
              no WhatsApp): {{ int(t.no_phone?.fixo) }} só com fixo,
              {{ int(t.no_phone?.vazio) }} sem telefone,
              {{ int(t.no_phone?.invalido) }} com número errado.
            </li>
            <li>
              {{ int(data.quality.no_birthdate) }} sem data de nascimento e
              {{ int(data.quality.no_neighborhood) }} sem bairro.
            </li>
            <li>
              {{ int(data.quality.with_document) }} pessoas têm CPF guardado
              (na lista ele aparece mascarado);
              {{ int(t.people - data.quality.with_document) }} vieram sem CPF
              no cadastro.
              <template v-if="data.quality.repeated_documents">
                {{ int(data.quality.repeated_documents) }} CPFs aparecem em
                mais de um cadastro.
              </template>
            </li>
            <li>
              {{ int(t.people_in_households) }} pessoas dividem
              {{ int(t.households) }} celulares (família). Cada celular recebe
              uma mensagem só.
            </li>
          </ul>
        </section>
      </template>
    </div>
  </div>
</template>

<style scoped>
.oc-num {
  font-size: 1.5rem;
  line-height: 1.2;
  font-weight: 600;
  font-variant-numeric: tabular-nums;
  color: rgb(var(--slate-12));
}
.oc-hint {
  font-size: 11px;
  color: rgb(var(--slate-10));
}
.oc-card {
  border: 1px solid rgba(100, 116, 139, 0.22);
  border-radius: 10px;
  transition:
    border-color 0.15s,
    background 0.15s;
}
.oc-card:hover,
.oc-card-on {
  border-color: #1e7a4c;
  background: rgba(30, 122, 76, 0.07);
}
.oc-cell:hover {
  outline: 1px solid #1e7a4c;
}
</style>
