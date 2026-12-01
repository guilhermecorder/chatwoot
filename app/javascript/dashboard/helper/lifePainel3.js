// ☀️🧊 MEU PAINEL 3 da LIFE (30/11/2026, pedido do Guilherme: "pegue o layout
// design do meu painel da Clínica CEVICO e traga aqui para o meu painel da
// Life"). É o Painel 3 da CEVICO (item 438) com o que a LIFE tem:
//   • quem responder agora = o Radar "quem está esperando por gente"
//     (economics.requests.sem_resposta_lista), em cards quente/morno/frio;
//   • os números = a Jornada da venda (crm/home?only=quote_journey) em 3
//     blocos, contra o período anterior de mesmo tamanho.
// Lógica pura: as telas (components-next/cevico/painel3life) passam os dados
// e recebem o pronto. O visual é o mesmo kit .p3-* (_cevico-painel3.scss).
import {
  TEMPERATURAS,
  TEMP_INFO as TEMP_INFO_BASE,
} from 'dashboard/helper/cevicoPainel3';
import { periodDateStr, periodRangeFor } from 'dashboard/helper/cevicoPeriod';
import {
  formatarTaxa,
  variacao,
  variacaoPontos,
} from 'dashboard/helper/cevicoPainel3Funil';

// 🔥☕🧊 01/12/2026 (Guilherme: "deixar realmente o foguinho vermelho… o morno
// um amarelo… o sol não é uma boa, tipo um chazinho, uma xicrinha… o frio eu
// deixaria até um cinza"): na LIFE o quente é a chama VERMELHA, o morno é a
// xícara AMARELA e o frio é o gelo CINZA. As cores moram em
// _life-temperatura.scss (por cima do kit .p3-*); aqui, os ícones e as
// palavras. As chaves (quente | morno | frio) e as classes não mudam.
export const TEMP_INFO = {
  quente: {
    ...TEMP_INFO_BASE.quente,
    rotulo: 'Quente',
    plural: 'Quentes',
    icone: 'i-lucide-flame',
  },
  morno: {
    ...TEMP_INFO_BASE.morno,
    rotulo: 'Morno',
    plural: 'Mornos',
    icone: 'i-lucide-coffee',
  },
  frio: {
    ...TEMP_INFO_BASE.frio,
    rotulo: 'Frio',
    plural: 'Frios',
    icone: 'i-lucide-snowflake',
  },
};

export { TEMPERATURAS, formatarTaxa };

// ── TEMPERATURA de quem espera ───────────────────────────────────────────
// `minutes` do Radar = minutos em HORÁRIO COMERCIAL desde que a IA chamou
// gente. Um dia útil ≈ 9 h. Quem já passou do orçamento (pagamento, crédito,
// proposta, vistoria) está perto do dinheiro: esfria mais devagar.
const DIA_UTIL = 540;
export const ETAPAS_FUNDO = [
  'investimento',
  'pagamento',
  'credito',
  'proposta',
  'vistoria',
];
export const fundoDeFunil = w => ETAPAS_FUNDO.includes(w?.etapa_key);

export const temperaturaLife = w => {
  const m = Number(w?.minutes);
  if (!Number.isFinite(m)) return 'frio';
  const fundo = fundoDeFunil(w);
  if (m <= 240 || (fundo && m <= DIA_UTIL)) return 'quente';
  if (m <= 3 * DIA_UTIL || (fundo && m <= 5 * DIA_UTIL)) return 'morno';
  return 'frio';
};

// o porquê em palavras (vai no "ver mais")
export const porqueTemperatura = w => {
  const t = temperaturaLife(w);
  const fundo = fundoDeFunil(w);
  if (t === 'quente')
    return fundo
      ? 'perto de fechar e esperando há menos de 1 dia útil'
      : 'esperando há menos de 4 horas úteis';
  if (t === 'morno')
    return fundo
      ? 'perto de fechar, esperando há até 5 dias úteis'
      : 'esperando há até 3 dias úteis';
  return 'esperando há mais tempo: vale retomar com cuidado';
};

