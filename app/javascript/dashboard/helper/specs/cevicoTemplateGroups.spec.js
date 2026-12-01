import {
  TEMPLATE_GROUPS,
  OTHER_GROUP,
  normalizeTemplateName,
  templateGroupOf,
  templateSubgroupOf,
  prettyTemplateName,
  templateKey,
  filterTemplates,
  groupTemplates,
} from 'dashboard/helper/cevicoTemplateGroups';

const VAR_1 = '{{1}}';
const tpl = (name, body = '', extra = {}) => ({
  id: name,
  name,
  language: 'pt_BR',
  category: 'MARKETING',
  components: [{ type: 'BODY', text: body }],
  ...extra,
});

// ☀️ LIFE: os 34 modelos aprovados na caixa do WhatsApp em 01/12/2026 → "grupo/subgrupo"
const PRODUCTION = {
  'abordagem/primeiro_contato': ['life_lead_formulario'],
  'abordagem/abrir_conversa': [
    'life_abre_pode_falar',
    'life_abre_fernando_agora',
    'life_abrir_conversa',
  ],
  'abordagem/oportunidade': ['life_oportunidade'],
  'conta/conta_pendente': [
    'life_conta_pendente_2_dias',
    'life_conta_pendente_4_dias',
    'life_conta_pendente_4d_v2',
    'life_conta_pendente_7_dias',
  ],
  'conta/conta_valor': [
    'life_conta_valor_2_dias',
    'life_conta_valor_4_dias',
    'life_conta_valor_7_dias',
  ],
  'orcamento/envio': [
    'life_orcamento_pronto',
    'life_orcamento_pdf',
    'life_orcamento_resumo_3h',
    'life_financiamento_pronto',
  ],
  'orcamento/acompanhar': [
    'life_orcamento_1_dia',
    'life_orcamento_1d_duvida',
    'life_orcamento_2_dias_pagamento',
    'life_orcamento_3_dias',
    'life_orcamento_3d_comparar',
    'life_orcamento_3d_validade',
    'life_orcamento_5_dias_prazo',
    'life_orcamento_6d_amanha',
    'life_orcamento_7_dias',
    'life_orcamento_7d_ultimo_dia_v2',
    'life_orcamento_15_dias',
    'life_orcamento_15d_atualizar',
  ],
  'reativacao/orcamentos_antigos': [
    'life_orcamento_60_dias',
    'life_orcamento_60_dias_v2',
    'life_orcamento_120_dias',
    'life_orcamento_180_dias',
    'life_orcamento_180_dias_v2',
    'life_orcamento_270_dias',
  ],
};

