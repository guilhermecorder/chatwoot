<script setup>
// 🛑 CEVICO item 428 (27/11): o TERCEIRO botão do topo da conversa — "IA
// desligada de vez" para o PACIENTE. Normalmente é um botãozinho cinza (só o
// ícone); desligado de vez vira uma pílula vermelha com ícone de "proibido" e
// o texto "IA desligada de vez" (cor + ícone + texto: o Dr. Henrique é
// daltônico, nada depende só do vermelho). Vale em todas as caixas e conversas
// do paciente e nada religa sozinho: só um administrador tira o bloqueio.
import { ref, computed, nextTick } from 'vue';
import CrmAPI from 'dashboard/api/crm';
import { useAlert } from 'dashboard/composables';

const props = defineProps({
  conversationId: { type: Number, default: null },
  block: { type: Object, default: null },
});
const emit = defineEmits(['changed']);

const anchor = ref(null);
const open = ref(false);
const popStyle = ref({});
const isMobile = ref(false);
const busy = ref(false);
const reason = ref('pediu');
const obs = ref('');

const blocked = computed(() => props.block?.blocked === true);
const reasons = computed(() => props.block?.reasons || {});

const fmt = iso => {
  if (!iso) return '';
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return '';
  const dia = d.toLocaleDateString('pt-BR', {
    day: '2-digit',
    month: '2-digit',
    year: 'numeric',
  });
  const hora = d.toLocaleTimeString('pt-BR', {
    hour: '2-digit',
    minute: '2-digit',
  });
  return `${dia} às ${hora}`;
};

const title = computed(() => {
  if (!blocked.value)
    return 'Desligar a IA de vez para este paciente (todas as caixas, nada religa sozinho)';
  const b = props.block;
  return `IA desligada de vez por ${b.by || 'alguém da equipe'} em ${fmt(b.at)} — ${b.reason_text || ''}`;
});

const ACOES = { desligou: '🛑 desligou de vez', religou: '✅ ligou de novo' };
const history = computed(() =>
  (props.block?.history || []).map(h => ({
    key: `${h.at}-${h.acao}`,
    text: `${ACOES[h.acao] || h.acao} · ${h.by || 'equipe'} · ${fmt(h.at)}`,
  }))
);

// desktop: caixa presa ao botão; celular (< 768): folha embaixo, largura toda
const place = () => {
  isMobile.value = window.innerWidth < 768;
  if (isMobile.value) {
    popStyle.value = {};
    return;
  }
  const rect = anchor.value?.getBoundingClientRect();
  if (!rect) return;
  const width = 340;
  const right = Math.max(8, window.innerWidth - rect.right);
  const fitsRight = right + width <= window.innerWidth - 8;
  popStyle.value = {
    top: `${Math.round(rect.bottom + 6)}px`,
    right: fitsRight ? `${Math.round(right)}px` : '8px',
    width: `${width}px`,
    maxHeight: `${Math.max(240, window.innerHeight - rect.bottom - 18)}px`,
  };
};
const toggle = async () => {
  open.value = !open.value;
  if (open.value) {
    reason.value = 'pediu';
    obs.value = '';
    await nextTick();
    place();
  }
};
const close = () => {
  open.value = false;
};

const send = async wantBlocked => {
  if (busy.value || !props.conversationId) return;
  busy.value = true;
  try {
    const { data } = await CrmAPI.setAiBlock(
      props.conversationId,
      wantBlocked,
      {
        reason: reason.value,
        obs: obs.value,
      }
    );
    emit('changed', data.responder);
    useAlert(
      wantBlocked
        ? 'IA desligada de vez para este paciente. Nenhum robô manda mensagem sozinho.'
        : 'Bloqueio tirado: a IA e os robôs voltam a valer para este paciente.'
    );
    close();
  } catch (e) {
    useAlert(
      e?.response?.data?.error || 'Não deu para mudar o bloqueio da IA.'
    );
  } finally {
    busy.value = false;
  }
};
</script>

