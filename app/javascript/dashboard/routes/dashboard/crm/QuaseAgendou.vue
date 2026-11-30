<script setup>
// 🔎 ITEM 433 — "QUASE AGENDOU" (vigia do agendamento). Quem QUIS marcar a
// avaliação e ficou sem consulta: horário recusado pelo sistema, "reservado"
// que não foi gravado, parou a um passo, ficou sem resposta, dia/horário
// negado. A varredura mora no servidor (Crm::SchedulingWatch, a cada 15 min);
// aqui a equipe vê, abre a conversa e marca "Visto" ou "Descartar" (quem vê
// a tela de Agendamentos pode marcar; fica gravado quem marcou).
// Entra na tela de Agendamentos (que já rola até o fim e cabe em 375 px).
//
// 📡 ITEM 434 — RADAR DO AGENDAMENTO: com o radar ligado, quem abre os casos
// é a leitura da IA (veredito), não as regras de texto. A lista mostra o
// veredito, o que o radar fez (ou faria, na sombra) e ganha a aba "Leituras da
// IA": tudo o que foi lido em cada passada, com o placar e o custo, para
// conferir o acerto antes de ligar o modo ativo.
// Com a prop `painel` a mesma lista entra no Meu Painel da responsável (só os
// casos em aberto e vistos; some quando não há nenhum).
import { ref, computed, onMounted } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useAlert } from 'dashboard/composables';
import { frontendURL } from 'dashboard/helper/URLHelper';
import CrmAPI from 'dashboard/api/crm';

const props = defineProps({
  // versão enxuta para o Meu Painel (sem configuração, sem auditoria)
  painel: { type: Boolean, default: false },
});

const route = useRoute();
const router = useRouter();

const data = ref(null);
const loading = ref(false);
const loadError = ref('');
const busyId = ref(0);
const tab = ref('aberto');
const scanning = ref(false);

const load = async () => {
  loading.value = true;
  loadError.value = '';
  try {
    const { data: body } = await CrmAPI.getSchedulingWatch();
    data.value = body;
  } catch {
    loadError.value = 'Não consegui carregar a lista de quem quase agendou.';
  } finally {
    loading.value = false;
  }
};
onMounted(load);

// 📡 radar: ligado (sombra ou ativo) ele assume a lista no lugar das regras
const radar = computed(() => data.value?.radar || {});
const radarOn = computed(() => radar.value.config?.enabled === true);
const radarActive = computed(
  () => radarOn.value && radar.value.config?.mode === 'ativo'
);
const watchOn = computed(() => data.value?.config?.enabled === true);
const enabled = computed(() => watchOn.value || radarOn.value);
const active = computed(() =>
  radarOn.value ? radarActive.value : data.value?.config?.mode === 'ativo'
);
const counts = computed(() => data.value?.counts || {});
// quem precisa de gente vem primeiro
const rows = computed(() =>
  [...(data.value?.rows || [])].sort(
    (a, b) => Number(!!b.precisa_gente) - Number(!!a.precisa_gente)
  )
);

// em aberto = ninguém viu ainda; vistos = alguém marcou; fechados = agendou, resolveu ou expirou
const TABS = computed(() => {
  const list = [
    { key: 'aberto', label: 'Em aberto' },
    { key: 'visto', label: 'Vistos' },
  ];
  if (props.painel) return list;
  list.push({ key: 'fechado', label: 'Fechados' });
  if (radarOn.value) list.push({ key: 'leituras', label: 'Leituras da IA' });
  return list;
});
const tabOf = row => {
  if (row.status === 'aberto' || row.status === 'visto') return row.status;
  return 'fechado';
};
const tabCount = key => rows.value.filter(r => tabOf(r) === key).length;
const visible = computed(() => rows.value.filter(r => tabOf(r) === tab.value));
// no Meu Painel o bloco só aparece quando há alguém esperando
const show = computed(() => {
  if (!data.value) return false;
  if (props.painel)
    return enabled.value && tabCount('aberto') + tabCount('visto') > 0;
  return enabled.value || data.value.can_configure;
});
const statusChip = computed(() => {
  if (radarOn.value) {
    return radarActive.value
      ? { text: 'radar ativo', tone: 'cv-green' }
      : { text: 'radar em sombra', tone: 'cv-amber' };
  }
  return active.value
    ? { text: 'vigia ativo', tone: 'cv-green' }
    : { text: 'vigia em modo lista', tone: 'cv-slate' };
});

