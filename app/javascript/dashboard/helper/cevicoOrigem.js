// 🧭 item 446 (01/12/2026, ele: "a informação sobre a ORIGEM precisa estar em
// TODOS os indicadores… quem veio de qual caixa de entrada"): as contas do
// "De onde vieram" das gavetas do Meu Painel 3. Tudo puro (sem Vue, sem API).
//
// Os números vêm de GET crm/acquisition/origin (Crm::AcquisitionController):
//   { fontes: [{ key, label }],
//     etapas: { <etapa>: { total, anterior,
//                          fontes: { <fonte>: { valor, anterior } },
//                          caixas: [{ key, label, valor, anterior }] } } }
// As mesmas pessoas da jornada (mesma régua), cada uma pela fonte do 1º toque
// e pela caixa de entrada da 1ª conversa.
import {
  BLOCOS_P3,
  GAVETA_P3,
  clarear,
  taxa,
  variacao,
  variacaoPontos,
} from './cevicoPainel3Funil';

// as 5 fontes (ordem fixa do contrato). Cor nunca sozinha: sempre com o
// ícone e a palavra (o Dr. Henrique é daltônico vermelho × verde)
export const FONTES_ORIGEM = {
  google_ads: {
    rotulo: 'Google anúncio',
    cor: '#2563eb',
    icone: 'i-lucide-search',
  },
  meta_ads: {
    rotulo: 'Meta anúncio',
    cor: '#7c3aed',
    icone: 'i-lucide-megaphone',
  },
  instagram_organico: {
    rotulo: 'Instagram orgânico',
    cor: '#db2777',
    icone: 'i-lucide-instagram',
  },
  google_organico: {
    rotulo: 'Google orgânico',
    cor: '#0891b2',
    icone: 'i-lucide-globe',
  },
  outros: { rotulo: 'Outros', cor: '#64748b', icone: 'i-lucide-users' },
};
// fonte nova que o servidor mandar (ex.: TikTok depois): cor calma
const FONTE_NOVA = { cor: '#475569', icone: 'i-lucide-circle-dot' };

// as caixas de entrada: uma cor por posição (sem vermelho × verde)
export const CORES_CAIXAS = [
  '#2563eb',
  '#7c3aed',
  '#db2777',
  '#0891b2',
  '#ea580c',
  '#4f46e5',
  '#ca8a04',
  '#0369a1',
  '#64748b',
];
const ICONE_CAIXA = 'i-lucide-inbox';

// quadrinho da gaveta → etapa do "origin" (as da avaliação têm etapas próprias)
export const ETAPA_ORIGEM = {
  chegaram: 'chegaram',
  conversaram: 'conversaram',
  orcamento: 'orcamento',
  agendaram: 'agendaram',
  avaliacoes_av: 'avaliacoes_av',
  confirmaram: 'confirmaram',
  confirmaram_av: 'confirmaram_av',
  compareceram: 'compareceram',
  compareceram_av: 'compareceram_av',
  faltaram: 'faltaram',
  faltaram_av: 'faltaram_av',
  indicacoes: 'indicacoes',
  fecharam: 'fecharam',
  operaram: 'operaram',
};
export const chaveOrigem = chave => ETAPA_ORIGEM[chave] || null;

const num = v => {
  if (v === null || v === undefined || v === '') return null;
  const x = Number(v);
  return Number.isFinite(x) ? x : null;
};
const zeroSeNulo = v => num(v) ?? 0;

// a resposta serve? (falhou, 403 ou forma estranha: a seção some)
export const temOrigem = origem =>
  !!origem && typeof origem.etapas === 'object' && origem.etapas !== null;

const etapaDe = (origem, chave) => {
  const k = chaveOrigem(chave) || chave;
  const e = temOrigem(origem) ? origem.etapas[k] : null;
  return e && typeof e === 'object' ? e : null;
};

// as fontes na ordem do servidor (+ as que aparecerem só nas etapas)
const listaFontes = (origem, etapas) => {
  const doServidor = Array.isArray(origem?.fontes) ? origem.fontes : [];
  const chaves = doServidor.length
    ? doServidor.map(f => f?.key).filter(Boolean)
    : Object.keys(FONTES_ORIGEM);
  etapas.forEach(e =>
    Object.keys(e?.fontes || {}).forEach(k => {
      if (!chaves.includes(k)) chaves.push(k);
    })
  );
  return chaves.map(key => {
    const meta = FONTES_ORIGEM[key] || FONTE_NOVA;
    const label = doServidor.find(f => f?.key === key)?.label;
    return {
      key,
      rotulo: label || meta.rotulo || key,
      cor: meta.cor,
      icone: meta.icone,
    };
  });
};

