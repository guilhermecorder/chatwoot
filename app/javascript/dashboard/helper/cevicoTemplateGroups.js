// 🪗 item 432 (30/11, Dr. Henrique: "essa janela dos templates é muito difícil de
// visualizar… quem sabe sanfonado: aparece só os nomes, quando clica ele abre a
// descrição da mensagem"; Guilherme: "se a gente sanfonasse por grupos, ficaria bem
// melhor"): os modelos de mensagem do WhatsApp agrupados pelo COMEÇO do nome.
//
// 🗂️ item 436 (30/11, Guilherme: "categorizar um pouco melhor… e tendo até
// subcategorias dentro… eu quero mensagens de um grupo que seja só ABORDAGEM. Aí,
// dentro… antecipar consulta… ou então reabrir uma conversa… 'conversei com o
// doutor Henrique e tenho uma boa notícia para você'… e conforme o tempo vai
// passando, a gente vai colocando mais"): GRUPO → SUBGRUPO → modelo.
//
// Para mudar um grupo ou subgrupo, mexa só nesta lista. A ordem é a ordem da tela e
// segue a JORNADA do paciente (pedido dele, 30/11: "primeiro a abordagem… no fim
// pós-operatório… no meio conforme a jornada acontece"). `outside` = fora da
// jornada (Avisos, Outros): a tela mostra separado, no fim.
//   starts   = o nome COMEÇA com um destes trechos
//   contains = o nome TEM um destes trechos (em qualquer lugar)
//   fallback = regra "de reserva": só vale quando NENHUMA regra comum reconheceu o
//              nome (ex.: tudo que começa com "confirm" e não é de cirurgia/exame
//              vira confirmação de consulta)
// Entre as regras comuns, a primeira da lista que reconhecer o nome fica com ele.
// O que não cair em nada vai para "Outros".
//
// Para abastecer: um modelo novo que começa com "abordagem_" cai sozinho em
// Abordagem → Outras abordagens; com "antecipar_", em Abordagem → Antecipar consulta;
// com "campanha_", em Campanhas; e assim por diante.
// ☀️ LIFE (01/12/2026, Guilherme: "não pode ficar desse jeito… organizadinho, que
// nem tá da CEVICO… por coisas tipo oportunidade, isso, aquilo"): a mesma sanfona
// da CEVICO, com os grupos da JORNADA DA VENDA SOLAR. Os modelos da LIFE começam
// com "life_"; esse começo é ignorado nas regras abaixo (e no nome mostrado).
// Para abastecer: "life_oportunidade_*" cai em Abordagem → Oportunidade;
// "life_conta_*" em Conta de luz; "life_orcamento_*" em Orçamento → Acompanhar.
export const TEMPLATE_GROUPS = [
  // 1. chamar o cliente para conversar
  {
    key: 'abordagem',
    label: 'Abordagem',
    hint: 'Chamar o cliente: primeiro contato, abrir conversa, oportunidade',
    icon: 'i-lucide-hand-heart',
    subgroups: [
      {
        key: 'primeiro_contato',
        label: 'Primeiro contato',
        icon: 'i-lucide-hand',
        starts: ['lead_formulario', 'lead_', 'boas_vindas', 'primeiro_contato'],
      },
      {
        key: 'abrir_conversa',
        label: 'Abrir conversa',
        icon: 'i-lucide-message-circle-reply',
        starts: ['abre_', 'abrir_conversa', 'reabrir', 'retomar'],
      },
      {
        key: 'oportunidade',
        label: 'Oportunidade',
        icon: 'i-lucide-sparkles',
        starts: ['oportunidade'],
      },
      {
        key: 'outras_abordagens',
        label: 'Outras abordagens',
        icon: 'i-lucide-hand-heart',
        starts: ['abordagem'],
        fallback: true,
      },
    ],
  },
  // 2. sem a conta de luz não sai orçamento
  {
    key: 'conta',
    label: 'Conta de luz',
    hint: 'Pedir a conta (ou o valor) para montar o orçamento',
    icon: 'i-lucide-zap',
    subgroups: [
      {
        key: 'conta_pendente',
        label: 'Ainda não mandou a conta',
        icon: 'i-lucide-file-clock',
        starts: ['conta_pendente'],
      },
      {
        key: 'conta_valor',
        label: 'Pedir o valor da conta',
        icon: 'i-lucide-receipt',
        starts: ['conta_valor', 'conta_'],
        fallback: true,
      },
    ],
  },
  // 3. o orçamento: mandar e acompanhar até fechar
  {
    key: 'orcamento',
    label: 'Orçamento',
    hint: 'Mandar a proposta e acompanhar até fechar',
    icon: 'i-lucide-receipt-text',
    subgroups: [
      {
        key: 'envio',
        label: 'Mandar o orçamento',
        icon: 'i-lucide-send',
        starts: [
          'orcamento_pronto',
          'orcamento_pdf',
          'orcamento_resumo',
          'financiamento',
        ],
      },
      {
        key: 'acompanhar',
        label: 'Acompanhar (1 a 15 dias)',
        icon: 'i-lucide-calendar-clock',
        starts: [
          'orcamento_1_dia',
          'orcamento_1d_',
          'orcamento_2_dias',
          'orcamento_3_dias',
          'orcamento_3d_',
          'orcamento_5_dias',
          'orcamento_6d_',
          'orcamento_7_dias',
          'orcamento_7d_',
          'orcamento_15_dias',
          'orcamento_15d_',
        ],
      },
      {
        key: 'outros_orcamento',
        label: 'Outros do orçamento',
        icon: 'i-lucide-receipt-text',
        starts: ['orcamento'],
        contains: ['followup', 'follow_up'],
        fallback: true,
      },
    ],
  },
  // 4. quem não fechou há meses
  {
    key: 'reativacao',
    label: 'Reativação',
    hint: 'Orçamentos antigos, de 2 a 9 meses',
    icon: 'i-lucide-refresh-ccw',
    subgroups: [
      {
        key: 'orcamentos_antigos',
        label: 'Orçamentos antigos',
        icon: 'i-lucide-history',
        starts: [
          'orcamento_60',
          'orcamento_90',
          'orcamento_120',
          'orcamento_180',
          'orcamento_270',
          'orcamento_365',
          'reativa',
        ],
      },
    ],
  },
  // 5. chamar muita gente de uma vez
  {
    key: 'campanhas',
    label: 'Campanhas',
    hint: 'Chamar muita gente de uma vez',
    icon: 'i-lucide-megaphone',
    subgroups: [
      {
        key: 'campanhas',
        label: 'Campanhas',
        icon: 'i-lucide-megaphone',
        starts: ['campanha', 'marketing'],
      },
    ],
  },
  {
    // fora da jornada: a tela mostra separado, embaixo
    key: 'avisos',
    outside: true,
    label: 'Avisos',
    hint: 'Recados avulsos, para o cliente ou a equipe',
    icon: 'i-lucide-info',
    subgroups: [
      {
        key: 'avisos_cliente',
        label: 'Para o cliente',
        icon: 'i-lucide-user',
        starts: ['aviso'],
        fallback: true,
      },
      {
        key: 'avisos_equipe',
        label: 'Para a equipe',
        icon: 'i-lucide-users',
        starts: ['aviso_equipe'],
      },
    ],
  },
];

