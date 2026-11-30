# 🧭 TRIAGEM (item 439): o que vale para a CONTA inteira numa rodada da triagem
# (lido uma vez só): configuração da IA, do vigia e do radar, colunas do funil,
# consultas futuras e pacientes de parceiro.
class Crm::Triage::Context
  W = Crm::SchedulingWatch
  R = Crm::SchedulingRadar

  attr_reader :account, :now, :since, :until_at, :ai_config, :agent, :instagram_agent, :live, :watch_config, :radar_config,
              :automation_active, :booking, :budget_stage_id, :stages, :agent_stage_ids, :partner_contact_ids

  def initialize(account:, since:, until_at:, now: Time.current)
    @account = account
    @now = now
    @since = since
    @until_at = until_at
    @ai_config = CrmSetting.find_by(account_id: account.id)&.ai_config || {}
    @agent = (@ai_config.dig('agents', W::AGENT_KEY) || {}).to_h
    @instagram_agent = (@ai_config.dig('agents', 'instagram') || {}).to_h
    @live = @agent['enabled'] == true && Crm::ResponderAgentJob.live_mode?(@agent)
    @watch_config = W.config(@ai_config)
    @radar_config = R.config(@ai_config)
    # vigia OU radar em modo ATIVO: os casos do tipo 'sistema' são retomados sozinhos
    @automation_active = (@watch_config['enabled'] && @watch_config['mode'] == 'ativo') || R.active?(@ai_config)
    load_stages
    @partner_contact_ids = Crm::PartnerGuard.excluded_contact_ids(account).to_set
  end

  def inbox_ids
    @inbox_ids ||= W.inbox_ids(account, ai_config)
  end

  # consulta FUTURA ativa do contato (Crm::AppointmentRecorder.future_appointment:
  # pelo contato e, sem ele, pela mesma linha de telefone)
  def booked?(fact)
    load_appointments
    return true if @booked_contacts.include?(fact.contact_id)

    digits = fact.phone.to_s.gsub(/\D/, '')
    return false if digits.length < 8

    Array(@booked_phones[digits.last(8)]).any? { |phone| Crm::AppointmentRecorder.same_phone_line?(digits, phone) }
  end

  def config_json
    {
      ia_ligada: @live,
      vigia: { enabled: @watch_config['enabled'], mode: @watch_config['mode'] },
      radar: { enabled: @radar_config['enabled'], mode: @radar_config['mode'] }
    }
  end

  private

  def load_stages
    @stages = Crm::Stage.joins(:pipeline).where(crm_pipelines: { account_id: account.id })
                        .pluck('crm_stages.id', 'crm_stages.pipeline_id', 'crm_stages.position')
                        .to_h { |id, pipeline_id, position| [id, [pipeline_id, position]] }
    booking = Crm::BookingRate.stage(account)
    @booking = booking && { id: booking.id, pipeline_id: booking.pipeline_id, position: booking.position }
    @budget_stage_id = Crm::BudgetSideEffects.stage(account)&.id
    @agent_stage_ids = Array(@agent['stage_ids']).map(&:to_i).select(&:positive?).to_set
  end

  def load_appointments
    return if @booked_contacts

    rows = account.tasks.where(task_type: 'consulta', canceled_at: nil).where('due_at > ?', now)
                  .where.not(status: 'done').pluck(:contact_id, :phone)
    @booked_contacts = rows.filter_map(&:first).to_set
    @booked_phones = Hash.new { |h, k| h[k] = [] }
    rows.each do |_contact_id, phone|
      digits = phone.to_s.gsub(/\D/, '')
      @booked_phones[digits.last(8)] << phone if digits.length >= 8
    end
  end
end