// ── 📡 aba "Leituras da IA" (auditoria do radar; carrega só quando abre) ──
const audit = ref(null);
const auditLoading = ref(false);
const auditFilter = ref('todos');
const loadAudit = async () => {
  auditLoading.value = true;
  try {
    const { data: body } = await CrmAPI.getSchedulingWatch({ audit: 1 });
    audit.value = body.radar?.rows || [];
    data.value = { ...data.value, radar: body.radar };
  } catch {
    audit.value = [];
    useAlert('Não consegui carregar as leituras da IA.');
  } finally {
    auditLoading.value = false;
  }
};
const openTab = key => {
  tab.value = key;
  if (key === 'leituras' && audit.value === null) loadAudit();
};
const vereditos = computed(() => radar.value.vereditos || {});
const auditCount = key =>
  (audit.value || []).filter(r => key === 'todos' || r.veredito === key).length;
const auditRows = computed(() =>
  (audit.value || []).filter(
    r => auditFilter.value === 'todos' || r.veredito === auditFilter.value
  )
);
const VERDICT_TONE = {
  agendar_agora: 'cv-green',
  retomar: 'cv-blue',
  equipe: 'cv-amber',
  encerrar: 'cv-red',
  adiou: 'cv-slate',
  nada: 'cv-slate',
};
// "Devolveu ao Atendente para retomar" × "Na sombra, faria: …"
const auditAction = row => {
  const label = row.acao_rotulo || 'Lido, sem decisão ainda';
  if (row.feito) return label;
  // espera (teto, horário, sem modelo) e "nada" não são ação: sem o "faria"
  const waits = ['nada', 'limite', 'aguardando', 'precisa_modelo'];
  if (row.modo === 'sombra' && row.acao && !waits.includes(row.acao))
    return `Na sombra, faria: ${label}`;
  return label;
};
const lastPass = computed(() => (radar.value.passes || [])[0] || null);
const SCORE = [
  ['lidas', 'lidas'],
  ['agendar', 'para agendar'],
  ['retomadas', 'retomadas'],
  ['modelos', 'modelos'],
  ['encerradas', 'encerradas'],
  ['adiadas', 'adiadas'],
  ['equipe', 'para a equipe'],
  ['sem_acao', 'sem ação'],
];
const passLabel = pass => {
  const [date, time] = String(pass.slot || '').split(' ');
  const [, month, day] = (date || '').split('-');
  return `${day}/${month} às ${time}`;
};
const money = value => `US$ ${Number(value || 0).toFixed(3)}`;

