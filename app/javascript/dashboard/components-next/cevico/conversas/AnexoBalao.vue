<script setup>
// 📎 01/12 (LIFE, Guilherme: "a gente precisa poder acessar áudio e tudo de uma forma
// mais legal… um leitor de PDF"): um anexo dentro do balão da conversa do Meu Painel.
//   - áudio  → player ali mesmo + o que a IA ouviu (transcrição) embaixo;
//   - imagem → miniatura que abre a foto inteira;
//   - vídeo  → player;
//   - PDF    → cartão com "Abrir aqui" (leitor por cima da tela) e "Baixar", e o que a
//              IA leu (na conta de luz: consumo, valor, média);
//   - o resto → link com o nome do tipo, como antes.
import { computed, ref } from 'vue';

const props = defineProps({
  anexo: { type: Object, required: true },
  // balão do cliente (claro) × balão nosso (colorido, letra branca)
  doCliente: { type: Boolean, default: true },
});

const TXT = {
  audio: 'Áudio',
  ouviu: 'O que a IA ouviu',
  leu: 'O que a IA leu',
  pdf: 'Documento PDF',
  abrir: 'Abrir aqui',
  baixar: 'Baixar',
  novaAba: 'Abrir em outra aba',
  fechar: 'Fechar',
  imagem: 'Abrir a imagem',
  semLeitura: 'A IA ainda não leu este arquivo.',
  verMais: 'ver mais',
  verMenos: 'ver menos',
};
const ROTULOS = {
  image: '🖼️ Imagem',
  audio: '🎧 Áudio',
  video: '🎬 Vídeo',
  file: '📎 Arquivo',
  location: '📍 Localização',
  contact: '👤 Contato',
};

const tipo = computed(() => String(props.anexo?.file_type || ''));
const url = computed(() => props.anexo?.data_url || '');
const lido = computed(() => String(props.anexo?.transcribed_text || '').trim());
const ehPdf = computed(
  () =>
    tipo.value === 'file' &&
    (String(props.anexo?.content_type || '') === 'application/pdf' ||
      String(props.anexo?.extension || '').toLowerCase() === 'pdf' ||
      /\.pdf(\?|$)/i.test(url.value))
);
const rotulo = computed(() => ROTULOS[tipo.value] || '📎 Anexo');
const tamanho = computed(() => {
  const bytes = Number(props.anexo?.file_size || 0);
  if (!bytes) return '';
  if (bytes < 1024 * 1024) return `${Math.max(1, Math.round(bytes / 1024))} KB`;
  return `${(bytes / (1024 * 1024)).toFixed(1).replace('.', ',')} MB`;
});

const leitorAberto = ref(false);
const abrirLeitor = () => {
  leitorAberto.value = true;
};
const fecharLeitor = () => {
  leitorAberto.value = false;
};
const verLido = ref(false);

// 📄 01/12 (Guilherme: "pode fazer"): na conta de luz o texto lido vinha inteiro e o
// balão ficava comprido. Mostra só o resumo (descrição + "Conta: consumo, valor,
// média…") e o texto completo do documento fica atrás do "ver mais".
// Formato gravado pelo servidor: "descrição · Conta: … · Texto: <texto inteiro>".
const LIMITE = 280;
const partes = computed(() => {
  const texto = lido.value;
  const corte = texto.indexOf(' · Texto: ');
  let resumo = corte >= 0 ? texto.slice(0, corte) : texto;
  let resto = corte >= 0 ? texto.slice(corte + 3).trim() : '';
  if (!resto && resumo.length > LIMITE) {
    const espaco = resumo.lastIndexOf(' ', LIMITE);
    const ate = espaco > 0 ? espaco : LIMITE;
    resto = resumo.slice(ate).trim();
    resumo = `${resumo.slice(0, ate)}…`;
  }
  return { resumo: resumo.replace(' · Conta: ', '\nConta: '), resto };
});
const verTudo = ref(false);
</script>