const ORDEM = { quente: 0, morno: 1, frio: 2 };
// quente primeiro; dentro da mesma temperatura, quem espera há MAIS tempo
// (é o próximo a esfriar)
export const ordenarLife = lista =>
  [...(lista || [])].sort(
    (a, b) =>
      ORDEM[temperaturaLife(a)] - ORDEM[temperaturaLife(b)] ||
      (Number(b.minutes) || 0) - (Number(a.minutes) || 0)
  );

export const contarLife = lista =>
  (lista || []).reduce(
    (acc, w) => {
      acc[temperaturaLife(w)] += 1;
      return acc;
    },
    { quente: 0, morno: 0, frio: 0 }
  );

// "2 h 30", "3 dias úteis"
export const tempoEsperando = minutos => {
  const m = Number(minutos);
  if (!Number.isFinite(m)) return '';
  if (m < 60) return `${m} min`;
  if (m < DIA_UTIL * 2) {
    const h = Math.floor(m / 60);
    const resto = m % 60;
    return resto ? `${h} h ${String(resto).padStart(2, '0')}` : `${h} h`;
  }
  return `${Math.round(m / DIA_UTIL)} dias úteis`;
};

// ── COMO RESPONDER: a dica de cada etapa da venda ────────────────────────
// 🤝 01/12/2026 (Guilherme: "é importante a gente dar uma intenção para a
// nossa resposta de ajuda: eu vou te ajudar com esse orçamento, vou te ajudar
// com a questão da energia solar… é só um ar, uma intenção"): toda dica
// começa pela AJUDA. Quem atende entra na conversa para ajudar, não para
// cobrar.
export const DICAS_LIFE = {
  leads: 'Diga que vai ajudar com o orçamento e peça a conta de luz.',
  sondagem:
    'Diga que vai ajudar com o orçamento: com a conta de luz ele sai na hora.',
  conta:
    'A conta já veio. Diga que vai ajudar com o orçamento, gere no Gerador e mande.',
  enviado:
    'Diga que vai ajudar a entender o orçamento. Pergunte a dúvida e mostre a economia por mês.',
  investimento:
    'Diga que vai ajudar a achar a melhor forma de pagar: à vista, cartão ou financiamento.',
  pagamento:
    'Diga que vai ajudar com o pagamento. Confirme a forma e peça o CPF para a simulação.',
  credito:
    'Diga que vai ajudar com o crédito. Peça o CPF e diga quando sai a resposta.',
  proposta:
    'Diga que vai ajudar a fechar. Retome a proposta e ofereça a vistoria técnica.',
  vistoria: 'Diga que vai ajudar com a vistoria. Confirme o dia e o horário.',
  fechado: 'Cliente da casa. Diga que vai ajudar, resolva a dúvida e agradeça.',
  instalado:
    'Cliente da casa. Diga que vai ajudar, resolva a dúvida e agradeça.',
  padrao:
    'Comece dizendo que vai ajudar. Leia o que o cliente disse, ajuste a resposta sugerida e mande.',
};
export const dicaLife = w => DICAS_LIFE[w?.etapa_key] || DICAS_LIFE.padrao;

// ── ORDEM DE TOQUE (01/12): vermelho = quente = 1º, amarelo = morno = 2º,
// cinza = frio = 3º. O que fazer em cada uma, na
// língua da venda de energia solar.
export const ORIENTACAO_LIFE = {
  quente: 'Responda agora e puxe para a vistoria',
  morno: 'Retome com uma pergunta',
  frio: 'Mensagem curta, sem insistir',
};

// ── OS NÚMEROS: a Jornada da venda em três blocos ────────────────────────
export const BLOCOS_LIFE = [
  {
    key: 'chegada',
    de: 'Novos contatos',
    para: 'Orçamento enviado',
    etapas: ['leads', 'sondagem', 'conta', 'enviado'],
    frase: 'de quem chegou recebeu orçamento',
  },
  {
    key: 'negocio',
    de: 'Orçamento enviado',
    para: 'Proposta de fechamento',
    etapas: ['investimento', 'pagamento', 'credito', 'proposta'],
    deChave: 'enviado',
    frase: 'de quem recebeu orçamento chegou na proposta',
  },
  {
    key: 'fechamento',
    de: 'Proposta de fechamento',
    para: 'Instalação realizada',
    etapas: ['vistoria', 'fechado', 'instalado'],
    deChave: 'proposta',
    frase: 'de quem recebeu a proposta já instalou',
  },
];

