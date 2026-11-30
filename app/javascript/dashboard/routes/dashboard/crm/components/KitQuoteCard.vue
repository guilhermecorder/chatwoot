<script setup>
// 📦 Caixa de um orçamento guardado (Gerador de proposta, LIFE · 12/11): cliente, valor, até quando
// vale (7 dias), se já foi enviado, os PDFs e as ações (marcar como enviada, abrir o cliente, excluir).
import { computed, reactive, ref } from 'vue';
import { useAlert } from 'dashboard/composables';
import CrmAPI from 'dashboard/api/crm';
import { formatMoney as reais } from 'dashboard/helper/proposalBuilder';

const props = defineProps({
  // { id, cliente: { id, nome }, valor, tipo, margem, na_faixa, criado_em, por, enviado_em, valida_ate, valido, arquivos }
  orcamento: { type: Object, required: true },
  mostrarCliente: { type: Boolean, default: true },
  podeEditar: { type: Boolean, default: false },
  ocupado: { type: Boolean, default: false },
  // lixeira (só o dono vê): mostra quem excluiu e o motivo, e o botão Restaurar
  naLixeira: { type: Boolean, default: false },
});
const emit = defineEmits([
  'enviar',
  'abrir',
  'excluir',
  'restaurar',
  'whatsapp',
  'editar',
]);

const NOME_TIPO = {
  micro: 'Micro inversor',
  string: 'Inversor string',
  hibrido: 'Inversor híbrido',
};
const dia = iso =>
  iso
    ? new Date(iso).toLocaleString('pt-BR', {
        day: '2-digit',
        month: '2-digit',
        hour: '2-digit',
        minute: '2-digit',
      })
    : '';
const soDia = iso =>
  iso
    ? new Date(iso).toLocaleDateString('pt-BR', {
        day: '2-digit',
        month: '2-digit',
      })
    : '';
const pct = v =>
  `${new Intl.NumberFormat('pt-BR', { maximumFractionDigits: 1 }).format((v || 0) * 100)}%`;

// enviado (verde) · valendo (laranja) · vencido (cinza)
const situacao = computed(() => {
  const o = props.orcamento;
  if (props.naLixeira) {
    return {
      cor: '#dc2626',
      icone: 'i-lucide-trash-2',
      texto: `Excluído em ${dia(o.excluido_em)}`,
    };
  }
  if (!o.enviado_em && o.aguardando_envio) {
    return {
      cor: '#2563eb',
      icone: 'i-lucide-hourglass',
      texto: 'Aguardando o cliente responder',
    };
  }
  if (o.enviado_em) {
    return {
      cor: '#16a34a',
      icone: 'i-lucide-send',
      texto: `Enviado em ${dia(o.enviado_em)}`,
    };
  }
  if (o.valido) {
    return {
      cor: '#ea580c',
      icone: 'i-lucide-clock',
      texto: `Vale até ${soDia(o.valida_ate)}`,
    };
  }
  return {
    cor: '#64748b',
    icone: 'i-lucide-calendar-x',
    texto: `Venceu em ${soDia(o.valida_ate)}`,
  };
});

