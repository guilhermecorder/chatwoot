# 🩺 item 451 (02/12) — a TURMA da cirurgia: das avaliações REALIZADAS do período
# (as mesmas de `compareceram_av`), quantas tiveram indicação, fecharam e operaram.
# Pedido do Guilherme: os números não fechavam ("61 indicações × 22 fecharam × 76
# cirurgias") porque cada bloco contava gente diferente. Aqui todo mundo é da MESMA
# turma e o resultado pode chegar DEPOIS do período (olhando do dia da avaliação em
# diante, sem limite no fim) — sempre aninhado: operaram ⊂ fecharam ⊂ indicação ⊂ consultas.
#   operaram_tm       entrou em "Cirurgia Realizada" OU cirurgia na Agenda com presença
#   fecharam_tm       operou OU cirurgia na Agenda (não cancelada) OU coluna "Cirurgia agendada"
#   indicacao_tm      fechou OU consulta com "indicada cirurgia" OU coluna "Indicação de cirurgia"
#   sem_indicacao_tm  sem indicação e (consulta "não indicada" OU coluna "Sem indicação")
#   consultas_tm      a turma inteira
# Uma linha por avaliação, na data da avaliação (`due_at`). Respeita a lente (tarefas e
# logs) e deixa a carga em massa fora (só log `entered`). 4 consultas por período.
class Crm::Journey::SurgeryCohort
  KEYS = %w[consultas_tm indicacao_tm fecharam_tm operaram_tm sem_indicacao_tm].freeze
  TZ = ActiveSupport::TimeZone['America/Sao_Paulo']

  # cohort = [[contact_id, due_at], …] (as avaliações realizadas); stages = { done:, scheduled:, indicated:, not_indicated: } (ids)
  def initialize(account:, lens:, cohort:, stages:)
    @account = account
    @lens = lens
    @cohort = cohort.select { |id, at| id.present? && at.present? }
    @stages = stages
  end

  # { chave => [[contact_id, due_at], …] }
  def call
    return KEYS.index_with { [] } if @cohort.empty?

    flags = @cohort.map { |id, at| [id, at, flags_for(id, at.in_time_zone(TZ).beginning_of_day)] }
    KEYS.index_with do |key|
      flags.select { |_, _, set| key == 'consultas_tm' || set.include?(key) }.map { |id, at, _| [id, at] }
    end
  end

  private

  def flags_for(contact_id, day) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    operou = stage_since?(contact_id, :done, day) || surgeries(contact_id, day).any? { |row| row[:attendance] == 'attended' }
    fechou = operou || surgeries(contact_id, day).any? || stage_since?(contact_id, :scheduled, day)
    indicou = fechou || consult_since?(contact_id, 'indicated', day) || stage_since?(contact_id, :indicated, day)
    sem = !indicou && (consult_since?(contact_id, 'not_indicated', day) || stage_since?(contact_id, :not_indicated, day))
    { 'operaram_tm' => operou, 'fecharam_tm' => fechou, 'indicacao_tm' => indicou, 'sem_indicacao_tm' => sem }.select { |_, on| on }.keys
  end

  def contact_ids
    @contact_ids ||= @cohort.map(&:first).uniq
  end

  def start
    @start ||= @cohort.map { |_, at| at.in_time_zone(TZ).beginning_of_day }.min
  end

  # ── colunas do funil (log `entered`, da avaliação em diante) ──────────────
  def stage_since?(contact_id, group, day)
    Array(entries[[contact_id, group]]).any? { |at| at >= day }
  end

  def entries
    @entries ||= begin
      group_of = @stages.flat_map { |group, ids| Array(ids).map { |id| [id, group] } }.to_h
      group_of.empty? ? {} : load_entries(group_of)
    end
  end

  def load_entries(group_of)
    logs = Crm::StageLog.where(stage_id: group_of.keys, event_type: Crm::StageLogBulk::ENTERED)
                        .where('crm_contact_stage_logs.entered_at >= ?', start)
    @lens.stage_logs(logs).joins(:crm_contact).where(crm_contacts: { contact_id: contact_ids })
         .pluck('crm_contacts.contact_id', 'crm_contact_stage_logs.stage_id', 'crm_contact_stage_logs.entered_at')
         .each_with_object(Hash.new { |h, k| h[k] = [] }) { |(cid, sid, at), acc| acc[[cid, group_of[sid]]] << at }
  end

  # ── Agenda ────────────────────────────────────────────────────────────────
  # cirurgias não canceladas criadas ou com data do dia da avaliação em diante
  def surgeries(contact_id, day)
    Array(surgery_rows[contact_id]).select { |row| row[:created_at] >= day || (row[:due_at] && row[:due_at] >= day) }
  end

  def surgery_rows
    @surgery_rows ||= @lens.tasks(@account.tasks).where(task_type: 'cirurgia', canceled_at: nil, contact_id: contact_ids)
                           .where('tasks.created_at >= :s OR tasks.due_at >= :s', s: start)
                           .pluck(:contact_id, :created_at, :due_at, :attendance)
                           .map { |cid, created, due, att| { contact_id: cid, created_at: created, due_at: due, attendance: att } }
                           .group_by { |row| row[:contact_id] }
  end

  def consult_since?(contact_id, indication, day)
    Array(consult_rows[[contact_id, indication]]).any? { |at| at >= day }
  end

  def consult_rows
    @consult_rows ||= @lens.tasks(@account.tasks)
                           .where(task_type: 'consulta', canceled_at: nil, contact_id: contact_ids, surgery_indication: %w[indicated not_indicated])
                           .where('tasks.due_at >= ?', start)
                           .pluck(:contact_id, :surgery_indication, :due_at)
                           .each_with_object(Hash.new { |h, k| h[k] = [] }) { |(cid, ind, at), acc| acc[[cid, ind]] << at }
  end
end
