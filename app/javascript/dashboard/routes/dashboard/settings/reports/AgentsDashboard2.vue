<script setup>
// 🎧 ITEM 455 — DASHBOARD DOS AGENTES 2.0 (02/12/2026). Pedido dele, vendo a
// "Equipe comercial" da LIFE: "algumas funcionárias… são um pouco
// indisciplinadas… eu gostaria de ter um monitoramento mais completo, mais a
// fundo delas… dentro de análises… mais inspirada ali no meu painel 3…
// evite uma horizontalização muito grande de indicadores… coloca a sanfona
// em alguns lugares… o da semana, o do mês… ficou muito bom… leva então a
// tecnologia da Life para Civico aprimorada".
// A tela: cabeçalho com a equipe somada → a equipe lado a lado (um cartão
// por pessoa, tocar escolhe) → tudo da pessoa escolhida em sanfonas.
// Servidor: GET crm/team_monitor (Crm::TeamResponse). Acesso: o mesmo nó do
// Dashboard dos Agentes (relatorios.agentes).
import { ref, computed, watch, onMounted, onBeforeUnmount } from 'vue';
import CrmAPI from 'dashboard/api/crm';
import { periodParams } from 'dashboard/helper/cevicoPeriod';
import Ag2Cabecalho from 'dashboard/components-next/cevico/agentes2/Ag2Cabecalho.vue';
import Ag2Equipe from 'dashboard/components-next/cevico/agentes2/Ag2Equipe.vue';
import Ag2Pessoa from 'dashboard/components-next/cevico/agentes2/Ag2Pessoa.vue';

const CHAVE_PERIODO = 'cevico:agentes2:periodo';
const CHAVE_PESSOA = 'cevico:agentes2:pessoa';
const CHAVE_ADMINS = 'cevico:agentes2:admins';
const ler = (chave, padrao) => {
  try {
    const v = JSON.parse(localStorage.getItem(chave) || 'null');
    return v ?? padrao;
  } catch {
    return padrao;
  }
};
const gravar = (chave, valor) => {
  try {
    localStorage.setItem(chave, JSON.stringify(valor));
  } catch {
    // sem memória do navegador: segue sem lembrar
  }
};

const periodoSalvo = ler(CHAVE_PERIODO, null);
const periodo = ref(
  periodoSalvo?.preset
    ? periodoSalvo
    : { preset: 'last_month', from: '', to: '' }
);
// administradores (Guilherme, Dr. Henrique) ficam fora por padrão
const admins = ref(ler(CHAVE_ADMINS, false) === true);
const dados = ref(null);
const carregando = ref(true);
const erro = ref('');
// ⚡ item 456: período longo que o servidor ainda não tinha pronto vem como
// `calculando: true`; a tela mostra o aviso e pergunta de novo (de 4 em 4 s,
// até ~3 min). Um tropeço de rede na primeira tentativa também tenta de novo.
const calculando = ref(false);
const ESPERA_MS = 4000;
const TENTATIVAS = 45;
let seq = 0;
let relogio = null;

const carregar = async (tentativa = 0) => {
  clearTimeout(relogio);
  if (tentativa === 0) seq += 1;
  const meu = seq;
  carregando.value = true;
  const deNovo = () => {
    relogio = setTimeout(() => carregar(tentativa + 1), ESPERA_MS);
  };
  try {
    const { data } = await CrmAPI.getTeamMonitor({
      ...periodParams(periodo.value),
      ...(admins.value ? { admins: 1 } : {}),
    });
    if (meu !== seq) return;
    if (data?.calculando && tentativa < TENTATIVAS) {
      calculando.value = true;
      deNovo();
      return;
    }
    calculando.value = false;
    dados.value = data?.calculando ? dados.value : data || {};
    erro.value = data?.calculando ? 'falhou' : '';
  } catch (e) {
    if (meu !== seq) return;
    const status = e?.response?.status;
    if (status !== 403 && tentativa < 2) {
      deNovo();
      return;
    }
    calculando.value = false;
    erro.value = status === 403 ? 'sem_acesso' : 'falhou';
  }
  if (meu === seq) carregando.value = false;
};
onBeforeUnmount(() => clearTimeout(relogio));

