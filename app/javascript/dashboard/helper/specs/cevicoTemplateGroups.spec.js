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
  category: 'UTILITY',
  components: [{ type: 'BODY', text: body }],
  ...extra,
});

// todos os nomes vistos em produção (30/11, caixas 1, 2, 5, 6, 7 e 12) → "grupo/subgrupo"
const PRODUCTION = {
  'abordagem/antecipar': [
    'antecipar_consulta_1_dia',
    'antecipar_consulta_2_dias',
    'antecipar_consulta_semana_30_11',
    'antecipar_refrativa',
    'novos_horarios_avaliacao',
  ],
  'abordagem/retorno_medico': [
    'boas_noticias_indicacao',
    'boas_noticias_indicacao_b',
    'retorno_avaliacao_sem_indicacao',
  ],
  'abordagem/retomar': [
    'retomar_agendamento',
    'retorno_combinado',
    'continuar_atendimento',
    'fda26_ainda_interessa',
  ],
  'abordagem/primeiro_contato': [
    'abordagem_inicial',
    'inicio_de_conversa',
    'boas_vindas_cevico',
  ],
  'abordagem/outras_abordagens': ['abordagem_boa_noticia_henrique'],
  'agendamento/confirmacao_consulta': [
    'confirmacao_consulta_paulista',
    'confirmao_consulta_tatuape',
    'confirmacao_consulta_no_dia',
    'confirmacao_paulista_oftalmofacil',
    'confirmacao_tatuape_oftalmofacil',
  ],
  'agendamento/lembretes': ['lembrete_consulta_dia', 'lembrete_1dia_antes'],
  'agendamento/faltas': [
    'falta_consulta_01_reagendar',
    'desmarcou_consulta_10d',
    'reagendamento_consulta_30d',
    'fda26_nao_foi',
  ],
  'orcamento/sequencia_orcamento': [
    'orc_01_007_autoridadeexcimer',
    'orc_02_d015_provasocialprint',
    'orc_30d_lembrete',
    'nct_02_d007_candidato',
    'nct_03_d015_provasocial',
    'fda26_orcamento',
    'fda26_nao_fechou',
    'cevico_followup_3',
  ],
  'cirurgia/conclusao_tecnica': [
    'conclusao_tecnica_prk',
    'conclusao_tecnica_lasik',
  ],
  'cirurgia/confirmacao_cirurgia': [
    'confirmacao_cirurgia_iop',
    'confirmacao_cirurgia_os',
    'confirmacao_cirurgia_nobrega',
    'confirmacao_cirurgia_paulista',
    'confirmao_cirurgia',
    'confirmar_cirurgia',
    'confirmacao_exames_iop',
    'confirmaco_exame_iop',
    'confirmacao_capsulotomia',
  ],
  'pos/nps': ['nps_pesquisa_de_satisfacao', 'nps_cevico_2', 'nps_lembrete'],
  'campanhas/refrativa': [
    'campanha_refrativa_1',
    'campanha_refrativa_2',
    'campanha_refrativa3',
    'marketing_refrativa_oportunidade_reajuste',
  ],
  'campanhas/reativacao': ['reativacao_fim_de_ano'],
  'campanhas/outras_campanhas': ['pesquisa_intencao', 'campanha_natal'],
  'avisos/avisos_paciente': ['aviso_instabilidade_retomada', 'nfe_envio'],
  'avisos/avisos_equipe': ['aviso_equipe_pacientes_aguardando'],
  'outros/outros': ['hello_world'],
};

