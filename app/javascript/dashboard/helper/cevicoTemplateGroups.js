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
export const TEMPLATE_GROUPS = [
  // 1. chamar o paciente para conversar
  {
    key: 'abordagem',
    label: 'Abordagem',
    hint: 'Chamar o paciente: primeiro contato, retomar, antecipar, boa notícia',
    icon: 'i-lucide-hand-heart',
    subgroups: [
      {
        key: 'primeiro_contato',
        label: 'Primeiro contato',
        icon: 'i-lucide-hand',
        starts: ['abordagem_inicial', 'inicio_de_conversa', 'boas_vindas'],
      },
      {
        key: 'retomar',
        label: 'Retomar conversa',
        icon: 'i-lucide-message-circle-reply',
        starts: [
          'retomar',
          'retorno_combinado',
          'continuar',
          'reabrir',
          'fda26_ainda_interessa',
          // item 437: reabordagem no formato dele (nome · quem fala · motivo · pergunta)
          'reab_sem_resposta',
          'reab_retorno_combinado',
          'reab_data_pedida',
          'reab_agora_nao',
          'reab_unidade',
          'recado_',
        ],
      },
      {
        key: 'antecipar',
        label: 'Antecipar consulta',
        icon: 'i-lucide-calendar-clock',
        starts: ['antecipa', 'novos_horarios'],
      },
      {
        // "conversei com o Dr. Henrique… tenho uma boa notícia para você"
        key: 'retorno_medico',
        label: 'Retorno do médico',
        icon: 'i-lucide-stethoscope',
        starts: ['boas_noticias', 'boa_noticia', 'retorno_avaliacao'],
      },
      {
        key: 'outras_abordagens',
        label: 'Outras abordagens',
        icon: 'i-lucide-sparkles',
        starts: ['abordagem'],
        fallback: true,
      },
    ],
  },
  // 2. chamar muita gente de uma vez (também é abordagem)
  {
    key: 'campanhas',
    label: 'Campanhas',
    hint: 'Chamar muita gente de uma vez',
    icon: 'i-lucide-megaphone',
    subgroups: [
      {
        key: 'refrativa',
        label: 'Refrativa',
        icon: 'i-lucide-glasses',
        starts: ['campanha_refrativa', 'marketing_refrativa'],
      },
      {
        key: 'reativacao',
        label: 'Reativação da base',
        icon: 'i-lucide-refresh-ccw',
        starts: ['reativa'],
      },
      {
        key: 'outras_campanhas',
        label: 'Outras campanhas',
        icon: 'i-lucide-megaphone',
        starts: ['campanha', 'marketing', 'pesquisa_intencao'],
        fallback: true,
      },
    ],
  },
  // 3. a consulta marcada: confirmar, lembrar, quem faltou
  {
    key: 'agendamento',
    label: 'Agendamento da consulta',
    hint: 'Confirmação, lembretes e quem faltou',
    icon: 'i-lucide-calendar-check',
    subgroups: [
      {
        // "confirm" pega também o nome que a Meta aprovou com erro (confirmao_…)
        key: 'confirmacao_consulta',
        label: 'Confirmação de consulta',
        icon: 'i-lucide-calendar-check',
        starts: ['confirm'],
        fallback: true,
      },
      {
        key: 'lembretes',
        label: 'Lembretes',
        icon: 'i-lucide-bell',
        starts: ['lembrete'],
      },
      {
        key: 'faltas',
        label: 'Faltas e remarcação',
        icon: 'i-lucide-calendar-x',
        starts: [
          'falta',
          'desmarcou',
          'reagendamento',
          'fda26_nao_foi',
          'reab_desmarcou',
          'reab_faltou',
        ],
      },
    ],
  },
  // 4. depois da consulta: o orçamento e as cutucadas
  {
    key: 'orcamento',
    label: 'Orçamento e follow-up',
    hint: 'Depois da consulta, até fechar',
    icon: 'i-lucide-receipt-text',
    subgroups: [
      {
        key: 'sequencia_orcamento',
        label: 'Sequência do orçamento',
        icon: 'i-lucide-receipt-text',
        starts: [
          'orc_',
          'nct_',
          'fda26_orcamento',
          'fda26_nao_fechou',
          'reab_valor',
          'reab_um_mes',
          'reab_cirurgia_indicada',
          'reab_convenio',
        ],
        contains: ['followup', 'follow_up', 'orcamento'],
      },
    ],
  },
  // 5. fechou: técnica, exames e cirurgia
  {
    key: 'cirurgia',
    label: 'Exames e cirurgia',
    hint: 'Conclusão da técnica, exames e cirurgia',
    icon: 'i-lucide-eye',
    subgroups: [
      {
        // a Elisângela avisa a técnica escolhida pelo médico (LASIK × PRK)
        key: 'conclusao_tecnica',
        label: 'Conclusão da técnica',
        icon: 'i-lucide-scan-eye',
        starts: ['conclusao_tecnica', 'tecnica_'],
      },
      {
        key: 'confirmacao_cirurgia',
        label: 'Confirmação de cirurgia e exames',
        icon: 'i-lucide-clipboard-check',
        starts: [
          'confirmacao_cirurgia',
          'confirmao_cirurgia',
          'confirmar_cirurgia',
          'confirmacao_exame',
          'confirmaco_exame',
          'confirmacao_capsulotomia',
        ],
      },
    ],
  },
  // 6. depois da cirurgia (fim da jornada)
  {
    key: 'pos',
    label: 'Pós-operatório',
    hint: 'Depois da cirurgia: pesquisa de satisfação',
    icon: 'i-lucide-star',
    subgroups: [
      {
        key: 'nps',
        label: 'Pesquisa de satisfação',
        icon: 'i-lucide-star',
        starts: ['nps_', 'pos_op', 'posop'],
      },
    ],
  },
  {
    // fora da jornada: a tela mostra separado, embaixo
    key: 'avisos',
    outside: true,
    label: 'Avisos',
    hint: 'Recados avulsos, para o paciente ou a equipe',
    icon: 'i-lucide-info',
    subgroups: [
      {
        key: 'avisos_paciente',
        label: 'Para o paciente',
        icon: 'i-lucide-user',
        starts: ['aviso', 'nfe'],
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
export const templatePlaceOf = name => {
  const clean = normalizeTemplateName(name);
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