// as caixas que aparecem em qualquer das etapas (na ordem do maior)
const listaCaixas = etapas => {
  const vistas = [];
  etapas.forEach(e =>
    (Array.isArray(e?.caixas) ? e.caixas : []).forEach(c => {
      const key = String(c?.key ?? c?.label ?? '');
      if (!key || vistas.some(v => v.key === key)) return;
      vistas.push({ key, rotulo: c.label || key });
    })
  );
  return vistas.map((c, i) => ({
    ...c,
    cor: CORES_CAIXAS[i % CORES_CAIXAS.length],
    icone: ICONE_CAIXA,
  }));
};

// valor e anterior de um item (fonte ou caixa) numa etapa
const valoresItem = (etapa, modo, key) => {
  if (!etapa) return { valor: 0, anterior: 0 };
  if (modo === 'caixa') {
    const c = (Array.isArray(etapa.caixas) ? etapa.caixas : []).find(
      x => String(x?.key ?? x?.label ?? '') === key
    );
    return { valor: zeroSeNulo(c?.valor), anterior: zeroSeNulo(c?.anterior) };
  }
  const f = etapa.fontes?.[key];
  return { valor: zeroSeNulo(f?.valor), anterior: zeroSeNulo(f?.anterior) };
};

// soma de uma lista de etapas (ex.: vieram + faltaram)
const somaItem = (etapas, modo, key) =>
  etapas.reduce(
    (s, e) => {
      const v = valoresItem(e, modo, key);
      return { valor: s.valor + v.valor, anterior: s.anterior + v.anterior };
    },
    { valor: 0, anterior: 0 }
  );

const itensDoModo = (origem, etapas, modo) =>
  modo === 'caixa' ? listaCaixas(etapas) : listaFontes(origem, etapas);

// largura da barra (0–100) contra o maior; um fio quando é pouco
const largura = (v, maior) =>
  v > 0 && maior > 0 ? Math.max(2, Math.round((v / maior) * 1000) / 10) : 0;

// o gradiente da barra de cada linha (tom claro → tom forte)
export const gradienteDe = cor =>
  `linear-gradient(90deg, ${clarear(cor, 0.5)}, ${cor})`;

// 🧭 QUANTAS PESSOAS de cada fonte (ou caixa) numa etapa.
// `chave` = a do quadrinho (chegaram, confirmaram_av…); modo 'fonte' | 'caixa'.
// Linhas do maior para o menor; as zeradas vão para o fim, apagadas.
// null quando a etapa não veio.
export const montarOrigem = (origem, chave, modo = 'fonte') => {
  const etapa = etapaDe(origem, chave);
  if (!etapa) return null;
  const itens = itensDoModo(origem, [etapa], modo);
  const brutas = itens.map(it => ({
    ...it,
    ...valoresItem(etapa, modo, it.key),
  }));
  const soma = brutas.reduce((s, l) => s + l.valor, 0);
  const total = num(etapa.total) ?? soma;
  const anterior =
    num(etapa.anterior) ?? brutas.reduce((s, l) => s + l.anterior, 0);
  const maior = Math.max(0, ...brutas.flatMap(l => [l.valor, l.anterior]));
  const linhas = brutas
    .map((l, i) => ({
      ...l,
      ordem: i,
      parte: soma > 0 ? (l.valor / soma) * 100 : null,
      largura: largura(l.valor, maior),
      larguraAntes: largura(l.anterior, maior),
      variacao: variacao(l.valor, l.anterior),
      zero: l.valor === 0,
      gradiente: gradienteDe(l.cor),
    }))
    // fonte/caixa zerada agora E antes não diz nada: só as fontes fixas ficam
    .filter(l => modo === 'fonte' || l.valor > 0 || l.anterior > 0)
    .sort((a, b) => b.valor - a.valor || a.ordem - b.ordem);
  return { total, anterior, linhas, vazio: soma === 0 };
};