// 🪗 item 432 + 🗂️ item 436: grupo → subgrupo pelo começo do nome
describe('cevicoTemplateGroups (itens 432 e 436)', () => {
  it('cada nome de produção cai no grupo e subgrupo esperados', () => {
    Object.entries(PRODUCTION).forEach(([place, names]) => {
      names.forEach(name => {
        const got = `${templateGroupOf(name).key}/${templateSubgroupOf(name).key}`;
        expect([name, got]).toEqual([name, place]);
      });
    });
  });

  it('item 437: os modelos de reabordagem caem no ponto certo da jornada', () => {
    const REAB = {
      'abordagem/retomar': [
        'reab_sem_resposta',
        'reab_retorno_combinado',
        'reab_data_pedida',
        'reab_agora_nao',
        'reab_unidade_tatuape',
        'recado_guilherme',
        'recado_elizangela',
      ],
      'agendamento/faltas': ['reab_desmarcou', 'reab_faltou'],
      'orcamento/sequencia_orcamento': [
        'reab_valor_7d',
        'reab_um_mes',
        'reab_cirurgia_indicada',
        'reab_convenio',
      ],
    };
    Object.entries(REAB).forEach(([place, names]) => {
      names.forEach(name => {
        const got = `${templateGroupOf(name).key}/${templateSubgroupOf(name).key}`;
        expect([name, got]).toEqual([name, place]);
      });
    });
  });

  it('os grupos seguem o processo do paciente; cada um tem rótulo, dica, ícone e subgrupos', () => {
    expect(TEMPLATE_GROUPS.map(g => g.label)).toEqual([
      'Abordagem',
      'Campanhas',
      'Agendamento da consulta',
      'Orçamento e follow-up',
      'Exames e cirurgia',
      'Pós-operatório',
      'Avisos',
    ]);
    expect(TEMPLATE_GROUPS[0].subgroups.map(sub => sub.label)).toEqual([
      'Primeiro contato',
      'Retomar conversa',
      'Antecipar consulta',
      'Retorno do médico',
      'Outras abordagens',
    ]);
    // só Avisos (e Outros) ficam fora da jornada, no fim
    expect(TEMPLATE_GROUPS.filter(g => g.outside).map(g => g.key)).toEqual([
      'avisos',
    ]);
    expect(OTHER_GROUP.outside).toBe(true);
    TEMPLATE_GROUPS.forEach(g => {
      expect(g.key).toBeTruthy();
      expect(g.hint).toBeTruthy();
      expect(g.icon).toMatch(/^i-lucide-/);
      expect(g.subgroups.length).toBeGreaterThan(0);
      g.subgroups.forEach(sub => {
        expect(sub.label).toBeTruthy();
        expect(sub.icon).toMatch(/^i-lucide-/);
      });
    });
    expect(OTHER_GROUP.label).toBe('Outros');
  });

  it('o começo do nome manda: "orc_30d_lembrete" é orçamento, "nps_lembrete" é pós-cirurgia', () => {
    expect(templateGroupOf('orc_30d_lembrete').key).toBe('orcamento');
    expect(templateGroupOf('nps_lembrete').key).toBe('pos');
    expect(templateGroupOf('aviso_instabilidade_retomada').key).toBe('avisos');
  });

  it('regra de reserva só vale quando nenhuma comum reconhece: cirurgia ganha de "confirm"', () => {
    expect(templateSubgroupOf('confirmacao_cirurgia_iop').key).toBe(
      'confirmacao_cirurgia'
    );
    expect(templateSubgroupOf('confirmacao_qualquer_coisa').key).toBe(
      'confirmacao_consulta'
    );
    expect(templateSubgroupOf('abordagem_inicial').key).toBe(
      'primeiro_contato'
    );
    expect(templateSubgroupOf('abordagem_nova').key).toBe('outras_abordagens');
    expect(templateSubgroupOf('aviso_equipe_x').key).toBe('avisos_equipe');
  });

  it('aguenta maiúscula, acento, espaço, hífen e nome vazio', () => {
    expect(normalizeTemplateName(' Confirmação Consulta-Paulista ')).toBe(
      'confirmacao_consulta_paulista'
    );
    expect(templateSubgroupOf('Confirmação Consulta').key).toBe(
      'confirmacao_consulta'
    );
    expect(templateSubgroupOf('LEMBRETE_D1').key).toBe('lembretes');
    expect(templateSubgroupOf('').key).toBe('outros');
    expect(templateGroupOf('').key).toBe('outros');
    expect(templateGroupOf(null).key).toBe('outros');
    expect(templateGroupOf(undefined).key).toBe('outros');
  });

  it('groupTemplates: só grupos e subgrupos com modelo, na ordem da tela, nomes em ordem', () => {
    const groups = groupTemplates([
      tpl('hello_world'),
      tpl('lembrete_consulta_dia'),
      tpl('boas_noticias_indicacao'),
      tpl('antecipar_consulta_2_dias'),
      tpl('antecipar_consulta_10_dias'),
      tpl('antecipar_consulta_1_dia'),
      tpl('nfe_envio'),
    ]);
    expect(groups.map(g => g.key)).toEqual([
      'abordagem',
      'agendamento',
      'avisos',
      'outros',
    ]);
    expect(groups[0].label).toBe('Abordagem');
    expect(groups[0].hint).toBeTruthy();
    expect(groups[0].subgroups.map(sub => sub.key)).toEqual([
      'antecipar',
      'retorno_medico',
    ]);
    expect(groups[0].subgroups[0].templates.map(t => t.name)).toEqual([
      'antecipar_consulta_1_dia',
      'antecipar_consulta_2_dias',
      'antecipar_consulta_10_dias',
    ]);
    // a lista do grupo segue a ordem da tela (subgrupo por subgrupo)
    expect(groups[0].templates.map(t => t.name)).toEqual([
      'antecipar_consulta_1_dia',
      'antecipar_consulta_2_dias',
      'antecipar_consulta_10_dias',
      'boas_noticias_indicacao',
    ]);
    expect(groups[3].subgroups.map(sub => sub.label)).toEqual(['Outros']);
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
