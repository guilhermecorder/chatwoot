// 👋 ITEM 460 (03/12): modelo "abordagem_geral" ("Olá. Aqui é a {{1}} da CEVICO…")
// vale para todas as meninas. O campo de quem fala já vem com o nome de
// quem está logada (dá para trocar antes de enviar).
// Vale para qualquer modelo cujo texto tenha "Aqui é a/o {{N}}".

// grafia oficial dos nomes (o cadastro está sem acento)
const SPELLING = {
  elizangela: 'Elizângela',
  natalia: 'Natália',
};

export const senderName = user => {
  const raw = String(user?.available_name || user?.name || '')
    .split(',')[0]
    .trim();
  if (!raw) return '';
  return SPELLING[raw.toLowerCase()] || raw;
};

// número do campo que é "quem fala" no texto do modelo, ou null
export const senderVariable = bodyText => {
  const match = String(bodyText || '').match(/aqui é (?:a|o) \{\{(\d+)\}\}/i);
  return match ? match[1] : null;
};

// devolve os campos com o nome já posto (só se o campo ainda estiver vazio)
export const prefillSender = (params, bodyText, user) => {
  const key = senderVariable(bodyText);
  const name = senderName(user);
  if (!key || !name || !params?.body || params.body[key]) return params;
  return { ...params, body: { ...params.body, [key]: name } };
};