// excluir = mandar para a lixeira, com o motivo (fica registrado quem excluiu)
const excluir = () => {
  const o = props.orcamento;
  // eslint-disable-next-line no-alert
  const motivo = window.prompt(
    `Excluir o orçamento de ${reais(o.valor)}${o.cliente?.nome ? ` de ${o.cliente.nome}` : ''}?\n\nEle vai para a lixeira e fica registrado quem excluiu. Qual o motivo?`
  );
  if (motivo === null) return;
  if (!motivo.trim()) {
    // eslint-disable-next-line no-alert
    window.alert('Escreva o motivo para excluir.');
    return;
  }
  emit('excluir', o, motivo.trim());
};
// ✏️ editar (13/11): nome, cidade/UF, telhado e validade; os PDFs saem de novo
const editando = ref(false);
const form = reactive({
  nome: '',
  cidade: '',
  uf: '',
  telhado: '',
  validade_dias: 7,
});
const abrirEdicao = () => {
  const e = props.orcamento.editavel || {};
  Object.assign(form, {
    nome: e.nome || props.orcamento.cliente?.nome || '',
    cidade: e.cidade || '',
    uf: e.uf || '',
    telhado: e.telhado || '',
    validade_dias: e.validade_dias || 7,
  });
  editando.value = true;
};
const salvarEdicao = () => {
  if (!form.nome.trim()) return;
  emit('editar', props.orcamento, { ...form });
  editando.value = false;
};
// 💬 mensagem de fechamento com os números da proposta (16/11, Guilherme: "um botão para gerar automático, puxar esses
// números do orçamento? E os que têm validade"): prévia → enviar na conversa do cliente
const fechamento = ref(null); // { tipo, texto, falta, janela_aberta, modelo_aprovado, tem_conversa }
// 30/11 (Guilherme: "fica muito poluído"): os dois botões da mensagem de fechamento ficam recolhidos
const fechamentoAberto = ref(false);
const alternarFechamento = () => {
  fechamentoAberto.value = !fechamentoAberto.value;
  if (!fechamentoAberto.value) fechamento.value = null;
};
const nomeArquivo = a => {
  if (String(a.tipo).startsWith('image/')) return 'Resumo';
  return /justific/i.test(a.nome) ? 'Justificativa' : 'Proposta';
};
const iconeArquivo = a =>
  String(a.tipo).startsWith('image/') ? 'i-lucide-image' : 'i-lucide-file-text';
const fechamentoOcupado = ref(false);
const erroDe = (e, padrao) => e?.response?.data?.error || padrao;
const abrirFechamento = async tipo => {
  if (fechamento.value?.tipo === tipo) {
    fechamento.value = null;
    return;
  }
  fechamentoOcupado.value = true;
  try {
    const { data } = await CrmAPI.getKitQuoteFollowup(props.orcamento.id, tipo);
    fechamento.value = data;
  } catch (e) {
    useAlert(erroDe(e, 'Não foi possível montar a mensagem.'));
  } finally {
    fechamentoOcupado.value = false;
  }
};
const podeMandarFechamento = computed(() => {
  const f = fechamento.value;
  return !!f?.texto && f.tem_conversa && (f.janela_aberta || f.modelo_aprovado);
});
const avisoFechamento = computed(() => {
  const f = fechamento.value;
  if (!f) return '';
  if (!f.texto) return `Esta proposta não tem ${f.falta.join(' e ')}.`;
  if (!f.tem_conversa) return 'Este cliente não tem conversa no WhatsApp.';
  if (f.janela_aberta) return 'A conversa está aberta: sai como mensagem.';
  if (f.modelo_aprovado)
    return 'Fora da janela de 24 h: sai como modelo aprovado.';
  return 'Fora da janela de 24 h e o modelo ainda aguarda aprovação da Meta. Quando o cliente responder, dá para mandar.';
});
const mandarFechamento = async () => {
  if (!podeMandarFechamento.value) return;
  fechamentoOcupado.value = true;
  try {
    await CrmAPI.sendKitQuoteFollowup(
      props.orcamento.id,
      fechamento.value.tipo
    );
    useAlert('Mensagem enviada na conversa do cliente.');
    fechamento.value = null;
  } catch (e) {
    useAlert(erroDe(e, 'Não foi possível enviar a mensagem.'));
  } finally {
    fechamentoOcupado.value = false;
  }
};

