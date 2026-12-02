# 🩺 item 451 (02/12) — o FUNIL QUE FECHA do Meu Painel 3 (parte do Crm::JourneyService,
# separada para a classe não inchar). Pedido do Guilherme: "256 avaliações × 273
# consultas; 113 confirmaram × 175 vieram; 61 indicações × 22 fecharam × 76 cirurgias"
# — os números não fechavam porque cada quadro contava gente diferente. Agora:
#   contato   chegaram → orçamento → agendaram, com as conversões entre eles
#   agenda    as MESMAS avaliações do período, com o cruzamento confirmou × veio
#             (compareceram + faltaram + sem_registro = avaliacoes, sempre)
#   cirurgia  a TURMA das consultas realizadas (Crm::Journey::SurgeryCohort):
#             indicação → fechou → operou, mesmo que depois do período
#   atividade o que ACONTECEU no período, de qualquer turma (cirurgias, cirurgias
#             marcadas, indicações) — à parte, para não misturar com a turma
# No lugar de "subiu/caiu X%", a conversão de uma etapa para a outra (% com 1 casa;
# divisor zero → nil). Nada do JSON que já existia muda.
module Crm::Journey::FunnelJson
  SURGERY_SCHEDULED_STAGE = /cirurgia\s+agendada/i
  INDICATED_STAGE = /indica[cç][aã]o\s+de\s+cirurgia/i
  NOT_INDICATED_STAGE = /sem\s+indica/i
  TURMA_STEPS = [
    ['consultas_tm', 'Consultas realizadas', 'avaliações', 'i-lucide-user-check', nil,
     'Avaliações (primeira consulta) com data no período marcadas como "Compareceu" — a turma que os quadros seguintes acompanham.'],
    ['indicacao_tm', 'Indicação de cirurgia', 'das consultas', 'i-lucide-stethoscope', 'consultas_tm',
     'Da turma, quem teve "indicada cirurgia" numa consulta, entrou na coluna de indicação ou fechou a cirurgia — ' \
     'do dia da avaliação em diante, mesmo depois do período.'],
    ['fecharam_tm', 'Fecharam a cirurgia', 'das indicações', 'i-lucide-handshake', 'indicacao_tm',
     'Da turma, quem tem cirurgia na Agenda (não cancelada), entrou na coluna "Cirurgia agendada" ou já operou — do dia da avaliação em diante.'],
    ['operaram_tm', 'Operaram', 'dos que fecharam', 'i-lucide-sparkles', 'fecharam_tm',
     'Da turma, quem entrou numa coluna "Cirurgia Realizada" ou teve a cirurgia da Agenda com presença — do dia da avaliação em diante.']
  ].freeze
  ACTIVITY = { cirurgias: 'operaram', cirurgias_marcadas: 'cirurgias_marcadas', indicacoes: 'indicacoes' }.freeze
  CONTACT_KEYS = %w[chegaram conversaram orcamento agendaram].freeze

  private

  def turma_json(keys, prev_keys)
    { etapas_turma: TURMA_STEPS.map { |step| step_json(step, keys, prev_keys) }, funil: funnel_json(keys, prev_keys) }
  end

  def funnel_json(keys, prev_keys)
    funnel_numbers(@since, @until_at).merge(
      atividade: ACTIVITY.transform_values { |key| activity_json(key, keys, prev_keys) },
      anterior: versus? ? nil : funnel_numbers(@compare.since, @compare.until_at)
    )
  end

  def activity_json(key, keys, prev_keys)
    step_json([key, nil, nil, nil, nil, nil], keys, prev_keys).slice(:valor, :anterior, :serie, :serie_anterior)
  end

  def funnel_numbers(since, until_at)
    { contato: contact_block(since, until_at), agenda: agenda_block(since, until_at), cirurgia: surgery_block(since, until_at) }
  end

  def count_of(key, since, until_at)
    kept(times_for(key, since, until_at)).size
  end

  def rate(part, whole)
    whole.to_i.zero? ? nil : (part.to_f * 100 / whole).round(1)
  end

  # 🔗 item 457 (02/12, ele: "11% dos orçamentos… seria 16 dividido por 55"): a
  # conta que se vê nos quadros (agendaram ÷ orçamentos do período), a mesma do
  # Painel Aquisição; acima de 100% (agendou quem recebeu orçamento antes) some.
  def share(part, whole)
    value = rate(part, whole)
    value && value > 100 ? nil : value
  end

  def contact_block(since, until_at)
    c = CONTACT_KEYS.index_with { |key| count_of(key, since, until_at) }
    { chegaram: c['chegaram'], conversaram: c['conversaram'], orcamento: c['orcamento'], agendaram: c['agendaram'],
      taxas: { orcamento_por_contato: rate(c['orcamento'], c['chegaram']),
               agendamento_por_orcamento: share(c['agendaram'], c['orcamento']),
               agendamento_por_contato: rate(c['agendaram'], c['chegaram']) } }
  end

  # as MESMAS avaliações do período (dias filtrados como nos quadros), cruzando confirmou × veio
  def agenda_block(since, until_at) # rubocop:disable Metrics/AbcSize
    rows = avaliacoes_do(since, until_at).pluck(:attendance, :confirmed_at, :due_at)
                                         .select { |_, _, due| kept([due]).any? }
                                         .map { |att, conf, _| [att, conf.present?] }
    n = ->(att = nil, conf = nil) { rows.count { |a, c| (att.nil? || a == att) && (conf.nil? || c == conf) } }
    total = rows.size
    confirmed = n.call(nil, true)
    agenda = { avaliacoes: total, confirmaram: confirmed, compareceram: n.call('attended'), faltaram: n.call('missed'),
               confirmou_veio: n.call('attended', true), confirmou_faltou: n.call('missed', true),
               veio_sem_confirmar: n.call('attended', false), faltou_sem_confirmar: n.call('missed', false) }
    agenda[:sem_registro] = total - agenda[:compareceram] - agenda[:faltaram]
    agenda.merge(taxas: agenda_rates(agenda))
  end

  def agenda_rates(agenda)
    { confirmacao: rate(agenda[:confirmaram], agenda[:avaliacoes]),
      comparecimento_agendados: rate(agenda[:compareceram], agenda[:avaliacoes]),
      comparecimento_confirmados: rate(agenda[:confirmou_veio], agenda[:confirmaram]),
      falta_agendados: rate(agenda[:faltaram], agenda[:avaliacoes]),
      falta_confirmados: rate(agenda[:confirmou_faltou], agenda[:confirmaram]) }
  end

  def surgery_block(since, until_at)
    c = Crm::Journey::SurgeryCohort::KEYS.index_with { |key| count_of(key, since, until_at) }
    { consultas: c['consultas_tm'], indicacao: c['indicacao_tm'], sem_indicacao: c['sem_indicacao_tm'],
      sem_registro: c['consultas_tm'] - c['indicacao_tm'] - c['sem_indicacao_tm'],
      fecharam: c['fecharam_tm'], operaram: c['operaram_tm'],
      taxas: { indicacao_por_consulta: rate(c['indicacao_tm'], c['consultas_tm']),
               fechamento_por_indicacao: rate(c['fecharam_tm'], c['indicacao_tm']),
               fechamento_por_consulta: rate(c['fecharam_tm'], c['consultas_tm']),
               cirurgia_por_fechamento: rate(c['operaram_tm'], c['fecharam_tm']) } }
  end

  # ── os acontecimentos novos (entram em events_for) ───────────────────────
  def cohort_events(key, since, until_at)
    @cohorts ||= {}
    @cohorts[[since, until_at]] ||= Crm::Journey::SurgeryCohort.new(
      account: account, lens: lens, cohort: evaluation_events('compareceram_av', since, until_at), stages: surgery_stage_ids
    ).call
    @cohorts[[since, until_at]].fetch(key)
  end

  # cirurgias criadas na Agenda no período (não canceladas), uma por tarefa, de qualquer turma
  def scheduled_surgery_events(since, until_at)
    lens.tasks(account.tasks).where(task_type: 'cirurgia', canceled_at: nil, created_at: since..until_at).pluck(:contact_id, :created_at)
  end

  def surgery_stage_ids
    @surgery_stage_ids ||= begin
      not_indicated = visible_stage_ids(NOT_INDICATED_STAGE)
      { done: surgery_done_stage_ids, scheduled: visible_stage_ids(SURGERY_SCHEDULED_STAGE),
        indicated: visible_stage_ids(INDICATED_STAGE) - not_indicated, not_indicated: not_indicated }
    end
  end

  def visible_stage_ids(pattern)
    @visible_pipelines ||= account.crm_pipelines.includes(:stages).select { |pipeline| lens_sees_pipeline?(pipeline) }
    @visible_pipelines.flat_map { |pipeline| pipeline.stages.select { |st| st.name.to_s.match?(pattern) } }.map(&:id)
  end
end
