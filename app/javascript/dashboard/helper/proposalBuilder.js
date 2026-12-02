// 📄 Gerador de proposta (LIFE, 11/11/2026): as contas da tela que não dependem do
// servidor — dinheiro digitado, conta de luz → consumo, e a lista de cotações que
// entra no preço médio do kit. O preço e o DRE são sempre calculados no servidor.

// "1.234,56" → 1234.56 · "300" → 300 · 12.5 → 12.5 · vazio → 0
export const parseMoney = value => {
  if (typeof value === 'number') return Number.isFinite(value) ? value : 0;
  const text = String(value ?? '').replace(/[^\d.,-]/g, '');
  if (!text) return 0;
  const normalized = text.includes(',')
    ? text.replace(/\./g, '').replace(',', '.')
    : text;
  const number = Number(normalized);
  return Number.isFinite(number) ? number : 0;
};

export const formatMoney = value =>
  new Intl.NumberFormat('pt-BR', { style: 'currency', currency: 'BRL' }).format(
    value || 0
  );

// conta de hoje + o que vai ser acrescentado (ex.: 2 ares-condicionados)
export const billTotal = (today, additions = []) =>
  parseMoney(today) +
  additions.reduce((sum, item) => sum + parseMoney(item.valor), 0);

// R$ por mês → kWh por mês, pela tarifa (R$ por kWh)
export const kwhFromBill = (total, tariff) =>
  tariff > 0 ? Math.round(total / tariff) : 0;

// a opção completa (kit + estrutura + frete) mais barata de um tipo; sem completa, a mais barata
export const bestOption = (options, type) => {
  const ofType = (options || []).filter(o => o.tipo === type);
  const complete = ofType.filter(o => o.completa);
  const pool = complete.length ? complete : ofType;
  return pool.reduce(
    (best, o) => (!best || o.total < best.total ? o : best),
    null
  );
};

// "kit R$ 7.020,71 + frete R$ 158,09, com estrutura"
export const optionDetail = option => {
  let text = `kit ${formatMoney(option.preco)}`;
  if (option.frete !== null && option.frete !== undefined) {
    text += ` + frete ${formatMoney(option.frete)}`;
  }
  return option.completa
    ? `${text}, com estrutura`
    : `${text}, sem ${option.falta}`;
};

// As cotações do tipo escolhido: a opção escolhida vale pelo fornecedor dela; dos outros
// fornecedores entra a cotação que o servidor separou (a completa mais barata); e as
// cotações digitadas na mão (Belenergy, Cordeiro…) entram como completas.
// Devolve [{ fornecedor, valor, detalhe, entra_na_media, manual }]
export const quotesFor = (averages, option, manual = []) => {
  if (!option) return [];
  // kit montado na mão pelo vendedor (30/11): o preço do kit é o que ele viu no portal do fornecedor
  if (option.manual) {
    return [
      {
        fornecedor: option.fornecedor,
        valor: option.total,
        detalhe: `kit informado na mão: ${option.paineis} + ${option.inversor}`,
        entra_na_media: true,
      },
    ];
  }
  const chosen = {
    fornecedor: option.fornecedor,
    valor: option.total,
    detalhe: optionDetail(option),
    entra_na_media: !!option.completa,
  };
  const others = (averages?.[option.tipo]?.cotacoes || [])
    .filter(q => q.fornecedor !== option.fornecedor)
    .map(q => ({
      fornecedor: q.fornecedor,
      valor: q.valor,
      detalhe: q.detalhe,
      entra_na_media: !!q.entra_na_media,
    }));
  const typed = manual
    .filter(m => String(m.fornecedor || '').trim() && parseMoney(m.valor) > 0)
    .map(m => ({
      fornecedor: String(m.fornecedor).trim(),
      valor: parseMoney(m.valor),
      detalhe: 'cotação informada na mão (kit + estrutura + frete)',
      entra_na_media: true,
      manual: true,
    }));
  return [chosen, ...others, ...typed];
};

// média das cotações que entram (nil quando nenhuma entra)
export const quotesAverage = quotes => {
  const inside = quotes.filter(q => q.entra_na_media);
  if (!inside.length) return null;
  return inside.reduce((sum, q) => sum + q.valor, 0) / inside.length;
};