<template>
  <div class="relative flex-shrink-0">
    <button
      ref="anchor"
      type="button"
      class="cv-iablock"
      :class="{ 'cv-iablock-on': blocked, 'cv-iablock-open': open }"
      :title="title"
      :aria-label="blocked ? 'IA desligada de vez' : 'Desligar a IA de vez'"
      :aria-pressed="blocked"
      data-test="ai-block-button"
      @click="toggle"
    >
      <span class="cv-iablock-icon i-lucide-octagon-x" />
      <!-- celular: texto curto para não empurrar "Resolver" (ícone + texto continuam) -->
      <span v-if="blocked" class="cv-iablock-label">IA desligada de vez</span>
      <span v-if="blocked" class="cv-iablock-short">Sem IA</span>
    </button>
    <Teleport to="body">
      <template v-if="open">
        <div
          class="fixed inset-0 z-[9998] cv-iablock-veil"
          :class="{ 'bg-black/30': isMobile }"
          @click="close"
        />
        <div
          class="cv-iablock-pop fixed z-[9999] p-4 shadow-2xl bg-n-solid-1 border border-n-weak overflow-y-auto"
          :class="
            isMobile
              ? 'inset-x-0 bottom-0 rounded-t-[22px] max-h-[85vh]'
              : 'rounded-[20px]'
          "
          :style="popStyle"
          role="dialog"
          :aria-label="blocked ? 'IA desligada de vez' : 'Desligar a IA de vez'"
          data-test="ai-block-pop"
        >
          <!-- ── desligada de vez: quem, quando, por quê ── -->
          <template v-if="blocked">
            <p class="cv-iablock-badge">
              <span class="i-lucide-octagon-x text-base" />
              IA desligada de vez
            </p>
            <p class="text-[13px] text-n-slate-12 mt-3 leading-snug">
              Por <b>{{ block.by || 'alguém da equipe' }}</b> em
              {{ fmt(block.at) }}.
            </p>
            <p class="text-[12.5px] text-n-slate-11 mt-1 leading-snug">
              Motivo: {{ block.reason_text
              }}<template v-if="block.obs"> · “{{ block.obs }}”</template>
            </p>
            <p class="text-[12px] text-n-slate-11 mt-3 leading-relaxed">
              Vale em todas as caixas e conversas deste paciente. Nenhum
              atendente de IA, robô, lembrete, confirmação ou campanha manda
              mensagem sozinho. A equipe continua respondendo à mão.
            </p>
            <div v-if="history.length" class="mt-3">
              <p
                class="text-[11px] font-semibold uppercase tracking-wide text-n-slate-10 mb-1"
              >
                Histórico
              </p>
              <p
                v-for="h in history"
                :key="h.key"
                class="text-[11.5px] text-n-slate-11 leading-relaxed"
              >
                {{ h.text }}
              </p>
            </div>
            <div class="flex flex-wrap gap-2 justify-end mt-4">
              <button type="button" class="cv-iablock-btn" @click="close">
                Fechar
              </button>
              <button
                v-if="block.can_unblock"
                type="button"
                class="cv-iablock-btn cv-iablock-btn-main"
                :disabled="busy"
                data-test="ai-block-unblock"
                @click="send(false)"
              >
                <span class="i-lucide-bot text-sm" />
                Tirar o bloqueio (ligar a IA)
              </button>
            </div>
            <p
              v-if="!block.can_unblock"
              class="text-[11.5px] text-n-slate-10 mt-3 text-right"
            >
              🔒 Só um administrador (ou quem ele liberou) tira este bloqueio.
            </p>
          </template>

          <!-- ── ainda não: confirmar com o motivo ── -->
          <template v-else>
            <p
              class="text-[14px] font-semibold text-n-slate-12 tracking-tight flex items-center gap-1.5"
            >
              <span class="i-lucide-octagon-x text-base text-n-ruby-11" />
              Desligar a IA de vez para este paciente?
            </p>
            <p class="text-[12px] text-n-slate-11 mt-2 leading-relaxed">
              Diferente da chavinha da conversa (que volta sozinha), este
              bloqueio vale em <b>todas as caixas e conversas</b>, de agora e
              futuras: nenhum atendente de IA, robô, lembrete, confirmação ou
              campanha manda mensagem sozinho. Nada religa sozinho; só um
              administrador tira.
            </p>
            <p
              class="text-[11px] font-semibold uppercase tracking-wide text-n-slate-10 mt-3 mb-1.5"
            >
              Motivo
            </p>
            <div class="flex flex-col gap-1">
              <label
                v-for="(texto, chave) in reasons"
                :key="chave"
                class="cv-iablock-reason"
                :class="{ 'cv-iablock-reason-on': reason === chave }"
              >
                <input
                  v-model="reason"
                  type="radio"
                  :value="chave"
                  class="sr-only"
                />
                <span
                  :class="
                    reason === chave
                      ? 'i-lucide-circle-check'
                      : 'i-lucide-circle'
                  "
                  class="text-sm flex-shrink-0"
                />
                <span>{{ texto }}</span>
              </label>
            </div>
            <input
              v-model="obs"
              type="text"
              maxlength="280"
              class="cv-iablock-obs"
              placeholder="Observação (opcional)"
            />
            <div class="flex flex-wrap gap-2 justify-end mt-4">
              <button type="button" class="cv-iablock-btn" @click="close">
                Cancelar
              </button>
              <button
                type="button"
                class="cv-iablock-btn cv-iablock-btn-danger"
                :disabled="busy"
                data-test="ai-block-confirm"
                @click="send(true)"
              >
                <span class="i-lucide-octagon-x text-sm" />
                Desligar de vez
              </button>
            </div>
          </template>
        </div>
      </template>
    </Teleport>
  </div>