export const OTHER_GROUP = {
  key: 'outros',
  outside: true,
  label: 'Outros',
  hint: 'Ainda sem grupo',
  icon: 'i-lucide-folder',
};
export const OTHER_SUBGROUP = {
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

const matches = (rule, clean) =>
  (rule.starts || []).some(piece => clean.startsWith(piece)) ||
  (rule.contains || []).some(piece => clean.includes(piece));

// { group, subgroup } do modelo com este nome (sempre devolve os dois)
// ☀️ LIFE: o começo "life_" de todos os modelos não conta para o grupo
const LIFE_PREFIX = /^life_/;

export const templatePlaceOf = name => {
  const clean = normalizeTemplateName(name).replace(LIFE_PREFIX, '');
  const passes = [false, true]; // 1º as regras comuns, depois as de reserva
  let place = null;
  passes.some(fallback =>
    TEMPLATE_GROUPS.some(group => {
      const subgroup = group.subgroups.find(
        sub => !!sub.fallback === fallback && matches(sub, clean)
      );
      if (subgroup) place = { group, subgroup };
      return !!subgroup;
    })
  );
  return place || { group: OTHER_GROUP, subgroup: OTHER_SUBGROUP };
};

// de qual grupo é o modelo com este nome (sempre devolve um grupo)
export const templateGroupOf = name => templatePlaceOf(name).group;
// de qual subgrupo (dentro do grupo) é o modelo com este nome
export const templateSubgroupOf = name => templatePlaceOf(name).subgroup;

// "antecipar_consulta_1_dia" → "Antecipar consulta 1 dia" (só para ler melhor)
export const prettyTemplateName = name =>
  String(name || '')
    .replace(/^life[_-]/i, '')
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

const byName = (a, b) =>
  String(a.name).localeCompare(String(b.name), 'pt-BR', { numeric: true });

// [{ key, label, icon, templates: [...], subgroups: [{ key, label, icon,
// templates }] }] — só os grupos e subgrupos que têm modelo, na ordem da lista
// acima ("Outros" por último); dentro do subgrupo, em ordem alfabética.
// `templates` do grupo = todos os dele, na ordem em que aparecem na tela.
export const groupTemplates = templates => {
  const buckets = new Map();
  (Array.isArray(templates) ? templates : []).forEach(template => {
    const { group, subgroup } = templatePlaceOf(template.name);
    if (!buckets.has(group.key)) buckets.set(group.key, new Map());
    const subs = buckets.get(group.key);
    if (!subs.has(subgroup.key)) subs.set(subgroup.key, []);
    subs.get(subgroup.key).push(template);
  });
  return [...TEMPLATE_GROUPS, { ...OTHER_GROUP, subgroups: [OTHER_SUBGROUP] }]
    .filter(group => buckets.has(group.key))
    .map(group => {
      const subs = buckets.get(group.key);
      const subgroups = group.subgroups
        .filter(sub => subs.has(sub.key))
        .map(sub => ({
          key: sub.key,
          label: sub.label,
          icon: sub.icon,
          templates: subs.get(sub.key).slice().sort(byName),
        }));
      return {
        key: group.key,
        label: group.label,
        hint: group.hint || '',
        outside: !!group.outside,
        icon: group.icon,
        templates: subgroups.flatMap(sub => sub.templates),
        subgroups,
      };
    });
};
