# Resumo da conversa para o card do painel lateral: estágio do CRM,
# etiquetas, métricas de responsividade e a análise de IA (armazenada).
class Api::V1::Accounts::Crm::ConversationSummariesController < Api::V1::Accounts::BaseController # rubocop:disable Metrics/ClassLength
  before_action :conversation

  # GET /api/v1/accounts/:account_id/crm/conversation_summary?conversation_id=X
  def show
    render json: summary_json
  end

  # POST /api/v1/accounts/:account_id/crm/conversation_summary/analyze
  def analyze
    result = Crm::ConversationInsightService.new(conversation: @conversation).call

    if result[:error]
      render json: { error: result[:error] }, status: :unprocessable_entity
    else
      # merge atômico: não pode apagar o marcador do follow-up nem a pausa
      Cevico::AttributeMerge.merge!(@conversation) do |attrs|
        attrs.merge('ai_insight' => result.stringify_keys)
      end
      render json: { ai: result }
    end
  end

  # POST /crm/conversation_summary/sales_help — Consultor Comercial ao vivo:
  # identifica a objeção do paciente e sugere respostas para a vendedora
  def sales_help
    result = Crm::SalesCoachService.new(conversation: @conversation).coach

    if result[:error]
      render json: { error: result[:error] }, status: :unprocessable_entity
    else
      render json: { sales: result }
    end
  end

  # POST /crm/conversation_summary/move_stage — move o card do contato de
  # coluna DIRETO da conversa (mesmos disparos de automação do board)
  def move_stage # rubocop:disable Metrics/AbcSize
    card = find_card
    return render json: { error: 'Contato ainda não tem card no CRM.' }, status: :unprocessable_entity if card.blank?

    new_stage = Crm::Stage.joins(:pipeline)
                          .where(crm_pipelines: { account_id: Current.account.id })
                          .find(params[:stage_id])
    # 🧭 Rodada 5 da auditoria (#196): o card NUNCA troca de funil por aqui
    # (trocar o pipeline_id transformava paciente da CEVICO em "parceiro" —
    # sem IA nem automação — ou estourava o índice único contato+funil).
    # A coluna vale para o card do contato NAQUELE funil (padrão do
    # Crm::AttendanceReflector); sem card lá, recusa — como o board recusa
    # coluna de outro funil.
    card = Crm::Contact.find_by(contact_id: card.contact_id, pipeline_id: new_stage.pipeline_id) if card.pipeline_id != new_stage.pipeline_id
    if card.blank?
      return render json: { error: 'Esta coluna é de outro funil, onde o contato não tem card.' },
                    status: :unprocessable_entity
    end

    previous_stage = card.stage

    if new_stage.id != card.stage_id
      card.update!(stage_id: new_stage.id)

      CrmAutomationTriggerService.new(crm_contact: card, new_stage: new_stage,
                                      previous_stage: previous_stage, event_type: 'card_entered').call
      CrmAutomationTriggerService.new(crm_contact: card, new_stage: previous_stage,
                                      previous_stage: previous_stage, event_type: 'card_left').call
    end

    render json: { stage: stage_json }
  end

  # POST /crm/conversation_summary/toggle_followup — TRAVA individual:
  # a atendente pausa/reativa o follow-up SÓ para este paciente (todos os
  # robôs param de cutucá-lo). Aberto a qualquer atendente — é o freio de
  # emergência de quem está vendo a conversa.
  def toggle_followup
    contact = @conversation.contact
    return render json: { error: 'Conversa sem contato.' }, status: :unprocessable_entity if contact.blank?

    paused = ActiveModel::Type::Boolean.new.cast(params[:paused])
    # merge atômico: gravar a pausa não pode ser apagado por outra escrita
    # concorrente no contato (sexo/nps/fechamento) — senão o robô volta a cutucar
    Cevico::AttributeMerge.merge!(contact) do |attrs|
      if paused
        attrs.merge('cevico_followup_paused' => { 'by' => Current.user.name, 'at' => Time.current.iso8601 })
      else
        attrs.except('cevico_followup_paused')
      end
    end

    render json: { followup: followup_json }
  end

  # GET /crm/conversation_summary/responder — item 212 (23/09): só o estado
  # do Atendente IA nesta conversa, leve (sem previsões nem métricas), para a
  # chavinha no topo da conversa.
  def responder
    render json: { responder: responder_json }
  end

  # POST /crm/conversation_summary/toggle_responder — 🤖 item 207 (23/09):
  # botão "ligar/desligar a IA para esta pessoa" dentro da conversa. Mesmo
  # estado que o 👍/mensagem humana usam (cevico_atendente_wa), com nota
  # interna dizendo quem foi. Assim a equipe conversa com o paciente e religa
  # o Atendente sem mandar emoji para ele.
  def toggle_responder
    paused = ActiveModel::Type::Boolean.new.cast(params[:paused])
    # 🛑 item 428: paciente com a IA desligada DE VEZ — a chavinha da conversa não religa
    if !paused && Crm::AiBlock.conversation_blocked?(@conversation)
      return render json: { error: 'IA desligada de vez para este cliente: tire o bloqueio no botão vermelho.' },
                    status: :unprocessable_entity
    end

    value = paused ? { 'paused' => true, 'reason' => 'botao', 'by' => Current.user.name, 'at' => Time.current.iso8601 } : {}
    Cevico::AttributeMerge.merge!(@conversation) { |attrs| attrs.merge(Crm::ResponderAgentJob::STATE_KEY => value) }
    note = if paused
             "⏸ Atendente IA do WhatsApp DESLIGADO nesta conversa por #{Current.user.name} (chavinha da conversa)."
           else
             "▶️ Atendente IA do WhatsApp LIGADO nesta conversa por #{Current.user.name} (chavinha da conversa)."
           end
    @conversation.messages.create!(account_id: @conversation.account_id, inbox_id: @conversation.inbox_id,
                                   message_type: :activity, private: true, content: note)
    render json: { responder: responder_json }
  end

  # POST /crm/conversation_summary/ai_block — 🛑 item 428 (27/11): o terceiro
  # botão. blocked=true desliga a IA DE VEZ para o PACIENTE (todas as caixas e
  # conversas, de agora e futuras; nenhum robô manda mensagem sozinho);
  # blocked=false tira o bloqueio. Qualquer pessoa da equipe LIGA o bloqueio
  # (é freio, como a trava do follow-up); TIRAR é só do administrador — nada
  # religa sozinho, nem por engano de quem está atendendo.
  def ai_block
    contact = @conversation.contact
    return render json: { error: 'Conversa sem contato.' }, status: :unprocessable_entity if contact.blank?

    if ActiveModel::Type::Boolean.new.cast(params[:blocked])
      unless Crm::AiBlock.blocked?(contact)
        Crm::AiBlock.block!(contact, user: Current.user, reason: params[:reason], obs: params[:obs], conversation: @conversation)
      end
    elsif Crm::AiBlock.blocked?(contact)
      return render json: { error: 'Só um administrador tira o bloqueio "IA desligada de vez".' }, status: :forbidden unless ai_block_admin?

      Crm::AiBlock.unblock!(contact, user: Current.user, conversation: @conversation)
    end
    @conversation.reload
    render json: { responder: responder_json }
  end

  private

  def ai_block_admin?
    Current.account_user&.administrator? == true
  end

  def ai_block_json
    Crm::AiBlock.as_json(@conversation.contact, can_unblock: ai_block_admin?)
  end

  def conversation
    @conversation ||= Current.account.conversations.find_by!(display_id: params[:conversation_id])
  end

  def summary_json
    {
      stage: stage_json,
      labels: @conversation.label_list,
      metrics: metrics_json,
      ai: @conversation.additional_attributes&.[]('ai_insight'),
      ai_configured: ai_configured?,
      followup: followup_json,
      responder: responder_json
    }
  end

  # estado do follow-up para ESTA conversa: pausado para o paciente? e quais
  # robôs alcançam esta conversa (por coluna do card ou por caixa)
  # 🤖 estado do Atendente IA do WhatsApp NESTA conversa (item 207)
  REASON_TEXT = {
    'humano_assumiu' => 'pausou sozinho quando o atendimento humano respondeu',
    'chamar_humano' => 'o agente pediu atendimento humano',
    'botao' => 'desligado pelo botão'
  }.freeze

  def responder_json # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    cfg = CrmSetting.find_by(account: Current.account)&.ai_config || {}
    agents = (cfg['agents'] || {}).slice(*CrmListener::RESPONDER_KEYS).select do |_k, a|
      a['enabled'] == true && Array(a['inbox_ids']).map(&:to_i).include?(@conversation.inbox_id)
    end
    state = @conversation.additional_attributes&.[](Crm::ResponderAgentJob::STATE_KEY) || {}
    {
      available: agents.any?,
      live: agents.values.any? { |a| Crm::ResponderAgentJob.live_mode?(a) },
      paused: state['paused'] == true,
      reason: state['reason'],
      reason_text: REASON_TEXT[state['reason'].to_s] || state['reason'],
      by: state['by'],
      at: state['at'],
      # ⏱️ 13/11: quando a IA volta sozinha (ai_config.auto_resume) — nil = não volta
      resume_at: (Crm::AiBlock.conversation_blocked?(@conversation) ? nil : auto_resume_at(cfg, state)),
      # 🛑 item 428: o bloqueio do PACIENTE vem junto (a chavinha trava e o
      # botão vermelho aparece mesmo em caixa sem atendente de IA)
      block: ai_block_json
    }
  end

  def auto_resume_at(cfg, state)
    auto = Crm::ResponderAutoResumeJob.config(CrmSetting.new(ai_config: cfg))
    return nil if auto.nil?

    Crm::ResponderAutoResumeJob.resume_at(@conversation, state, Crm::ResponderAutoResumeJob.minutes_for(@conversation, auto))&.iso8601
  rescue StandardError
    nil
  end

  def followup_json
    paused = @conversation.contact&.additional_attributes&.[]('cevico_followup_paused')
    {
      paused: paused.present?,
      paused_by: paused.is_a?(Hash) ? paused['by'] : nil,
      bots: followup_bots_json
    }
  end

  # robôs que alcançam ESTA conversa (por coluna do card ou por caixa), cada
  # um com a PREVISÃO (rodada 158): a mesma decisão do robô, sem enviar nada —
  # o que já saiu, o que foi pulado, quando sai a próxima e por quê
  def followup_bots_json
    card = find_card
    job = Crm::FollowupBotJob.new
    Current.account.crm_followup_bots.order(:id).filter_map do |bot|
      next unless bot_reaches?(bot, card)

      { id: bot.id, name: bot.name, active: bot.active, forecast: safe_forecast(job, bot) }
    end
  end

  # item 315: caixas e colunas em que o robô atua (listas; vazio = todas) —
  # a mesma seleção de Crm::FollowupBotJob#conversations
  def bot_reaches?(bot, card)
    inbox_ids = bot.acting_inbox_ids
    return false unless inbox_ids.empty? || inbox_ids.include?(@conversation.inbox_id)
    return card.present? && bot.stage_id == card.stage_id if bot.stage_scoped?

    stage_ids = bot.acting_stage_ids
    stage_ids.empty? || Crm::Contact.exists?(contact_id: @conversation.contact_id, stage_id: stage_ids)
  end

  def safe_forecast(job, bot)
    job.forecast(bot, @conversation)
  rescue StandardError => e
    Rails.logger.warn("[CEVICO followup] previsão conversa #{@conversation.id}: #{e.message}")
    nil
  end

  def find_card
    contact_id = @conversation.contact_id
    return nil if contact_id.blank?

    Crm::Contact.joins(:pipeline, :stage)
                .where(crm_pipelines: { account_id: Current.account.id }, contact_id: contact_id)
                .order('crm_pipelines.position')
                .first
  end

  # card do CRM do contato: em qual coluna/funil ele está + as colunas do
  # funil (para os botões de mover direto da conversa)
  def stage_json
    card = find_card
    return nil unless card

    {
      stage_id: card.stage_id,
      stage_name: card.stage.name,
      stage_color: card.stage.color,
      pipeline_name: card.pipeline.name,
      stages: card.pipeline.stages.order(:position).map do |s|
        { id: s.id, name: s.name, color: s.color }
      end
    }
  end

  def metrics_json
    scope = @conversation.messages.where(message_type: [:incoming, :outgoing], private: false)
    incoming = scope.where(message_type: :incoming).count
    outgoing = scope.where(message_type: :outgoing).count
    last_patient_at = scope.where(message_type: :incoming).maximum(:created_at)

    {
      patient_messages: incoming,
      clinic_messages: outgoing,
      # % de respostas do paciente em relação ao que a clínica manda
      responsiveness: outgoing.positive? ? [(incoming.to_f / outgoing * 100).round, 100].min : nil,
      last_patient_message_at: last_patient_at
    }
  end

  def ai_configured?
    (CrmSetting.find_by(account: Current.account)&.ai_config || {})['api_key'].present?
  end
end
