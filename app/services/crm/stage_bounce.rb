# 🔁 item 448 (01/12/2026): VOLTA INDEVIDA para "Envio de Orçamento".
# Achado da Elisângela (prints de 01/12): paciente em "Cirurgia Agendada"
# voltava sozinho para "Envio de Orçamento" quando ele ou a equipe escrevia um
# valor ("R$ 4.900,00" do comprovante, "R$ 300,00" da ciclotorsão). Causa: as
# regras antigas de Automações "Mover card para coluna de Orçamento" e "mover
# para orçamento" (palavras 150, 300, 4.900…) moviam o card de QUALQUER coluna,
# inclusive para trás. Daqui para frente a regra não volta card
# (AutomationRules::ActionService#move_crm_card); este módulo conserta o
# histórico:
#   - volta indevida = entrada do ROBÔ (born_via 'robo') na coluna de orçamento
#     vinda de uma coluna MAIS ADIANTE do mesmo funil;
#   - essa entrada sai dos indicadores (event_type 'volta'), nada é apagado; a
#     re-entrada logo em seguida na coluna de antes (a equipe arrastando o card
#     de volta) também vira 'volta': não é paciente novo chegando ali;
#   - card que AINDA está parado no orçamento por causa disso volta para a
#     coluna de antes, em silêncio (sem automação, sem mensagem, sem Agenda);
#     o histórico ganha uma linha 'volta_corrigida'.
# Tem volta (undo!): as entradas voltam a contar; os cards ficam onde estão.
module Crm::StageBounce
  VOLTA = 'volta'.freeze
  CORRIGIDA = 'volta_corrigida'.freeze
  ENTERED = 'entered'.freeze
  ROBO = 'robo'.freeze

  module_function

  def scope(account)
    Crm::StageLog.joins(crm_contact: :pipeline).where(crm_pipelines: { account_id: account.id })
  end

  # [{ log_id:, reentry_log_id:, card_id:, contact_id:, name:, from_stage:, at:, stuck:, back_to_id:, back_to: }]
  def cases(account, since: 90.days.ago) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity
    target = Crm::BudgetSideEffects.stage(account)
    return [] if target.blank?

    positions = target.pipeline.stages.pluck(:id, :position).to_h.transform_values(&:to_i)
    card_ids = scope(account).where(stage_id: target.id, event_type: ENTERED, cevico_born_via: ROBO)
                             .where(crm_contact_stage_logs: { entered_at: since.. }).distinct.pluck(:crm_contact_id)
    return [] if card_ids.empty?

    cards = Crm::Contact.where(id: card_ids).includes(:contact).index_by(&:id)
    logs = Crm::StageLog.where(crm_contact_id: card_ids).order(:entered_at, :id).group_by(&:crm_contact_id)
    names = target.pipeline.stages.pluck(:id, :name).to_h
    logs.flat_map { |card_id, list| bounces(list, target, positions, since).map { |b| row(b, cards[card_id], target, names) } }
        .compact.sort_by { |r| r[:at] }
  end

  # as voltas de UM card: [[log, log_anterior, log_seguinte]]
  def bounces(list, target, positions, since) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    list.each_with_index.filter_map do |log, i|
      next unless log.stage_id == target.id && log.event_type == ENTERED && log.cevico_born_via == ROBO && log.entered_at >= since

      prev = i.positive? ? list[i - 1] : nil
      next unless prev && positions[prev.stage_id].to_i > positions[target.id].to_i

      [log, prev, list[i + 1]]
    end
  end

  def row((log, prev, nxt), card, target, names) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    return nil if card.blank?

    reentry = nxt if nxt && nxt.stage_id == prev.stage_id && nxt.event_type == ENTERED
    stuck = nxt.nil? && card.stage_id == target.id
    { log_id: log.id, reentry_log_id: reentry&.id, card_id: card.id, contact_id: card.contact_id,
      name: card.contact&.name, from_stage: names[prev.stage_id] || prev.stage_name, at: log.entered_at,
      stuck: stuck, back_to_id: prev.stage_id, back_to: names[prev.stage_id] || prev.stage_name }
  end

  def summary(account, since: 90.days.ago)
    list = cases(account, since: since)
    { total: list.size, cards: list.pluck(:card_id).uniq.size, stuck: list.count { |c| c[:stuck] },
      by_stage: list.group_by { |c| c[:from_stage] }.transform_values(&:size).sort_by { |_, n| -n }.to_h,
      already_marked: scope(account).where(event_type: VOLTA).count, rows: list.last(400).reverse }
  end

  # marca as voltas e devolve os cards parados; { marked:, restored: }
  def apply!(account, since: 90.days.ago)
    list = cases(account, since: since)
    ids = list.flat_map { |c| [c[:log_id], c[:reentry_log_id]] }.compact
    marked = Crm::StageLog.where(id: ids).update_all(event_type: VOLTA, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    target_id = Crm::BudgetSideEffects.stage(account)&.id
    restored = list.select { |c| c[:stuck] }.count { |c| restore!(c, target_id) }
    { marked: marked, restored: restored }
  end

  # o card volta para a coluna de antes sem disparar nada (update_columns pula
  # o reflexo na Agenda e o histórico automático; a linha é escrita aqui)
  def restore!(item, target_id)
    card = Crm::Contact.find_by(id: item[:card_id])
    stage = Crm::Stage.find_by(id: item[:back_to_id])
    return false if card.blank? || stage.blank? || card.stage_id != target_id

    now = Time.current
    Crm::Contact.transaction do
      card.stage_logs.where(stage_id: target_id, left_at: nil).find_each { |open| open.close!(now) }
      card.update_columns(stage_id: stage.id, stage_moved_at: now, updated_at: now) # rubocop:disable Rails/SkipsModelValidations
      card.stage_logs.create!(stage_id: stage.id, stage_name: stage.name, stage_color: stage.color,
                              event_type: CORRIGIDA, entered_at: now)
    end
    true
  end

  # desfaz: as entradas marcadas voltam a contar (os cards ficam onde estão)
  def undo!(account)
    scope(account).where(event_type: VOLTA).update_all(event_type: ENTERED, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end
end
