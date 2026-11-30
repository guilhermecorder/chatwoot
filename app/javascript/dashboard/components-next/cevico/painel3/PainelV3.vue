<script setup>
// 🧊 MEU PAINEL 3 (item 438, 30/11/2026) — a terceira versão do Meu Painel,
// escolhida por pessoa na chavinha Clássico | Novo | 3. Pedido dele: a tela
// antiga "ficou muito poluído"; aqui a atendente responde card por card,
// com "tudo que ela precisa já engatilhado", pouco texto e vidro líquido.
//   1. P3Cabecalho  elogio do dia, números de hoje e frase do dia;
//   2. P3Acao       quem responder agora (cards) + ajuda e jogo do dia;
//   3. P3Numeros    os indicadores da jornada e os macroindicadores.
// O visual mora em assets/scss/_cevico-painel3.scss (tudo sob .cv-page.p3;
// o InicioPage põe a classe `p3` na raiz quando este estilo está ligado).
import P3Cabecalho from 'dashboard/components-next/cevico/painel3/P3Cabecalho.vue';
import P3Acao from 'dashboard/components-next/cevico/painel3/P3Acao.vue';
import P3Numeros from 'dashboard/components-next/cevico/painel3/P3Numeros.vue';

defineProps({
  // primeiro nome de quem está logado
  nome: { type: String, default: '' },
  // a chavinha de fonte do Meu Painel (cevico | oftalmofacil | tudo)
  source: { type: String, default: 'cevico' },
  podeVerDinheiro: { type: Boolean, default: false },
  estilo: { type: String, default: 'v3' },
  avisosTotal: { type: Number, default: 0 },
  avisosAbertos: { type: Boolean, default: false },
  // o home de "últimos 7 dias · Agendamento" quando o Meu Painel já o tem
  homeSemana: { type: Object, default: null },
});

const emit = defineEmits(['trocarEstilo', 'alternarAvisos']);
</script>

<template>
  <div class="p3-raiz">
    <P3Cabecalho
      class="p3-secao"
      :nome="nome"
      :source="source"
      :estilo="estilo"
      :avisos-total="avisosTotal"
      :avisos-abertos="avisosAbertos"
      @trocar-estilo="key => emit('trocarEstilo', key)"
      @alternar-avisos="emit('alternarAvisos')"
    />
    <P3Acao
      class="p3-secao"
      :atendente="nome"
      :source="source"
      :home-semana="homeSemana"
    />
    <P3Numeros :source="source" :pode-ver-dinheiro="podeVerDinheiro" />
  </div>
</template>