// "telhado metálico" / "telha de barro" / "eternit" → a chave do telhado na tela
const ROOF_WORDS = [
  ['laje', /laje/i],
  ['metalica', /met[aá]l|zinco|galvan|sandu[ií]che/i],
  ['fibrocimento_madeira', /fibro|eternit|brasilit|amianto/i],
  ['ceramica', /cer[aâ]m|barro|colonial|romana|americana|portuguesa/i],
];
export const roofFromText = text => {
  const found = ROOF_WORDS.find(([, pattern]) => pattern.test(String(text)));
  return found ? found[0] : '';
};

// Do resumo escrito do cliente ("Conta de luz: R$ 300 por mês") para os campos da tela.
// Só preenche o que dá para ler com segurança; o resto fica para quem está gerando.
// número escrito do jeito brasileiro: "296,6" = 296,6 · "1.250" = mil duzentos e cinquenta · "1.250,5"
export const brNumber = text => {
  const raw = String(text || '').trim();
  if (!raw) return 0;
  const n = raw.includes(',')
    ? Number(raw.replace(/\./g, '').replace(',', '.'))
    : Number(/^\d{1,3}(\.\d{3})+$/.test(raw) ? raw.replace(/\./g, '') : raw);
  return Number.isFinite(n) ? n : 0;
};

export const prefillFromSummary = (summary = []) => {
  const find = pattern =>
    summary.find(line => pattern.test(String(line.label || '')))?.value || '';
  const bill = find(/conta de luz/i).match(/R\$\s*(\d[\d.]*(?:,\d{1,2})?)/);
  // consumo médio em kWh: do campo "Consumo médio" ou escrito junto da conta ("350 kWh", "296,6 kWh")
  // 02/12: antes a vírgula ficava fora e "296,6 kWh" virava 6 kWh → a cotação era recusada
  const kwhText = `${find(/consumo m[eé]dio/i)} ${find(/conta de luz/i)}`;
  const kwh = kwhText.match(/(\d[\d.]*(?:,\d+)?)\s*kwh/i);
  // "Piracicaba/SP", "Piracicaba - SP", "Mogi-Guaçu, Jardim Ypê III" (o hífen do nome fica)
  const city = find(/^cidade$/i)
    .split(/[/,]|\s-\s/)[0]
    .trim();
  return {
    hoje: bill ? brNumber(bill[1]) : 0,
    kwh: kwh ? Math.round(brNumber(kwh[1]) * 10) / 10 : 0,
    acrescimo: find(/aumentar/i).trim(),
    cidade: city,
    telhado: roofFromText(find(/telhado/i)),
  };
};

// ── 🧾 kit informado na mão (30/11, Guilherme: "ele abre o painel do outro fornecedor… já vai ter o preço
// também… preencher isso: a informação do produto, o preço, e aí ele já calcula tudo na DRE").
// "12 placas ZN 650 inversor de 7,5K" → { placas: 12, marca: 'ZN', watts: 650, inversorKw: 7.5, … }
const toNumber = text => Number(String(text).replace(',', '.'));
export const parseKitText = text => {
  const raw = String(text || '')
    .replace(/\s+/g, ' ')
    .trim();
  const kit = {};
  const panels = raw.match(
    /(\d+)\s*(?:x\s*)?(?:placas?|m[oó]dulos?|pain[eé]is|painel)\s*(?:de\s*)?(.*?)\s*(\d{3})\s*w?\b/i
  );
  if (panels) {
    kit.placas = Number(panels[1]);
    kit.marca = panels[2].replace(/[+,;-]+$/, '').trim();
    kit.watts = Number(panels[3]);
  }
  // o inversor vem depois das placas: procura só no resto (senão "650 inversor" vira 650 inversores)
  const rest = panels ? raw.slice(panels.index + panels[0].length) : raw;
  const inverter = rest.match(
    /(?:(\d+)\s*(?:x\s*)?)?(micro\s*-?\s*)?inversor(?:es)?\s*(?:de\s*)?([A-Za-zÀ-ú]+\s+)?(\d+(?:[.,]\d+)?)\s*k/i
  );
  if (inverter) {
    kit.inversorQtd = Number(inverter[1] || 1);
    kit.inversorMarca = (inverter[3] || '').trim();
    kit.inversorKw = toNumber(inverter[4]);
  }
  kit.tipo = /micro/i.test(raw) ? 'micro' : 'string';
  return kit;
};