describe('cevicoTemplateGroups na LIFE (jornada da venda solar)', () => {
  it('cada nome de produção cai no grupo e subgrupo esperados', () => {
    Object.entries(PRODUCTION).forEach(([place, names]) => {
      const [group, subgroup] = place.split('/');
      names.forEach(name => {
        expect(`${name} → ${templateGroupOf(name).key}`).toBe(
          `${name} → ${group}`
        );
        expect(`${name} → ${templateSubgroupOf(name).key}`).toBe(
          `${name} → ${subgroup}`
        );
      });
    });
    expect(Object.values(PRODUCTION).flat()).toHaveLength(34);
  });

  it('os grupos seguem a jornada; cada um tem rótulo, dica, ícone e subgrupos', () => {
    expect(TEMPLATE_GROUPS.map(g => g.key)).toEqual([
      'abordagem',
      'conta',
      'orcamento',
      'reativacao',
      'campanhas',
      'avisos',
    ]);
    TEMPLATE_GROUPS.forEach(group => {
      expect(group.label).toBeTruthy();
      expect(group.hint).toBeTruthy();
      expect(group.icon).toMatch(/^i-lucide-/);
      expect(group.subgroups.length).toBeGreaterThan(0);
    });
    expect(OTHER_GROUP.outside).toBe(true);
  });

  it('modelo novo cai sozinho pelo começo do nome (com ou sem "life_")', () => {
    expect(templateSubgroupOf('life_oportunidade_inversor').key).toBe(
      'oportunidade'
    );
    expect(templateSubgroupOf('life_conta_lembrete').key).toBe('conta_valor');
    expect(templateSubgroupOf('life_orcamento_30_dias').key).toBe(
      'outros_orcamento'
    );
    expect(templateSubgroupOf('life_orcamento_90_dias').key).toBe(
      'orcamentos_antigos'
    );
    expect(templateGroupOf('campanha_verao').key).toBe('campanhas');
    expect(templateGroupOf('hello_world').key).toBe('outros');
  });

  it('"orcamento_1_dia" não pega 120 nem 15 dias', () => {
    expect(templateGroupOf('life_orcamento_120_dias').key).toBe('reativacao');
    expect(templateSubgroupOf('life_orcamento_15_dias').key).toBe('acompanhar');
  });

  it('aguenta maiúscula, acento, espaço, hífen e nome vazio', () => {
    expect(normalizeTemplateName(' Orçamento Pronto-Hoje ')).toBe(
      'orcamento_pronto_hoje'
    );
    expect(templateSubgroupOf('LIFE_Orçamento Pronto').key).toBe('envio');
    expect(templateGroupOf('').key).toBe('outros');
    expect(templateGroupOf(null).key).toBe('outros');
    expect(templateGroupOf(undefined).key).toBe('outros');
  });

  it('groupTemplates: só grupos e subgrupos com modelo, na ordem da tela, nomes em ordem', () => {
    const groups = groupTemplates([
      tpl('hello_world'),
      tpl('life_orcamento_7_dias'),
      tpl('life_oportunidade'),
      tpl('life_orcamento_15_dias'),
      tpl('life_orcamento_1_dia'),
      tpl('life_abre_pode_falar'),
    ]);
    expect(groups.map(g => g.key)).toEqual([
      'abordagem',
      'orcamento',
      'outros',
    ]);
    expect(groups[0].subgroups.map(sub => sub.key)).toEqual([
      'abrir_conversa',
      'oportunidade',
    ]);
    expect(groups[1].templates.map(t => t.name)).toEqual([
      'life_orcamento_1_dia',
      'life_orcamento_7_dias',
      'life_orcamento_15_dias',
    ]);
    expect(groups[2].subgroups.map(sub => sub.label)).toEqual(['Outros']);
    expect(groupTemplates([])).toEqual([]);
    expect(groupTemplates(null)).toEqual([]);
  });

  it('filterTemplates: acha pelo nome (com _ ou com espaço) e pelo texto da mensagem', () => {
    const list = [
      tpl('life_oportunidade', `Oi, ${VAR_1}! Surgiu uma oportunidade.`),
      tpl(
        'life_conta_pendente_4d_v2',
        'Só falta saber quanto vem a sua conta de luz'
      ),
    ];
    const names = q => filterTemplates(list, q).map(t => t.name);
    expect(names('')).toHaveLength(2);
    expect(names('conta pendente')).toEqual(['life_conta_pendente_4d_v2']);
    expect(names('conta de luz')).toEqual(['life_conta_pendente_4d_v2']);
    expect(names('oportunidade')).toEqual(['life_oportunidade']);
    expect(names('não existe')).toEqual([]);
    expect(filterTemplates(null, 'x')).toEqual([]);
  });

  it('prettyTemplateName tira o "life_" e templateKey', () => {
    expect(prettyTemplateName('life_conta_pendente_4d_v2')).toBe(
      'Conta pendente 4d v2'
    );
    expect(prettyTemplateName('orcamento_pronto')).toBe('Orcamento pronto');
    expect(prettyTemplateName(null)).toBe('');
    expect(templateKey({ id: 42, name: 'a' })).toBe('42');
    expect(templateKey({ name: 'a', language: 'pt_BR' })).toBe('a|pt_BR');
  });
});