<template>
  <div class="anexo" :class="doCliente ? 'anexo-cliente' : 'anexo-nosso'">
    <!-- 🎧 áudio: player ali mesmo, e o que a IA ouviu -->
    <template v-if="tipo === 'audio' && url">
      <audio
        data-test="anexo-audio"
        class="anexo-audio"
        controls
        preload="metadata"
        :src="url"
        :aria-label="TXT.audio"
      />
      <p v-if="lido" data-test="anexo-transcricao" class="anexo-lido">
        <span class="anexo-lido-rotulo">{{ TXT.ouviu }}</span>
        {{ lido }}
      </p>
    </template>

    <!-- 🖼️ imagem: miniatura que abre a foto inteira -->
    <template v-else-if="tipo === 'image' && url">
      <a
        :href="url"
        target="_blank"
        rel="noopener noreferrer"
        class="anexo-foto"
        :title="TXT.imagem"
      >
        <img
          data-test="anexo-imagem"
          :src="anexo.thumb_url || url"
          :alt="TXT.imagem"
          loading="lazy"
        />
      </a>
      <button
        v-if="lido"
        type="button"
        class="anexo-mais"
        @click="verLido = !verLido"
      >
        {{ TXT.leu }}
      </button>
      <div v-if="lido && verLido" class="anexo-lido">
        <span>{{ partes.resumo }}</span>
        <span v-if="partes.resto && verTudo" class="anexo-lido-resto">{{
          partes.resto
        }}</span>
        <button
          v-if="partes.resto"
          type="button"
          class="anexo-mais"
          @click="verTudo = !verTudo"
        >
          {{ verTudo ? TXT.verMenos : TXT.verMais }}
        </button>
      </div>
    </template>

    <!-- 🎬 vídeo -->
    <video
      v-else-if="tipo === 'video' && url"
      data-test="anexo-video"
      class="anexo-video"
      controls
      preload="metadata"
      :src="url"
    />

    <!-- 📄 PDF: cartão com leitor por cima da tela -->
    <template v-else-if="ehPdf && url">
      <div data-test="anexo-pdf" class="anexo-pdf">
        <span class="i-lucide-file-text anexo-pdf-icone" aria-hidden="true" />
        <span class="anexo-pdf-nome">
          {{ TXT.pdf }}
          <small v-if="tamanho">{{ tamanho }}</small>
        </span>
        <span class="anexo-pdf-botoes">
          <button
            type="button"
            data-test="anexo-pdf-abrir"
            class="anexo-botao anexo-botao-forte"
            @click="abrirLeitor"
          >
            {{ TXT.abrir }}
          </button>
          <a
            :href="url"
            target="_blank"
            rel="noopener noreferrer"
            download
            class="anexo-botao"
          >
            {{ TXT.baixar }}
          </a>
        </span>
      </div>
      <div v-if="lido" data-test="anexo-pdf-lido" class="anexo-lido">
        <span class="anexo-lido-rotulo">{{ TXT.leu }}</span>
        <span data-test="anexo-lido-resumo">{{ partes.resumo }}</span>
        <span
          v-if="partes.resto && verTudo"
          data-test="anexo-lido-resto"
          class="anexo-lido-resto"
        >
          {{ partes.resto }}
        </span>
        <button
          v-if="partes.resto"
          type="button"
          data-test="anexo-lido-mais"
          class="anexo-mais"
          @click="verTudo = !verTudo"
        >
          {{ verTudo ? TXT.verMenos : TXT.verMais }}
        </button>
      </div>
      <Teleport to="body">
        <div
          v-if="leitorAberto"
          data-test="leitor-pdf"
          class="leitor-pdf"
          role="dialog"
          aria-modal="true"
          :aria-label="TXT.pdf"
          @click.self="fecharLeitor"
          @keydown.esc="fecharLeitor"
        >
          <div class="leitor-pdf-caixa">
            <div class="leitor-pdf-topo">
              <strong>{{ TXT.pdf }}</strong>
              <span class="leitor-pdf-acoes">
                <a
                  :href="url"
                  target="_blank"
                  rel="noopener noreferrer"
                  class="anexo-botao"
                >
                  {{ TXT.novaAba }}
                </a>
                <button
                  type="button"
                  data-test="leitor-pdf-fechar"
                  class="anexo-botao anexo-botao-forte"
                  @click="fecharLeitor"
                >
                  {{ TXT.fechar }}
                </button>
              </span>
            </div>
            <iframe :src="url" :title="TXT.pdf" class="leitor-pdf-quadro" />
          </div>
        </div>
      </Teleport>
    </template>

    <!-- o resto: link, como antes -->
    <a
      v-else
      data-test="anexo-link"
      :href="url"
      target="_blank"
      rel="noopener noreferrer"
      class="anexo-link"
    >
      {{ rotulo }}
    </a>
  </div>