const decimalText = value =>
  String(Math.round(value * 100) / 100).replace('.', ',');

// a opção no mesmo formato da que vem do fornecedor (Crm::KitQuote.option), marcada como manual e completa
export const manualOption = kit => {
  const placas = Math.round(Number(kit.placas) || 0);
  const watts = Number(kit.watts) || 0;
  const preco = parseMoney(kit.preco);
  const frete = parseMoney(kit.frete);
  const qtd = Math.max(Math.round(Number(kit.inversorQtd) || 1), 1);
  const kw = Number(kit.inversorKw) || 0;
  const tipo = kit.tipo === 'micro' ? 'micro' : 'string';
  const marca = String(kit.marca || '').trim();
  const inversorMarca = String(kit.inversorMarca || '').trim();
  const kwp = Math.round(((placas * watts) / 1000) * 100) / 100;
  const nomeInversor = tipo === 'micro' ? 'microinversor' : 'inversor';
  return {
    manual: true,
    fornecedor: String(kit.fornecedor || '').trim() || 'Fornecedor',
    tipo,
    placas,
    potencia_kwp: kwp,
    paineis: `${placas} x ${marca} ${watts} W`.replace(/\s+/g, ' '),
    inversor:
      `${qtd} x ${nomeInversor} ${inversorMarca} ${kw ? `${decimalText(kw)} kW` : ''}`
        .replace(/\s+/g, ' ')
        .trim(),
    preco,
    frete,
    total: Math.round((preco + frete) * 100) / 100,
    completa: true,
    falta: '',
    equipamento: {
      placa: { quantidade: placas, marca, potencia_w: watts },
      inversores: [
        { quantidade: qtd, marca: inversorMarca, potencia_kw: kw || null },
      ],
    },
  };
};

// o que falta para usar o kit informado na mão ('' = pode usar)
export const manualKitProblem = kit => {
  if (!String(kit.fornecedor || '').trim())
    return 'Diga de qual fornecedor é o kit.';
  if (!(Number(kit.placas) > 0)) return 'Informe quantas placas.';
  if (!(Number(kit.watts) >= 100))
    return 'Informe a potência da placa (ex.: 650 W).';
  if (!(parseMoney(kit.preco) > 0)) return 'Informe o preço do kit.';
  return '';
};

// 🔑 01/12/2026 (Guilherme, José Benedito #226): "nenhum fornecedor trouxe kit completo" escondia que o ACESSO tinha
// caído (Bluesun com a sessão vencida, AVT com captcha). O aviso agora diz quem está sem acesso e o que fazer.
// fornecedores = resultado.fornecedores do Crm::KitQuote::Engine ([{ fornecedor, ok, motivo, completas }]).
const ACESSO =
  'Entre de novo em “Acessos dos fornecedores” ou cote no portal e preencha “Kit cotado no portal do fornecedor”. Depois aperte Continuar.';
const juntar = nomes =>
  nomes.length > 1
    ? `${nomes.slice(0, -1).join(', ')} e ${nomes[nomes.length - 1]}`
    : nomes[0] || '';
export const avisoSemKit = (fornecedores = []) => {
  const fora = fornecedores.filter(f => f && f.ok === false);
  const dentro = fornecedores.filter(f => f && f.ok !== false);
  if (fora.length && !dentro.length) {
    return `O acesso caiu em ${juntar(fora.map(f => f.fornecedor))}: por isso não veio nenhum kit. ${ACESSO}`;
  }
  if (fora.length) {
    return `${juntar(fora.map(f => f.fornecedor))} está sem acesso e ${juntar(dentro.map(f => f.fornecedor))} não trouxe kit completo para este consumo. ${ACESSO}`;
  }
  return 'Nenhum fornecedor trouxe um kit completo para este consumo. Escolha uma opção na etapa 3 (ou acrescente uma cotação na mão) e aperte Continuar.';
};