// 🧭 A TAXA de cada fonte (ou caixa): para ÷ de, com "x de y".
// `de` pode ser uma lista (soma: vieram + faltaram). Sem base (de = 0) vai
// para o fim, apagada. null quando falta uma das etapas.
export const montarTaxaOrigem = (origem, de, para, modo = 'fonte') => {
  const etapasDe = [].concat(de).map(k => etapaDe(origem, k));
  const etapaPara = etapaDe(origem, para);
  if (!etapaPara || etapasDe.some(e => !e)) return null;
  const itens = itensDoModo(origem, [...etapasDe, etapaPara], modo);
  const linhas = itens
    .map((it, i) => {
      const b = somaItem(etapasDe, modo, it.key);
      const p = valoresItem(etapaPara, modo, it.key);
      const atual = taxa(b.valor, p.valor);
      const antes = taxa(b.anterior, p.anterior);
      return {
        ...it,
        ordem: i,
        de: b.valor,
        para: p.valor,
        deAntes: b.anterior,
        atual,
        anterior: antes,
        // a barra é a própria taxa (passou de 100% = cheia)
        largura:
          atual === null
            ? 0
            : Math.min(100, Math.max(atual > 0 ? 2 : 0, atual)),
        larguraAntes:
          antes === null
            ? 0
            : Math.min(100, Math.max(antes > 0 ? 2 : 0, antes)),
        variacao: variacaoPontos(atual, antes),
        semBase: atual === null,
        gradiente: gradienteDe(it.cor),
      };
    })
    // caixa sem ninguém agora nem antes não diz nada
    .filter(l => modo === 'fonte' || l.de > 0 || l.deAntes > 0)
    .sort((a, b) => {
      if (a.semBase !== b.semBase) return a.semBase ? 1 : -1;
      return (
        (b.atual ?? 0) - (a.atual ?? 0) || b.de - a.de || a.ordem - b.ordem
      );
    });
  const totalDe = linhas.reduce((s, l) => s + l.de, 0);
  const totalPara = linhas.reduce((s, l) => s + l.para, 0);
  return {
    linhas,
    geral: taxa(totalDe, totalPara),
    vazio: linhas.every(l => l.semBase),
  };
};

// ── quais taxas cada gaveta mostra por fonte ──
// só as que dá para montar com as etapas do "origin" (a "turma do orçamento"
// e a "Confirmação" sobre o total de avaliações ficam fora)
const ROTULO_ETAPA = {
  chegaram: 'Chegaram',
  conversaram: 'Conversaram',
  orcamento: 'Orçamento',
  agendaram: 'Agendaram',
  confirmaram: 'Confirmaram',
  compareceram: 'Compareceram',
  faltaram: 'Faltaram',
  avaliacoes_av: 'Avaliações',
  confirmaram_av: 'Confirmaram',
  compareceram_av: 'Compareceram',
  faltaram_av: 'Faltaram',
  indicacoes: 'Indicação',
  fecharam: 'Fecharam',
  operaram: 'Cirurgias',
};
const mapeia = k =>
  Array.isArray(k) ? k.every(chaveOrigem) : !!chaveOrigem(k);
const paraOrigem = k =>
  Array.isArray(k) ? k.map(chaveOrigem) : chaveOrigem(k);
const rotuloTaxa = (t, padrao) => {
  if (t.rotulo) return t.rotulo;
  if (padrao) return padrao;
  const de = [].concat(paraOrigem(t.de))[0];
  const para = paraOrigem(t.para);
  return `${ROTULO_ETAPA[de]} → ${ROTULO_ETAPA[para].toLowerCase()}`;
};
// as taxas da AVALIAÇÃO (txAv) usam as etapas próprias da avaliação
// (confirmaram_av, compareceram_av, faltaram_av); 'total' = avaliacoes_av (item 449)
const daAvaliacao = t => {
  if (!t?.avaliacoes) return t;
  const av = k => (k === 'total' ? 'avaliacoes_av' : `${k}_av`);
  return {
    ...t,
    de: Array.isArray(t.de) ? t.de.map(av) : av(t.de),
    para: av(t.para),
  };
};
const taxaUtil = (bruta, padrao) => {
  const t = daAvaliacao(bruta);
  return t && !t.turma && mapeia(t.de) && mapeia(t.para)
    ? {
        chave: `${[].concat(paraOrigem(t.de)).join('+')}-${paraOrigem(t.para)}`,
        rotulo: rotuloTaxa(t, padrao),
        de: paraOrigem(t.de),
        para: paraOrigem(t.para),
      }
    : null;
};
const semRepetir = lista =>
  lista.filter((t, i) => t && lista.findIndex(x => x?.chave === t.chave) === i);

// gaveta de UM quadrinho: as taxas dos anéis dela
export const taxasDaGavetaOrigem = (blocoKey, chave) =>
  semRepetir((GAVETA_P3[blocoKey]?.[chave]?.taxas || []).map(t => taxaUtil(t)));

// gaveta do BLOCO (a taxa grande e os passos)
export const taxasDoBlocoOrigem = blocoKey => {
  const b = BLOCOS_P3.find(x => x.key === blocoKey);
  if (!b) return [];
  const padrao = b.principal.avaliacoes ? 'Comparecimento' : '';
  return semRepetir([
    taxaUtil(b.principal, padrao),
    ...b.conversoes.map(c => taxaUtil(c)),
  ]);
};