const TXT = {
  fechamento: 'Mensagem de fechamento',
  fechamentoCurto: 'Fechamento',
  fechPagamento: 'Forma de pagamento',
  fechPrazo: 'Prazo',
  fechPagamentoDica:
    'Financiamento × cartão em 6x sem juros, com os números desta proposta.',
  fechPrazoDica:
    'Até quando o orçamento vale e quanto ele deixa de economizar por mês.',
  fechMandar: 'Mandar no WhatsApp',
  editar: 'Editar',
  editarDica:
    'Corrigir nome, cidade, telhado ou validade. Os PDFs são gerados de novo.',
  salvar: 'Salvar e gerar os PDFs',
  cancelar: 'Cancelar',
  fNome: 'Nome do cliente',
  fCidade: 'Cidade',
  fUf: 'UF',
  fTelhado: 'Tipo de telhado',
  fValidade: 'Vale por (dias)',
  geradoPor: 'por',
  semArquivos: 'Sem PDF guardado',
  marcarEnviada: 'Marcar como enviada',
  abrir: 'Abrir',
  piso: 'piso',
  pisoDica: 'Piso para negociar (lucro de 20%)',
  fechamentoDica: 'Mensagem de fechamento: forma de pagamento ou prazo',
  whats: 'Enviar pelo WhatsApp',
  whatsDica:
    'Manda a proposta, o resumo e a pergunta de fechamento. Fora da janela de 24 h, manda antes o aviso "seu orçamento está pronto".',
  alguem: 'Alguém',
  excluiu: 'excluiu',
  restaurar: 'Restaurar',
  excluir: 'Excluir',
  lucro: 'lucro',
};
</script>

