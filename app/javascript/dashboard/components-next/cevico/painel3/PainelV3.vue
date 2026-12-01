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
// 🧭 item 442 (30/11 noite, ele: "simples, amigável, colorido, fácil de
// mexer, elas são operacionais"): quem não tem o nó `inicio.indicadores`
// vê o painel SIMPLES (cabeçalho, jogo do dia, cards e orientações; a parte
// 3 nem é montada, então nada é pedido ao servidor). Quem não tem `cifrao`
// não vê nenhum valor em R$. O administrador tem tudo e ganha a chavinha
// "Ver como a equipe" para conferir a versão simples (regra em
// acessoDoPainel, helper/cevicoPainel3.js).
import { ref, computed } from 'vue';
import { useCevicoAccess } from 'dashboard/composables/useCevicoAccess';
import { acessoDoPainel } from 'dashboard/helper/cevicoPainel3';
import P3Cabecalho from 'dashboard/components-next/cevico/painel3/P3Cabecalho.vue';
import P3Acao from 'dashboard/components-next/cevico/painel3/P3Acao.vue';
import P3Numeros from 'dashboard/components-next/cevico/painel3/P3Numeros.vue';

defineProps({
  // primeiro nome de quem está logado
  nome: { type: String, default: '' },
  // a chavinha de fonte do Meu Painel (cevico | oftalmofacil | tudo)
  source: { type: String, default: 'cevico' },
  // (o InicioPage ainda manda; no Painel 3 quem decide o R$ é o nó `cifrao`)
  podeVerDinheiro: { type: Boolean, default: false },
  estilo: { type: String, default: 'v3' },
  avisosTotal: { type: Number, default: 0 },
  avisosAbertos: { type: Boolean, default: false },
  // o home de "últimos 7 dias · Agendamento" quando o Meu Painel já o tem
  homeSemana: { type: Object, default: null },
});

const emit = defineEmits(['trocarEstilo', 'alternarAvisos']);

const { canView, isAdmin } = useCevicoAccess();
// só nesta visita: recarregou, volta a ver tudo
const verComoEquipe = ref(false);
const acesso = computed(() =>
  acessoDoPainel({
    ehAdmin: isAdmin.value,
    indicadores: canView('inicio.indicadores'),
    cifrao: canView('cifrao'),
    verComoEquipe: verComoEquipe.value,
  })
);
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
      :pode-ver-como-equipe="isAdmin"
      :ver-como-equipe="verComoEquipe"
      @trocar-estilo="key => emit('trocarEstilo', key)"
      @alternar-avisos="emit('alternarAvisos')"
      @alternar-equipe="verComoEquipe = !verComoEquipe"
    />
    <P3Acao
      class="p3-secao"
      :atendente="nome"
      :source="source"
      :home-semana="homeSemana"
      :enxuto="!acesso.completo"
    />
    <P3Numeros
      v-if="acesso.completo"
      :source="source"
      :pode-ver-dinheiro="acesso.cifrao"
    />
  </div>
</template>
