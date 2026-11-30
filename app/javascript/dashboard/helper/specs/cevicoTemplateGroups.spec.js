import {
  TEMPLATE_GROUPS,
  OTHER_GROUP,
  normalizeTemplateName,
  templateGroupOf,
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
  category: 'UTILITY',
  components: [{ type: 'BODY', text: body }],
  ...extra,
});

// nomes vistos em produção (30/11) e nos robôs do sistema
const PRODUCTION = {
  antecipar: [
    'antecipar_consulta_1_dia',
    'antecipar_consulta_2_dias',
    'antecipar_consulta_semana_30_11',
  ],
  confirmacao: [
    'confirmacao_consulta_paulista',
    'confirmao_consulta_tatuape',
    'confirmacao_paulista_oftalmofacil',
    'confirmacao_tatuape_oftalmofacil',
  ],
  lembretes: ['lembrete_consulta_dia', 'lembrete_1dia_antes'],
  orcamento: [
    'orc_01_007_autoridadeexcimer',
    'orc_30d_lembrete',
    'nct_02_d007_candidato',
    'retomar_agendamento',
    'retorno_avaliacao_sem_indicacao',
    'boas_noticias_indicacao',
    'cevico_followup_3',
  ],
  campanhas: ['campanha_refrativa3', 'reativacao_fim_de_ano'],
  pesquisa: ['nps_pesquisa_de_satisfacao', 'nps_lembrete'],
  avisos: ['aviso_instabilidade_retomada', 'nfe_envio'],
  outros: ['hello_world', 'boas_vindas_cevico'],
};

// 🪗 item 432: modelos do WhatsApp agrupados pelo começo do nome
describe('cevicoTemplateGroups (item 432)', () => {
  it('cada nome de produção cai no grupo esperado', () => {
    Object.entries(PRODUCTION).forEach(([key, names]) => {
      names.forEach(name => {
        expect([name, templateGroupOf(name).key]).toEqual([name, key]);
      });
    });
  });

  it('os rótulos são em português e cada grupo tem chave, rótulo e ícone', () => {
    expect(TEMPLATE_GROUPS.map(g => g.label)).toEqual([
      'Antecipar consulta',
      'Confirmação de consulta',
      'Lembretes',
      'Orçamento e follow-up',
      'Campanhas',
      'Pesquisa de satisfação',
      'Avisos',
    ]);
    [...TEMPLATE_GROUPS, OTHER_GROUP].forEach(g => {
      expect(g.key).toBeTruthy();
      expect(g.label).toBeTruthy();
      expect(g.icon).toMatch(/^i-lucide-/);
    });
    expect(OTHER_GROUP.label).toBe('Outros');
  });

  it('o começo do nome manda: "orc_30d_lembrete" é orçamento, "nps_lembrete" é pesquisa', () => {
    expect(templateGroupOf('orc_30d_lembrete').key).toBe('orcamento');
    expect(templateGroupOf('nps_lembrete').key).toBe('pesquisa');
    expect(templateGroupOf('aviso_instabilidade_retomada').key).toBe('avisos');
  });

  it('aguenta maiúscula, acento, espaço, hífen e nome vazio', () => {
    expect(normalizeTemplateName(' Confirmação Consulta-Paulista ')).toBe(
      'confirmacao_consulta_paulista'
    );
    expect(templateGroupOf('Confirmação Consulta').key).toBe('confirmacao');
    expect(templateGroupOf('LEMBRETE_D1').key).toBe('lembretes');
    expect(templateGroupOf('').key).toBe('outros');
    expect(templateGroupOf(null).key).toBe('outros');
    expect(templateGroupOf(undefined).key).toBe('outros');
  });

  it('groupTemplates: só grupos com modelo, na ordem da tela, "Outros" por último, nomes em ordem', () => {
    const groups = groupTemplates([
      tpl('hello_world'),
      tpl('lembrete_consulta_dia'),
      tpl('antecipar_consulta_2_dias'),
      tpl('antecipar_consulta_10_dias'),
      tpl('antecipar_consulta_1_dia'),
      tpl('nfe_envio'),
    ]);
    expect(groups.map(g => g.key)).toEqual([
      'antecipar',
      'lembretes',
      'avisos',
      'outros',
    ]);
    expect(groups[0].label).toBe('Antecipar consulta');
    expect(groups[0].templates.map(t => t.name)).toEqual([
      'antecipar_consulta_1_dia',
      'antecipar_consulta_2_dias',
      'antecipar_consulta_10_dias',
    ]);
    expect(groupTemplates([])).toEqual([]);
    expect(groupTemplates(null)).toEqual([]);
  });

  it('groupTemplates não mexe na lista que recebeu', () => {
    const list = [tpl('nfe_envio'), tpl('aviso_instabilidade_retomada')];
    groupTemplates(list);
    expect(list.map(t => t.name)).toEqual([
      'nfe_envio',
      'aviso_instabilidade_retomada',
    ]);
  });

  it('filterTemplates: acha pelo nome (com _ ou com espaço) e pelo texto da mensagem', () => {
    const list = [
      tpl('antecipar_consulta_1_dia', `Olá ${VAR_1}, surgiu uma vaga amanhã.`),
      tpl('confirmacao_consulta_paulista', 'Confirma a sua consulta?'),
      tpl('nfe_envio', 'Segue a sua nota fiscal.'),
    ];
    const names = q => filterTemplates(list, q).map(t => t.name);
    expect(names('')).toHaveLength(3);
    expect(names('   ')).toHaveLength(3);
    expect(names('antecipar_consulta')).toEqual(['antecipar_consulta_1_dia']);
    expect(names('Antecipar Consulta')).toEqual(['antecipar_consulta_1_dia']);
    expect(names('confirmação')).toEqual(['confirmacao_consulta_paulista']);
    expect(names('nota fiscal')).toEqual(['nfe_envio']);
    expect(names('consulta')).toEqual([
      'antecipar_consulta_1_dia',
      'confirmacao_consulta_paulista',
    ]);
    expect(names('não existe')).toEqual([]);
    expect(filterTemplates(null, 'x')).toEqual([]);
  });

  it('prettyTemplateName e templateKey', () => {
    expect(prettyTemplateName('antecipar_consulta_1_dia')).toBe(
      'Antecipar consulta 1 dia'
    );
    expect(prettyTemplateName(null)).toBe('');
    expect(templateKey({ id: 42, name: 'a' })).toBe('42');
    expect(templateKey({ name: 'a', language: 'pt_BR' })).toBe('a|pt_BR');
  });
});