<template>
  <article class="qc" :style="{ '--s': situacao.cor }">
    <header class="qc-top">
      <span class="qc-badge">
        <span :class="situacao.icone" />
        {{ situacao.texto }}
      </span>
      <span v-if="orcamento.tipo" class="qc-tag">
        {{ NOME_TIPO[orcamento.tipo] || orcamento.tipo }}
      </span>
    </header>

    <div class="qc-main">
      <p v-if="mostrarCliente" class="qc-nome">
        {{ orcamento.cliente?.nome || 'Cliente' }}
      </p>
      <p class="qc-valor">{{ reais(orcamento.valor) }}</p>
      <div class="qc-nums">
        <span
          class="qc-num"
          :class="orcamento.na_faixa ? 'qc-num-ok' : 'qc-num-bad'"
        >
          {{ TXT.lucro }} <b>{{ pct(orcamento.margem) }}</b>
        </span>
        <span
          v-if="orcamento.piso?.valor"
          class="qc-num qc-num-piso"
          :title="TXT.pisoDica"
        >
          {{ TXT.piso }} <b>{{ reais(orcamento.piso.valor) }}</b>
        </span>
      </div>
    </div>

    <div v-if="orcamento.arquivos?.length" class="qc-docs">
      <a
        v-for="a in orcamento.arquivos"
        :key="a.nome"
        :href="a.url"
        target="_blank"
        rel="noopener noreferrer"
        class="qc-doc"
        :title="a.nome"
      >
        <span :class="iconeArquivo(a)" />
        {{ nomeArquivo(a) }}
      </a>
    </div>
    <p v-else class="qc-quando">{{ TXT.semArquivos }}</p>

    <template v-if="!naLixeira">
      <button
        v-if="podeEditar && !orcamento.enviado_em && orcamento.arquivos?.length"
        type="button"
        class="qc-wa"
        :disabled="ocupado"
        :title="TXT.whatsDica"
        @click="emit('whatsapp', orcamento)"
      >
        <span class="i-lucide-message-circle" />
        {{ TXT.whats }}
      </button>

      <footer class="qc-tools">
        <button
          v-if="podeEditar && !editando"
          type="button"
          class="qc-tool qc-tool-ico"
          :title="TXT.editarDica"
          :aria-label="TXT.editar"
          :disabled="ocupado"
          @click="abrirEdicao"
        >
          <span class="i-lucide-pencil" />
        </button>
        <button
          v-if="podeEditar"
          type="button"
          class="qc-tool"
          :class="{ 'qc-tool-on': fechamentoAberto }"
          :title="TXT.fechamentoDica"
          :disabled="ocupado"
          @click="alternarFechamento"
        >
          <span class="i-lucide-message-square-text" />
          {{ TXT.fechamentoCurto }}
        </button>
        <span class="flex-1" />
        <button
          v-if="podeEditar && !orcamento.enviado_em"
          type="button"
          class="qc-tool qc-tool-ico"
          :disabled="ocupado"
          :title="TXT.marcarEnviada"
          :aria-label="TXT.marcarEnviada"
          @click="emit('enviar', orcamento)"
        >
          <span class="i-lucide-check-check" />
        </button>
        <button
          v-if="mostrarCliente && orcamento.cliente?.id"
          type="button"
          class="qc-tool qc-tool-ico"
          :title="TXT.abrir"
          :aria-label="TXT.abrir"
          @click="emit('abrir', orcamento)"
        >
          <span class="i-lucide-user-round" />
        </button>
        <button
          v-if="podeEditar"
          type="button"
          class="qc-tool qc-tool-ico qc-tool-del"
          :title="TXT.excluir"
          :aria-label="TXT.excluir"
          :disabled="ocupado"
          @click="excluir"
        >
          <span class="i-lucide-trash-2" />
        </button>
      </footer>

      <section v-if="podeEditar && fechamentoAberto" class="qc-panel">
        <div class="qc-pair">
          <button
            type="button"
            class="qc-tool"
            :class="{ 'qc-tool-on': fechamento?.tipo === 'pagamento' }"
            :title="TXT.fechPagamentoDica"
            :disabled="ocupado || fechamentoOcupado"
            @click="abrirFechamento('pagamento')"
          >
            <span class="i-lucide-credit-card" />
            {{ TXT.fechPagamento }}
          </button>
          <button
            type="button"
            class="qc-tool"
            :class="{ 'qc-tool-on': fechamento?.tipo === 'prazo' }"
            :title="TXT.fechPrazoDica"
            :disabled="ocupado || fechamentoOcupado"
            @click="abrirFechamento('prazo')"
          >
            <span class="i-lucide-calendar-clock" />
            {{ TXT.fechPrazo }}
          </button>
        </div>
        <template v-if="fechamento">
          <p v-if="fechamento.texto" class="qc-fech-texto">
            {{ fechamento.texto }}
          </p>
          <p
            class="qc-fech-aviso"
            :class="podeMandarFechamento ? 'text-n-teal-11' : 'text-n-amber-11'"
          >
            {{ avisoFechamento }}
          </p>
          <button
            type="button"
            class="qc-wa"
            :disabled="!podeMandarFechamento || fechamentoOcupado"
            @click="mandarFechamento"
          >
            <span class="i-lucide-send" />
            {{ TXT.fechMandar }}
          </button>
        </template>
      </section>

      <form
        v-if="editando"
        class="qc-panel qc-edit"
        @submit.prevent="salvarEdicao"
      >
        <label class="qc-campo qc-largo">
          <span>{{ TXT.fNome }}</span>
          <input v-model="form.nome" maxlength="80" required />
        </label>
        <label class="qc-campo">
          <span>{{ TXT.fCidade }}</span>
          <input v-model="form.cidade" maxlength="60" />
        </label>
        <label class="qc-campo qc-uf">
          <span>{{ TXT.fUf }}</span>
          <input v-model="form.uf" maxlength="2" />
        </label>
        <label class="qc-campo">
          <span>{{ TXT.fTelhado }}</span>
          <input v-model="form.telhado" maxlength="40" />
        </label>
        <label class="qc-campo qc-uf">
          <span>{{ TXT.fValidade }}</span>
          <input
            v-model.number="form.validade_dias"
            type="number"
            min="1"
            max="30"
          />
        </label>
        <div class="qc-largo flex justify-end gap-2">
          <button type="button" class="qc-tool" @click="editando = false">
            {{ TXT.cancelar }}
          </button>
          <button
            type="submit"
            class="qc-tool qc-tool-main"
            :disabled="ocupado"
          >
            <span class="i-lucide-save" />
            {{ TXT.salvar }}
          </button>
        </div>
      </form>
    </template>

    <template v-else>
      <p class="qc-trash">
        <strong>{{ orcamento.excluido_por || TXT.alguem }}</strong>
        {{ TXT.excluiu }}
        <template v-if="orcamento.motivo">
          {{ `· “${orcamento.motivo}”` }}
        </template>
      </p>
      <button
        type="button"
        class="qc-tool qc-tool-main"
        :disabled="ocupado"
        @click="emit('restaurar', orcamento)"
      >
        <span class="i-lucide-rotate-ccw" />
        {{ TXT.restaurar }}
      </button>
    </template>

    <p class="qc-quando">
      {{ dia(orcamento.criado_em) }}
      <template v-if="orcamento.por">
        {{ TXT.geradoPor }} {{ orcamento.por }}
      </template>
    </p>
  </article>