watch(
  () => JSON.stringify(periodo.value),
  () => {
    gravar(CHAVE_PERIODO, periodo.value);
    dados.value = null;
    carregar();
  }
);
const trocarAdmins = v => {
  admins.value = v;
  gravar(CHAVE_ADMINS, v);
  dados.value = null;
  carregar();
};
onMounted(() => carregar());

const pessoas = computed(() => dados.value?.people || []);
const escolhida = ref(ler(CHAVE_PESSOA, null));
const pessoa = computed(
  () =>
    pessoas.value.find(p => String(p.id) === String(escolhida.value)) ||
    pessoas.value[0] ||
    null
);
const escolher = p => {
  escolhida.value = p.id;
  gravar(CHAVE_PESSOA, p.id);
};
// do "O que olhar primeiro": escolhe e desce até a pessoa
const escolherERolar = p => {
  escolher(p);
  requestAnimationFrame(() =>
    document
      .querySelector('.ag2-faixa')
      ?.scrollIntoView({ behavior: 'smooth', block: 'start' })
  );
};
</script>

<template>
  <!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
  <div class="cv-page p3 h-full w-full overflow-y-auto">
    <div
      class="p3-raiz ag2-raiz cv-blue max-w-none mx-auto p-4 sm:p-6 2xl:px-10"
    >
      <Ag2Cabecalho
        class="p3-secao"
        :dados="dados"
        :carregando="carregando"
        :periodo="periodo"
        @update:periodo="v => (periodo = v)"
        @escolher="escolherERolar"
      />

      <p
        v-if="erro === 'sem_acesso'"
        class="p3-vidro p3-vidro-pad p3-sub p3-secao flex items-center gap-3"
      >
        <span class="i-lucide-lock text-lg flex-none" aria-hidden="true" />
        Esta tela é só para quem acompanha a equipe.
      </p>
      <div
        v-else-if="erro === 'falhou' && !dados"
        class="p3-vidro p3-vidro-pad p3-secao flex flex-wrap items-center gap-3"
      >
        <p class="p3-sub m-0">Não consegui carregar os números.</p>
        <button type="button" class="p3-botao" @click="carregar()">
          <span class="i-lucide-refresh-cw" aria-hidden="true" />
          Tentar de novo
        </button>
      </div>

      <div
        v-else-if="calculando && !dados"
        class="p3-vidro p3-vidro-pad p3-secao flex items-center gap-3"
        role="status"
      >
        <span
          class="i-lucide-loader-circle animate-spin text-xl flex-none"
          aria-hidden="true"
        />
        <p class="p3-sub m-0">
          Calculando os números deste período. Na primeira vez leva até um
          minuto; a tela atualiza sozinha.
        </p>
      </div>

      <template v-else-if="dados">
        <p
          v-if="!pessoas.length && !carregando"
          class="p3-vidro p3-vidro-pad p3-sub p3-secao"
        >
          Ninguém da equipe escreveu para pacientes neste período.
        </p>
        <template v-else>
          <Ag2Equipe
            class="p3-secao"
            :pessoas="pessoas"
            :escolhida="pessoa"
            :dados="dados"
            :admins="admins"
            @escolher="escolher"
            @admins="trocarAdmins"
          />
          <Ag2Pessoa
            v-if="pessoa"
            :key="pessoa.id"
            :pessoa="pessoa"
            :dados="dados"
          />
        </template>
      </template>
    </div>
  </div>
</template>

<style scoped>
.cv-page.p3 .ag2-raiz > :last-child {
  margin-bottom: 24px;
}
</style>