</template>

<style scoped>
.anexo {
  display: flex;
  flex-direction: column;
  gap: 6px;
  max-width: 100%;
}
.anexo-audio {
  width: 260px;
  max-width: 100%;
  height: 40px;
}
.anexo-video {
  max-width: 100%;
  max-height: 240px;
  border-radius: 12px;
}
.anexo-foto img {
  display: block;
  max-width: 100%;
  max-height: 220px;
  border-radius: 12px;
  object-fit: cover;
}
.anexo-lido {
  margin: 0;
  font-size: 0.78rem;
  line-height: 1.4;
  white-space: pre-line;
  overflow-wrap: anywhere;
  opacity: 0.92;
}
.anexo-lido-rotulo {
  display: block;
  font-size: 0.68rem;
  font-weight: 700;
  text-transform: uppercase;
  letter-spacing: 0.04em;
  opacity: 0.7;
}
.anexo-lido-resto {
  display: block;
  margin-top: 4px;
  opacity: 0.85;
}
.anexo-lido .anexo-mais {
  display: block;
  margin-top: 2px;
}
.anexo-mais {
  align-self: flex-start;
  font-size: 0.72rem;
  font-weight: 600;
  text-decoration: underline;
}
.anexo-pdf {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 8px 10px;
  padding: 10px 12px;
  border-radius: 12px;
  border: 1px solid rgb(234 88 12 / 0.28);
  background: rgb(234 88 12 / 0.08);
}
.anexo-nosso .anexo-pdf {
  border-color: rgba(255, 255, 255, 0.35);
  background: rgba(255, 255, 255, 0.14);
}
.anexo-pdf-icone {
  font-size: 1.4rem;
  color: #ea580c;
}
.anexo-nosso .anexo-pdf-icone {
  color: #fff;
}
.anexo-pdf-nome {
  display: flex;
  flex-direction: column;
  font-size: 0.82rem;
  font-weight: 700;
}
.anexo-pdf-nome small {
  font-weight: 500;
  opacity: 0.7;
}
.anexo-pdf-botoes,
.leitor-pdf-acoes {
  display: inline-flex;
  gap: 6px;
  margin-left: auto;
}
.anexo-botao {
  display: inline-flex;
  align-items: center;
  padding: 5px 10px;
  border-radius: 9999px;
  font-size: 0.75rem;
  font-weight: 700;
  border: 1px solid rgb(234 88 12 / 0.4);
  color: #c2410c;
  background: #fff;
  cursor: pointer;
}
.anexo-botao-forte {
  color: #fff;
  border-color: transparent;
  background: linear-gradient(135deg, #c2410c, #f97316);
}
.anexo-link {
  font-size: 0.75rem;
  text-decoration: underline;
}
.leitor-pdf {
  position: fixed;
  inset: 0;
  z-index: 10000;
  display: flex;
  align-items: center;
  justify-content: center;
  padding: 16px;
  background: rgba(12, 10, 9, 0.72);
}
.leitor-pdf-caixa {
  display: flex;
  flex-direction: column;
  width: min(960px, 100%);
  height: min(92vh, 1200px);
  border-radius: 18px;
  overflow: hidden;
  background: #fff;
  box-shadow: 0 30px 60px -20px rgba(0, 0, 0, 0.6);
}
.leitor-pdf-topo {
  display: flex;
  align-items: center;
  gap: 10px;
  padding: 10px 14px;
  color: #fff;
  background: linear-gradient(128deg, #0d0b0a, #2e1a0b);
}
.leitor-pdf-quadro {
  flex: 1;
  width: 100%;
  border: 0;
  background: #f5f5f4;
}
</style>
