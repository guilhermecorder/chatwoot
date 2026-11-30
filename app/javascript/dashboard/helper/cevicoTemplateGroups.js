// 🪗 item 432 (30/11, Dr. Henrique: "essa janela dos templates é muito difícil de
// visualizar… quem sabe sanfonado: aparece só os nomes, quando clica ele abre a
// descrição da mensagem"; Guilherme: "se a gente sanfonasse por grupos, ficaria bem
// melhor"): os modelos de mensagem do WhatsApp agrupados pelo COMEÇO do nome.
//
// Para mudar um grupo, mexa só nesta lista. A ordem é a ordem da tela e também a
// de desempate: o primeiro grupo que reconhecer o nome fica com o modelo.
//   starts   = o nome COMEÇA com um destes trechos
//   contains = o nome TEM um destes trechos (em qualquer lugar)
// O que não cair em nenhum vai para "Outros".
export const TEMPLATE_GROUPS = [
  {
    key: 'antecipar',
    label: 'Antecipar consulta',
    icon: 'i-lucide-calendar-clock',
    starts: ['antecipa'],
  },
  {
    // "confirm" pega também o nome que a Meta aprovou com erro (confirmao_…)
    key: 'confirmacao',
    label: 'Confirmação de consulta',
    icon: 'i-lucide-calendar-check',
    starts: ['confirm'],
  },
  {
    key: 'lembretes',
    label: 'Lembretes',
    icon: 'i-lucide-bell',
    starts: ['lembrete'],
  },
  {
    key: 'orcamento',
    label: 'Orçamento e follow-up',
    icon: 'i-lucide-message-circle-reply',
    starts: ['orc_', 'nct_', 'retorno', 'retomar', 'retomada', 'boas_noticias'],
    contains: ['followup', 'follow_up', 'orcamento'],
  },
  {
    key: 'campanhas',
    label: 'Campanhas',
    icon: 'i-lucide-megaphone',
    starts: ['campanha', 'reativa'],
  },
  {
    key: 'pesquisa',
    label: 'Pesquisa de satisfação',
    icon: 'i-lucide-star',
    starts: ['nps_'],
  },
  {
    key: 'avisos',
    label: 'Avisos',
    icon: 'i-lucide-info',
    starts: ['aviso', 'nfe'],
  },
];

export const OTHER_GROUP = {
  key: 'outros',
  label: 'Outros',
  icon: 'i-lucide-folder',
};

// "Confirmação Consulta-Paulista" → "confirmacao_consulta_paulista"
export const normalizeTemplateName = name =>
  String(name || '')
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase()
    .trim()
    .replace(/[\s-]+/g, '_');

// de qual grupo é o modelo com este nome (sempre devolve um grupo)
export const templateGroupOf = name => {
  const clean = normalizeTemplateName(name);
  return (
    TEMPLATE_GROUPS.find(
      group =>
        (group.starts || []).some(piece => clean.startsWith(piece)) ||
        (group.contains || []).some(piece => clean.includes(piece))
    ) || OTHER_GROUP
  );
};

// "antecipar_consulta_1_dia" → "Antecipar consulta 1 dia" (só para ler melhor)
export const prettyTemplateName = name =>
  String(name || '')
    .replace(/[_-]+/g, ' ')
    .trim()
    .replace(/^\w/, c => c.toUpperCase());

export const templateBodyText = template =>
  (template?.components || []).find(c => c.type === 'BODY')?.text || '';

// identidade do modelo na lista (o mesmo nome pode existir em dois idiomas)
export const templateKey = template =>
  String(template?.id || `${template?.name}|${template?.language || ''}`);

// busca pelo nome (com _ ou com espaço, com ou sem acento) e pelo texto da mensagem
export const filterTemplates = (templates, query) => {
  const list = Array.isArray(templates) ? templates : [];
  const typed = String(query || '').trim();
  if (!typed) return list;
  const byName = normalizeTemplateName(typed);
  const byText = typed.toLowerCase();
  return list.filter(
    template =>
      normalizeTemplateName(template.name).includes(byName) ||
      templateBodyText(template).toLowerCase().includes(byText)
  );
};

// [{ key, label, icon, templates: [...] }] — só os grupos que têm modelo, na ordem
// da lista acima ("Outros" por último); dentro do grupo, em ordem alfabética
export const groupTemplates = templates => {
  const buckets = new Map();
  (Array.isArray(templates) ? templates : []).forEach(template => {
    const { key } = templateGroupOf(template.name);
    if (!buckets.has(key)) buckets.set(key, []);
    buckets.get(key).push(template);
  });
  return [...TEMPLATE_GROUPS, OTHER_GROUP]
    .filter(group => buckets.has(group.key))
    .map(group => ({
      key: group.key,
      label: group.label,
      icon: group.icon,
      templates: buckets
        .get(group.key)
        .slice()
        .sort((a, b) =>
          String(a.name).localeCompare(String(b.name), 'pt-BR', {
            numeric: true,
          })
        ),
    }));
};