// cor do motivo: quem precisa de gente em âmbar, o que a IA retoma em azul
const toneOf = row => (row.tipo === 'equipe' ? 'cv-amber' : 'cv-blue');
const ACTION_ICONS = {
  aguardando: 'i-lucide-hourglass',
  retomou: 'i-lucide-bot',
  tarefa: 'i-lucide-clipboard-list',
  modelo: 'i-lucide-message-square-warning',
};
const CLOSED = {
  agendou: {
    label: 'Agendou',
    tone: 'cv-green',
    icon: 'i-lucide-calendar-check',
  },
  resolvido: { label: 'Resolvido', tone: 'cv-slate', icon: 'i-lucide-check' },
  expirado: {
    label: 'Ninguém viu',
    tone: 'cv-red',
    icon: 'i-lucide-alarm-clock-off',
  },
};
const actionText = row => {
  if (CLOSED[row.status]) {
    return row.status === 'agendou' && row.retomada_at
      ? 'Agendou depois da retomada'
      : CLOSED[row.status].label;
  }
  if (row.acao === 'aguardando') {
    // 📡 caso do radar: o que ele faria (sombra) ou por que está esperando (ativo)
    if (row.fonte === 'radar' && row.faria) {
      return radarActive.value || row.espera
        ? row.faria
        : `Na sombra, faria: ${row.faria}`;
    }
    if (radarOn.value) return 'Aguardando a próxima passada do radar';
    return active.value
      ? 'Aguardando a vez'
      : 'Só na lista (vigia em modo lista)';
  }
  if (row.acao === 'tarefa' && row.task_id)
    return `Abriu a tarefa #${row.task_id}`;
  return row.acao_rotulo || row.acao;
};
const actionIcon = row =>
  CLOSED[row.status]?.icon || ACTION_ICONS[row.acao] || 'i-lucide-circle';

// "há 2 h", "há 3 dias"
const ago = iso => {
  if (!iso) return '';
  const minutes = Math.max(0, Math.round((Date.now() - new Date(iso)) / 60000));
  if (minutes < 60) return `há ${minutes} min`;
  const hours = Math.round(minutes / 60);
  if (hours < 48) return `há ${hours} h`;
  return `há ${Math.round(hours / 24)} dias`;
};

const openConversation = row => {
  router.push(
    frontendURL(
      `accounts/${route.params.accountId}/conversations/${row.conversation_id}`
    )
  );
};

const mark = async (row, status) => {
  if (busyId.value) return;
  busyId.value = row.conversation_id;
  try {
    const { data: updated } = await CrmAPI.markSchedulingWatch(
      row.conversation_id,
      status
    );
    data.value.rows = rows.value
      .map(r => (r.conversation_id === row.conversation_id ? updated : r))
      .filter(r => r.status !== 'descartado');
    useAlert(status === 'visto' ? 'Marcado como visto' : 'Caso descartado');
    load();
  } catch {
    useAlert('Não consegui gravar. Tente de novo.');
  } finally {
    busyId.value = 0;
  }
};

const scan = async () => {
  if (scanning.value) return;
  scanning.value = true;
  try {
    await CrmAPI.scanSchedulingWatch();
    useAlert('Varredura pedida. A lista atualiza em instantes.');
    setTimeout(load, 8000);
  } catch {
    useAlert('Não consegui pedir a varredura.');
  } finally {
    scanning.value = false;
  }
};

const EMPTY = {
  aberto: 'Ninguém ficou para trás: nenhum caso em aberto.',
  visto: 'Nenhum caso marcado como visto.',
  fechado: 'Nenhum caso fechado nos últimos 7 dias.',
};
const subtitle = computed(() => {
  if (props.painel)
    return 'Paciente que quis marcar a avaliação e ficou sem consulta. Quem precisa de você vem primeiro.';
  if (radarOn.value)
    return 'Paciente que quis marcar a avaliação e terminou sem consulta. Quem lê as conversas é a IA do radar, nas passadas de horário fixo; os casos fecham sozinhos quando a consulta entra, a equipe assume ou o paciente volta.';
  return 'Paciente que quis marcar a avaliação e terminou sem consulta. A varredura roda a cada 15 minutos nas caixas do Atendente de Agendamento.';
});
</script>