</template>

<style scoped>
/* 30/11 · padrão de vidro da CEVICO: interior branco nítido, cor só no fio, no selo e no botão */
.qc {
  display: flex;
  flex-direction: column;
  gap: 14px;
  padding: 18px;
  border-radius: 20px;
  background: rgba(255, 255, 255, 0.92);
  border: 1px solid color-mix(in srgb, var(--s) 30%, #e2e8f0);
  box-shadow:
    inset 0 1px 0 rgba(255, 255, 255, 0.95),
    0 14px 30px -20px color-mix(in srgb, var(--s) 55%, rgb(15 23 42 / 0.5));
  backdrop-filter: blur(18px) saturate(1.4);
  -webkit-backdrop-filter: blur(18px) saturate(1.4);
  color: #0f172a;
}
.dark .qc {
  background: rgba(10, 11, 14, 0.86);
  border-color: color-mix(in srgb, var(--s) 40%, #2b2e33);
  color: #f8fafc;
}
.qc-top {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  flex-wrap: wrap;
}
.qc-badge {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 5px 10px;
  border-radius: 999px;
  font-size: 12px;
  font-weight: 800;
  color: #fff;
  background: var(--s);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.35);
}
.qc-badge > span {
  width: 13px;
  height: 13px;
}
.qc-tag {
  font-size: 12px;
  font-weight: 700;
  padding: 4px 10px;
  border-radius: 999px;
  color: #334155;
  background: rgb(15 23 42 / 0.06);
}
.dark .qc-tag {
  color: #e2e8f0;
  background: rgb(255 255 255 / 0.08);
}
.qc-main {
  display: flex;
  flex-direction: column;
  gap: 4px;
}
.qc-nome {
  margin: 0;
  font-size: 15px;
  font-weight: 800;
  line-height: 1.25;
  overflow-wrap: anywhere;
}
.qc-valor {
  margin: 0;
  font-size: 28px;
  font-weight: 900;
  letter-spacing: -0.03em;
  line-height: 1.1;
  font-variant-numeric: tabular-nums;
}
.qc-nums {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
  margin-top: 4px;
}
.qc-num {
  font-size: 12px;
  font-weight: 600;
  padding: 4px 9px;
  border-radius: 9px;
}
.qc-num b {
  font-weight: 900;
}
.qc-num-ok {
  color: #065f46;
  background: rgb(5 150 105 / 0.12);
}
.qc-num-bad {
  color: #991b1b;
  background: rgb(220 38 38 / 0.12);
}
.qc-num-piso {
  color: #5b21b6;
  background: rgb(124 58 237 / 0.11);
}
.dark .qc-num-ok {
  color: #6ee7b7;
}
.dark .qc-num-bad {
  color: #fca5a5;
}
.dark .qc-num-piso {
  color: #c4b5fd;
}
.qc-docs {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(92px, 1fr));
  gap: 6px;
}
.qc-doc {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 6px;
  height: 34px;
  padding: 0 10px;
  border-radius: 11px;
  font-size: 12px;
  font-weight: 700;
  color: inherit;
  background: rgb(15 23 42 / 0.05);
  border: 1px solid rgb(15 23 42 / 0.08);
}
.qc-doc:hover {
  background: rgb(234 88 12 / 0.1);
  border-color: rgb(234 88 12 / 0.35);
}
.dark .qc-doc {
  background: rgb(255 255 255 / 0.06);
  border-color: rgb(255 255 255 / 0.1);
}
.qc-doc > span {
  width: 15px;
  height: 15px;
  color: #ea580c;
}
.qc-wa {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 8px;
  width: 100%;
  height: 44px;
  border-radius: 14px;
  font-size: 14px;
  font-weight: 800;
  color: #fff;
  background: linear-gradient(135deg, #15803d, #22c55e);
  border: 1px solid rgba(255, 255, 255, 0.3);
  box-shadow:
    inset 0 1px 0 rgba(255, 255, 255, 0.35),
    0 10px 20px -12px rgb(21 128 61 / 0.9);
  transition:
    transform 0.15s ease,
    filter 0.15s ease;
}
.qc-wa:hover:not(:disabled) {
  transform: translateY(-1px);
  filter: brightness(1.05);
}
.qc-wa:disabled {
  opacity: 0.5;
}
.qc-wa > span {
  width: 17px;
  height: 17px;
}
.qc-tools {
  display: flex;
  align-items: center;
  gap: 6px;
  flex-wrap: wrap;
  padding-top: 12px;
  border-top: 1px solid rgb(15 23 42 / 0.08);
}
.dark .qc-tools {
  border-top-color: rgb(255 255 255 / 0.08);
}
.qc-tool {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 6px;
  height: 34px;
  padding: 0 11px;
  border-radius: 11px;
  font-size: 12px;
  font-weight: 700;
  color: inherit;
  background: transparent;
  border: 1px solid rgb(15 23 42 / 0.14);
}
.qc-tool:hover:not(:disabled) {
  background: rgb(15 23 42 / 0.05);
}
.dark .qc-tool {
  border-color: rgb(255 255 255 / 0.16);
}
.qc-tool:disabled {
  opacity: 0.5;
}
.qc-tool > span {
  width: 15px;
  height: 15px;
}
.qc-tool-ico {
  width: 34px;
  padding: 0;
}
.qc-tool-on {
  color: #c2410c;
  border-color: #ea580c;
  background: rgb(234 88 12 / 0.1);
}
.qc-tool-del {
  color: #dc2626;
  border-color: rgb(220 38 38 / 0.3);
}
.qc-tool-main {
  color: #fff;
  background: linear-gradient(135deg, #15803d, #22c55e);
  border-color: transparent;
}
.qc-panel {
  display: flex;
  flex-direction: column;
  gap: 10px;
  padding: 12px;
  border-radius: 14px;
  background: rgb(15 23 42 / 0.04);
  border: 1px solid rgb(15 23 42 / 0.08);
}
.dark .qc-panel {
  background: rgb(255 255 255 / 0.05);
  border-color: rgb(255 255 255 / 0.08);
}
.qc-pair {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 6px;
}
.qc-fech-texto {
  margin: 0;
  white-space: pre-wrap;
  font-size: 13px;
  line-height: 1.45;
  padding: 10px 12px;
  border-radius: 12px;
  background: #dcf8c6;
  color: #111b21;
}
.dark .qc-fech-texto {
  background: #005c4b;
  color: #e9edef;
}
.qc-fech-aviso {
  margin: 0;
  font-size: 12px;
  font-weight: 700;
}
.qc-edit {
  display: grid;
  grid-template-columns: 1fr 72px;
}
.qc-largo {
  grid-column: 1 / -1;
}
.qc-campo {
  display: flex;
  flex-direction: column;
  gap: 4px;
  font-size: 11px;
  font-weight: 700;
}
.qc-campo input {
  height: 36px;
  padding: 0 10px;
  border-radius: 10px;
  font-size: 14px;
  border: 1px solid rgb(15 23 42 / 0.18);
  background: #fff;
  margin: 0;
}
.dark .qc-campo input {
  background: #0f1113;
  border-color: rgb(255 255 255 / 0.15);
}
.qc-trash {
  margin: 0;
  font-size: 12px;
  padding: 8px 10px;
  border-radius: 10px;
  background: rgb(220 38 38 / 0.08);
}
.qc-quando {
  margin: 0;
  font-size: 11px;
  font-weight: 600;
  color: #64748b;
}
</style>
