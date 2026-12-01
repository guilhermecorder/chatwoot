<script setup>
// ☀️🧊 MEU PAINEL 3 da LIFE (30/11/2026) — o Painel 3 da CEVICO (item 438)
// trazido para a LIFE. Pedido do Guilherme: "pegue o layout design do meu
// painel da Clínica CEVICO e traga aqui para o meu painel da Life… primeiro
// o meu painel". Três partes, de cima para baixo:
//   1. L3Cabecalho  elogio do dia, números de hoje e frase do dia;
//   2. L3Acao       quem responder agora (Radar em cards) + ajuda e jogo;
//   3. L3Numeros    a Jornada da venda em 3 blocos + macroindicadores.
// O resto do Meu Painel (follow-up, custos, tarefas, equipe) vem logo abaixo,
// do InicioPage, sem mudar. O visual é o kit .p3-* (_cevico-painel3.scss),
// ligado pela classe `p3` na raiz do InicioPage.
import L3Cabecalho from './L3Cabecalho.vue';
import L3Acao from './L3Acao.vue';
import L3Numeros from './L3Numeros.vue';

defineProps({
  nome: { type: String, default: '' },
  estilo: { type: String, default: 'v3' },
  // 🎛️ 01/12: sem o "Painel completo" (nó inicio.indicadores) a pessoa vê só
  // o cabeçalho e quem responder agora, e não troca de estilo
  completo: { type: Boolean, default: true },
});

const emit = defineEmits(['trocarEstilo']);
</script>

<template>
  <div class="p3-raiz">
    <L3Cabecalho
      class="p3-secao"
      :nome="nome"
      :estilo="estilo"
      :pode-trocar="completo"
      @trocar-estilo="key => emit('trocarEstilo', key)"
    />
    <L3Acao class="p3-secao" />
    <L3Numeros v-if="completo" />
  </div>
</template>