</template>

<style scoped>
.cv-iablock {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 5px;
  height: 30px;
  min-width: 30px;
  padding: 0 7px;
  border-radius: 9999px;
  font-size: 11px;
  font-weight: 700;
  line-height: 1;
  white-space: nowrap;
  color: rgb(var(--slate-10));
  background: transparent;
  border: 1px solid rgb(var(--slate-6));
  cursor: pointer;
  transition:
    background 0.15s ease,
    color 0.15s ease,
    border-color 0.15s ease;
}
.cv-iablock:hover,
.cv-iablock-open {
  color: rgb(var(--slate-12));
  background: rgb(var(--slate-3));
}
.cv-iablock-icon {
  font-size: 15px;
  flex-shrink: 0;
}
/* desligada de vez: vermelho cheio, letra branca, ícone de "proibido" */
.cv-iablock-on,
.cv-iablock-on:hover {
  color: #fff;
  background: #c81e1e;
  border-color: #9b1c1c;
  padding: 0 10px 0 8px;
}
.cv-iablock-badge {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 5px 11px;
  border-radius: 9999px;
  font-size: 12.5px;
  font-weight: 700;
  color: #fff;
  background: #c81e1e;
}
.cv-iablock-reason {
  display: flex;
  align-items: center;
  gap: 8px;
  padding: 7px 10px;
  border-radius: 12px;
  font-size: 12.5px;
  line-height: 1.3;
  color: rgb(var(--slate-12));
  border: 1px solid rgb(var(--slate-6));
  cursor: pointer;
}
.cv-iablock-reason-on {
  border-color: rgb(var(--slate-11));
  background: rgb(var(--slate-3));
  font-weight: 600;
}
.cv-iablock-obs {
  width: 100%;
  margin: 10px 0 0;
  padding: 8px 10px;
  border-radius: 12px;
  font-size: 12.5px;
  border: 1px solid rgb(var(--slate-6));
  background: transparent;
  color: rgb(var(--slate-12));
}
.cv-iablock-btn {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  height: 34px;
  padding: 0 14px;
  border-radius: 9999px;
  font-size: 12.5px;
  font-weight: 600;
  color: rgb(var(--slate-12));
  background: rgb(var(--slate-3));
  border: 1px solid rgb(var(--slate-6));
}
.cv-iablock-btn:disabled {
  opacity: 0.6;
}
.cv-iablock-btn-danger {
  color: #fff;
  background: #c81e1e;
  border-color: #9b1c1c;
}
.cv-iablock-btn-main {
  color: #fff;
  background: #1d4ed8;
  border-color: #1e40af;
}
.cv-iablock-short {
  display: none;
}
@media (max-width: 767px) {
  .cv-iablock-on .cv-iablock-label {
    display: none;
  }
  .cv-iablock-on .cv-iablock-short {
    display: inline;
  }
}
</style>