<template>
  <!-- desligado: quem não configura não vê nada; o administrador vê o atalho -->
  <div>
    <section v-if="show" class="cv-ag-block cv-quase p-4 sm:p-7 mb-8">
      <div class="flex flex-wrap items-center gap-2.5 mb-1">
        <span class="i-lucide-radar text-lg text-amber-600" />
        <h2 class="cv-ag-block-title !mb-0">Quase agendou</h2>
        <span
          v-if="enabled"
          class="cv-chip quase-estado"
          :class="statusChip.tone"
        >
          {{ statusChip.text }}
        </span>
        <span
          v-if="loading"
          class="i-lucide-loader-2 text-sm animate-spin text-n-slate-10"
        />
        <button
          v-if="enabled && data.can_configure && !painel"
          class="cv-btn cv-btn-sm sm:ml-auto"
          :disabled="scanning"
          @click="scan"
        >
          <span class="i-lucide-scan-search text-xs" />
          Varrer agora
        </button>
      </div>
      <p class="cv-ag-block-sub block quase-sub">{{ subtitle }}</p>

      <div
        v-if="!enabled"
        class="cv-sub cv-slate p-4 mt-4 text-xs text-n-slate-11"
      >
        O vigia e o radar do agendamento estão <b>desligados</b>. Para ligar:
        Automações → Agentes de IA → Radar do agendamento (ou Vigia do
        agendamento).
      </div>

      <template v-else>
        <div
          v-if="loadError"
          class="cv-sub cv-red p-3 mt-4 text-xs text-n-slate-11"
        >
          {{ loadError }}
          <button class="cv-btn cv-btn-sm ml-2" @click="load">
            Tentar de novo
          </button>
        </div>

        <!-- contadores -->
        <div class="grid grid-cols-2 sm:grid-cols-4 gap-2 mt-4">
          <div class="cv-stat cv-amber text-center">
            <p class="text-xl font-bold text-n-slate-12 m-0 quase-n-abertos">
              {{ counts.abertos || 0 }}
            </p>
            <p class="text-[11px] text-n-slate-10 m-0">
              em aberto · {{ counts.abertos_hoje || 0 }} de hoje
            </p>
          </div>
          <div class="cv-stat cv-blue text-center">
            <p class="text-xl font-bold text-n-slate-12 m-0 quase-n-retomados">
              {{ counts.retomados || 0 }}
            </p>
            <p class="text-[11px] text-n-slate-10 m-0">retomados pela IA</p>
          </div>
          <div class="cv-stat cv-green text-center">
            <p class="text-xl font-bold text-n-slate-12 m-0 quase-n-agendaram">
              {{ counts.agendaram_retomada || 0 }}
            </p>
            <p class="text-[11px] text-n-slate-10 m-0">
              agendaram depois da retomada
            </p>
          </div>
          <div class="cv-stat cv-slate text-center">
            <p class="text-xl font-bold text-n-slate-12 m-0 quase-n-gente">
              {{ counts.precisa_gente || 0 }}
            </p>
            <p class="text-[11px] text-n-slate-10 m-0">
              precisam de gente · {{ counts.tarefas || 0 }} tarefas ·
              {{ counts.precisa_modelo || 0 }} sem modelo
            </p>
          </div>
        </div>
        <p v-if="counts.expirados" class="text-[11px] text-red-600 mt-2 mb-0">
          {{ counts.expirados }} caso(s) saíram do alcance sem ninguém ver (aba
          Fechados).
        </p>

        <div class="cv-seg cv-seg-sm flex-wrap mt-4">
          <button
            v-for="t in TABS"
            :key="t.key"
            class="cv-seg-item"
            :class="tab === t.key ? 'cv-seg-on' : ''"
            @click="openTab(t.key)"
          >
            {{ t.label }}
            <span v-if="t.key !== 'leituras'" class="opacity-70">
              {{ tabCount(t.key) }}
            </span>
          </button>
        </div>

        <!-- 📡 item 434: LEITURAS DA IA (auditoria do radar) -->
        <div v-if="tab === 'leituras'" class="mt-3 quase-leituras">
          <div v-if="lastPass" class="cv-sub cv-slate p-3 quase-placar">
            <p class="text-xs font-semibold text-n-slate-12 m-0">
              Última passada: {{ passLabel(lastPass) }}
              <span class="font-normal text-n-slate-10">
                · {{ lastPass.mode === 'ativo' ? 'ativo' : 'sombra' }} ·
                {{ money(lastPass.custo) }}
              </span>
            </p>
            <p
              class="text-[11px] text-n-slate-11 mt-1 mb-0 flex flex-wrap gap-x-3 gap-y-0.5"
            >
              <span v-for="[key, label] in SCORE" :key="key">
                <b>{{ lastPass[key] || 0 }}</b> {{ label }}
              </span>
            </p>
          </div>
          <p class="text-[11px] text-n-slate-10 mt-2 mb-0">
            O que a IA leu em cada conversa, o que decidiu e o que foi feito. Na
            sombra nada é enviado: aparece o que ela <b>faria</b>. Abra a
            conversa e confira se concorda.
          </p>
          <div class="cv-seg cv-seg-sm flex-wrap mt-2">
            <button
              class="cv-seg-item"
              :class="auditFilter === 'todos' ? 'cv-seg-on' : ''"
              @click="auditFilter = 'todos'"
            >
              Todas
              <span class="opacity-70">{{ auditCount('todos') }}</span>
            </button>
            <button
              v-for="(meta, key) in vereditos"
              :key="key"
              class="cv-seg-item"
              :class="auditFilter === key ? 'cv-seg-on' : ''"
              @click="auditFilter = key"
            >
              {{ meta.rotulo }}
              <span class="opacity-70">{{ auditCount(key) }}</span>
            </button>
          </div>
          <div v-if="auditLoading" class="p-6 text-center text-n-slate-10">
            <span class="i-lucide-loader-2 text-lg animate-spin" />
          </div>
          <div
            v-else-if="!auditRows.length"
            class="cv-sub p-6 mt-3 text-center text-n-slate-10"
          >
            <p class="text-sm m-0">
              Nenhuma leitura ainda. Elas aparecem depois da primeira passada.
            </p>
          </div>
          <ul v-else class="list-none p-0 m-0 mt-3 space-y-2">
            <li
              v-for="row in auditRows"
              :key="`l-${row.conversation_id}`"
              class="cv-row quase-leitura p-3 flex flex-col sm:flex-row sm:items-start gap-2 sm:gap-3"
              :class="VERDICT_TONE[row.veredito] || 'cv-slate'"
            >
              <div class="flex-1 min-w-0">
                <div class="flex items-center gap-1.5 flex-wrap">
                  <p
                    class="text-sm font-semibold text-n-slate-12 m-0 break-words min-w-0 max-w-full"
                  >
                    {{ row.name }}
                  </p>
                  <span class="cv-chip">{{ row.rotulo }}</span>
                  <span class="text-[11px] text-n-slate-10">
                    {{ row.inbox }} · lida {{ ago(row.lido_at) }}
                  </span>
                </div>
                <p
                  class="text-xs text-n-slate-11 leading-relaxed mt-1 mb-0 break-words"
                >
                  {{ row.leitura }}
                </p>
                <p
                  v-if="row.detalhe?.dia"
                  class="text-[11px] text-n-slate-11 mt-1 mb-0 break-words"
                >
                  Escolheu
                  {{ row.detalhe.dia.split('-').reverse().join('/') }} às
                  {{ row.detalhe.hora }} ({{ row.detalhe.unidade }}): "{{
                    row.detalhe.evidencia
                  }}"
                </p>
                <p
                  v-else-if="row.detalhe?.retomar_de || row.detalhe?.motivo"
                  class="text-[11px] text-n-slate-11 mt-1 mb-0 break-words"
                >
                  {{ row.detalhe.retomar_de || row.detalhe.motivo }}
                </p>
                <p
                  class="text-[11px] text-n-slate-10 mt-1 mb-0 flex items-start gap-1"
                >
                  <span
                    :class="row.feito ? 'i-lucide-check' : 'i-lucide-eye'"
                    class="text-xs flex-shrink-0 mt-0.5"
                  />
                  <span class="min-w-0 break-words">
                    <b class="quase-leitura-acao">{{ auditAction(row) }}</b>
                    <span v-if="row.nota"> · {{ row.nota }}</span>
                    <span> · confiança {{ row.confianca }}</span>
                    <span> · {{ money(row.custo) }}</span>
                  </span>
                </p>
              </div>
              <button
                class="cv-btn cv-btn-sm flex-shrink-0 self-start"
                @click="openConversation(row)"
              >
                <span class="i-lucide-message-circle text-xs" />
                Conversa
              </button>
            </li>
          </ul>
        </div>

        <div
          v-else-if="!visible.length"
          class="cv-sub p-6 mt-3 text-center text-n-slate-10"
        >
          <span class="i-lucide-badge-check text-2xl block mx-auto mb-1" />
          <p class="text-sm m-0">{{ EMPTY[tab] }}</p>
        </div>

        <ul v-else class="list-none p-0 m-0 mt-3 space-y-2">
          <li
            v-for="row in visible"
            :key="row.conversation_id"
            class="cv-row quase-row p-3 flex flex-col sm:flex-row sm:items-start gap-2 sm:gap-3"
            :class="toneOf(row)"
          >
            <div class="flex-1 min-w-0">
              <div class="flex items-center gap-1.5 flex-wrap">
                <p
                  class="text-sm font-semibold text-n-slate-12 m-0 break-words min-w-0 max-w-full"
                >
                  {{ row.name }}
                </p>
                <span class="cv-chip">{{ row.rotulo }}</span>
                <span class="text-[11px] text-n-slate-10">
                  {{ row.inbox }} · {{ ago(row.desde) }}
                </span>
              </div>
              <p
                class="text-xs text-n-slate-11 leading-relaxed mt-1 mb-0 break-words"
              >
                {{ row.resumo }}
              </p>
              <p
                class="text-[11px] text-n-slate-10 mt-1 mb-0 flex items-start gap-1"
              >
                <span
                  :class="actionIcon(row)"
                  class="text-xs flex-shrink-0 mt-0.5"
                />
                <span class="min-w-0 break-words">
                  <b class="quase-acao">{{ actionText(row) }}</b>
                  <span v-if="row.acao_at && !CLOSED[row.status]">
                    · {{ ago(row.acao_at) }}
                  </span>
                  <span v-if="row.acao_nota"> · {{ row.acao_nota }}</span>
                  <span v-if="row.fechado_motivo">
                    · {{ row.fechado_motivo }}
                  </span>
                  <span v-if="row.visto_por">
                    · visto por {{ row.visto_por }}
                  </span>
                </span>
              </p>
            </div>
            <div class="flex items-center gap-1.5 flex-wrap flex-shrink-0">
              <button
                class="cv-btn cv-btn-sm quase-abrir"
                @click="openConversation(row)"
              >
                <span class="i-lucide-message-circle text-xs" />
                Conversa
              </button>
              <template
                v-if="row.status === 'aberto' || row.status === 'visto'"
              >
                <button
                  v-if="row.status === 'aberto'"
                  class="cv-btn cv-btn-sm cv-green quase-visto"
                  :disabled="busyId === row.conversation_id"
                  @click="mark(row, 'visto')"
                >
                  <span class="i-lucide-eye text-xs" />
                  Visto
                </button>
                <button
                  class="cv-btn cv-btn-sm cv-btn-ghost quase-descartar"
                  :disabled="busyId === row.conversation_id"
                  @click="mark(row, 'descartado')"
                >
                  Descartar
                </button>
              </template>
            </div>
          </li>
        </ul>
        <p
          v-if="data.last_run?.at"
          class="text-[11px] text-n-slate-9 mt-3 mb-0"
        >
          Última conferência {{ ago(data.last_run.at) }} · lista dos últimos 7
          dias.
        </p>
      </template>
    </section>
  </div>
</template>