const contagem = (journey, key) =>
  (journey?.steps || []).find(s => s.key === key)?.count ?? null;
const taxa = (de, para) =>
  de ? Math.round((Number(para || 0) * 1000) / de) / 10 : null;

// numera as etapas de 1 a 11 na ordem da jornada
const numeroDaEtapa = (journey, key) =>
  (journey?.steps || []).findIndex(s => s.key === key) + 1;

export const montarBlocoLife = (journey, anterior, bloco) => {
  const passos = journey?.steps || [];
  const tiles = bloco.etapas
    .map(key => passos.find(s => s.key === key))
    .filter(Boolean)
    .map(step => {
      const antes = contagem(anterior, step.key);
      return {
        chave: step.key,
        n: numeroDaEtapa(journey, step.key),
        rotulo: step.label,
        valor: step.count,
        anterior: antes,
        variacao: variacao(step.count, antes),
        medida:
          step.to_next !== null && step.to_next !== undefined
            ? `${step.to_next}% seguem`
            : `${step.of_leads ?? 0}% de quem chegou`,
        serie: journey?.series?.values?.[step.key] || [],
      };
    });
  const deChave = bloco.deChave || bloco.etapas[0];
  const paraChave = bloco.etapas[bloco.etapas.length - 1];
  const atual = taxa(contagem(journey, deChave), contagem(journey, paraChave));
  const antes = taxa(
    contagem(anterior, deChave),
    contagem(anterior, paraChave)
  );
  // as passagens de uma etapa para a seguinte dentro do bloco
  const cadeia = [deChave, ...bloco.etapas.filter(k => k !== deChave)]
    .map(key => passos.find(s => s.key === key))
    .filter(Boolean);
  const linhas = cadeia.slice(1).map((para, i) => {
    const de = cadeia[i];
    return {
      key: `${de.key}-${para.key}`,
      texto: `${de.short || de.label} → ${para.short || para.label}`,
      taxa: taxa(de.count, para.count),
    };
  });
  return {
    ...bloco,
    tiles,
    principal: {
      atual,
      anterior: antes,
      variacao: variacaoPontos(atual, antes),
    },
    linhas,
  };
};

// macroindicadores: dois saltos grandes, no período e antes
export const MACRO_LIFE = [
  {
    key: 'orcamento',
    titulo: 'Do contato ao orçamento',
    de: 'leads',
    para: 'enviado',
  },
  {
    key: 'contrato',
    titulo: 'Do orçamento ao contrato',
    de: 'enviado',
    para: 'fechado',
  },
];
export const montarMacroLife = (journey, anterior) =>
  MACRO_LIFE.map(m => {
    const atual = taxa(contagem(journey, m.de), contagem(journey, m.para));
    const antes = taxa(contagem(anterior, m.de), contagem(anterior, m.para));
    return {
      ...m,
      atual,
      anterior: antes,
      variacao: variacaoPontos(atual, antes),
      deN: contagem(journey, m.de) ?? 0,
      paraN: contagem(journey, m.para) ?? 0,
      deAntes: contagem(anterior, m.de) ?? 0,
      paraAntes: contagem(anterior, m.para) ?? 0,
    };
  });

// ── o período anterior, do mesmo tamanho, logo antes ─────────────────────
const DIA = 86400000;
const lerData = iso => {
  const [y, m, d] = String(iso).split('-').map(Number);
  return new Date(y, m - 1, d);
};
export const periodoAnterior = periodo => {
  const faixa =
    periodo?.from && periodo?.to
      ? { from: periodo.from, to: periodo.to }
      : periodRangeFor(periodo?.preset || 'last7');
  if (!faixa?.from || !faixa?.to) return null;
  const ini = lerData(faixa.from);
  const fim = lerData(faixa.to);
  const dias = Math.round((fim - ini) / DIA) + 1;
  const novoFim = new Date(ini.getTime() - DIA);
  const novoIni = new Date(novoFim.getTime() - (dias - 1) * DIA);
  return {
    preset: 'custom',
    from: periodDateStr(novoIni),
    to: periodDateStr(novoFim),
  };
};
