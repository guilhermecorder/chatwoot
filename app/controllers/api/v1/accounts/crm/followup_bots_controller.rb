class Api::V1::Accounts::Crm::FollowupBotsController < Api::V1::Accounts::BaseController
  # toggle é a CHAVE DE EMERGÊNCIA: qualquer atendente pode pausar/religar
  # um robô que estiver se comportando mal (gerenciar continua admin-only)
  include Crm::AccessControl
  include Crm::ResolvesPeriod # 🧠 resultado do follow-up na régua de período padrão

  before_action :bot, only: [:update, :destroy, :toggle]

  def index
    bots = Current.account.crm_followup_bots.includes(:inbox, :sender).order(created_at: :desc)
    # robô da coluna (modo programação) + robô global que marcou esta coluna (item 315)
    bots = bots.where('stage_id = ? OR stage_ids @> ?', params[:stage_id].to_i, [params[:stage_id].to_i].to_json) if params[:stage_id].present?
    render json: bots.map { |b| bot_json(b) }
  end

  def create
    new_bot = Current.account.crm_followup_bots.create!(bot_params.merge(sender: Current.user))
    render json: bot_json(new_bot), status: :created
  end

  def update
    bot.update!(bot_params)
    render json: bot_json(bot)
  end

  def destroy
    bot.destroy!
    head :no_content
  end

  # POST /crm/followup_bots/:id/toggle — pausa/religa e registra QUEM mexeu
  # no registro de atividade (auditável no card do robô)
  def toggle
    bot.update!(active: !bot.active)

    log = bot.activity_log.presence || {}
    event = {
      'at' => Time.current.iso8601, 'type' => 'toggle',
      'note' => "#{bot.active ? '▶️ religado' : '⏸ pausado'} por #{Current.user.name}"
    }
    log['events'] = ([event] + Array(log['events'])).first(60)
    bot.update_columns(activity_log: log) # rubocop:disable Rails/SkipsModelValidations

    render json: bot_json(bot)
  end

  # item 315: exemplo da cutucada escrita pela IA para uma conversa real do
  # robô (a mais recente em silêncio nas caixas marcadas) — nada é enviado
  def ai_preview
    conversation = preview_conversation
    return render json: { error: 'Nenhuma conversa recente para servir de exemplo.' }, status: :unprocessable_entity if conversation.nil?

    result = Crm::FollowupAiNudgeService.new(conversation: conversation, step: preview_step).call
    return render json: { error: result[:error] }, status: :unprocessable_entity if result[:error]

    render json: { text: result[:text], reason: result[:reason], conversation_id: conversation.id,
                   contact_name: conversation.contact&.name, inbox_name: conversation.inbox&.name }
  end

  # ── 🧠 FOLLOW-UP INTELIGENTE (13/10) ──
  # GET /crm/followup_bots/smart — config da conta (com os padrões)
  def smart
    render json: smart_json
  end

  # PUT /crm/followup_bots/smart — grava SÓ a chave followup_smart pelo gravador
  # único (Cevico::SettingMerge: trava na linha e relê a coluna fresca), sem
  # apagar o que outra tela gravou no agenda_config ao mesmo tempo
  def update_smart
    Cevico::SettingMerge.merge!(Current.account, :agenda_config) do |cfg|
      cfg['followup_smart'] = sanitize_smart(cfg['followup_smart'] || {})
      cfg
    end
    render json: smart_json
  end

  # GET /crm/followup_bots/results?preset=month — resultado por coluna do CRM
  def results
    from, to = standard_period_range || [Crm::ResolvesPeriod::PERIOD_TZ.now.beginning_of_month, Time.current]
    render json: Crm::FollowupResults.new(Current.account, from: from, to: to).call.merge(period: params[:preset].presence || 'month')
  end

  private

  def smart_json
    Crm::FollowupBotJob.new.send(:smart, Current.account)
  end

  BOOL = ActiveModel::Type::Boolean.new

  def sanitize_smart(current) # rubocop:disable Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
    raw = params.require(:followup_smart)
    out = current.slice('leitura', 'fim_de_semana', 'lead_frio', 'etapas_longas', 'etapas_longas_teto', 'reativacao')
    %w[leitura fim_de_semana lead_frio etapas_longas].each { |k| out[k] = BOOL.cast(raw[k]) == true if raw.key?(k) }
    # 📆 teto diário das etapas longas por número (0 = sem teto)
    out['etapas_longas_teto'] = raw[:etapas_longas_teto].to_i.clamp(0, 500) if raw.key?(:etapas_longas_teto)
    return out unless raw.key?(:reativacao)

    re = raw[:reativacao]
    react = (out['reativacao'] || {}).dup
    react['ativa'] = BOOL.cast(re[:ativa]) == true if re.key?(:ativa)
    react['dias'] = re[:dias].to_i.clamp(1, 60) if re.key?(:dias)
    react['modelos'] = sanitize_models(re[:modelos]) if re.key?(:modelos)
    sanitize_by_type!(react, re)
    out.merge('reativacao' => react)
  end

  # 🔁 item 437: mensagem e dias por TIPO de adiamento (data, pensar, agora_nao, longe, convenio)
  def sanitize_by_type!(react, raw) # rubocop:disable Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
    tipos = Crm::FollowupConversationReader::TIPOS
    if raw.key?(:modelos_por_tipo)
      by_type = raw[:modelos_por_tipo].presence
      react['modelos_por_tipo'] = tipos.each_with_object({}) do |tipo, acc|
        models = sanitize_models(by_type && by_type[tipo])
        acc[tipo] = models if models.present?
      end
    end
    return unless raw.key?(:dias_por_tipo)

    days = raw[:dias_por_tipo].presence
    react['dias_por_tipo'] = (tipos - ['data']).each_with_object({}) do |tipo, acc|
      value = days && days[tipo]
      acc[tipo] = value.to_i.clamp(1, 365) if value.present?
    end
  end

  # { "<inbox_id>" => { message, template_params } } só das caixas de WhatsApp da conta
  def sanitize_models(raw)
    whatsapp = Current.account.inboxes.where(channel_type: 'Channel::Whatsapp').pluck(:id).map(&:to_s)
    return {} if raw.blank?

    raw.to_unsafe_h.slice(*whatsapp).each_with_object({}) do |(inbox_id, model), acc|
      next unless model.is_a?(Hash) && model['template_params'].is_a?(Hash) && model['template_params']['name'].present?

      acc[inbox_id] = { 'message' => model['message'].to_s[0, 1500], 'template_params' => model['template_params'] }
    end
  end

  def bot
    @bot ||= Current.account.crm_followup_bots.find(params[:id])
  end

  def bot_params
    permitted = params.require(:followup_bot).permit(
      :name, :inbox_id, :pipeline_id, :stage_id, :active, :starts_at, :ends_at,
      # item 315: kind 'ai' + orientação para a IA; caixas e colunas em que atua
      steps: [:delay_hours, :delay_value, :delay_unit, :delay_from, :kind, :message, :ai_instructions,
              { template_params: {}, skip_labels: [], only_labels: [] }],
      required_labels: [], exclude_labels: [], inbox_ids: [], stage_ids: []
    )
    if permitted.key?(:inbox_ids)
      permitted[:inbox_ids] = Array(permitted[:inbox_ids]).map(&:to_i) & Current.account.inboxes.pluck(:id)
      permitted[:inbox_id] = nil # as fichas substituem a caixa única antiga (senão ela segue valendo escondida)
    end
    permitted[:stage_ids] = Array(permitted[:stage_ids]).map(&:to_i) & account_stage_ids if permitted.key?(:stage_ids)
    permitted
  end

  def inbox_names
    @inbox_names ||= Current.account.inboxes.pluck(:id, :name).to_h
  end

  def account_stage_ids
    Crm::Stage.joins(:pipeline).where(crm_pipelines: { account_id: Current.account.id }).pluck(:id)
  end

  # mesma seleção do robô (caixas marcadas + cerca dos parceiros do Oftalmofácil,
  # que nunca passam por IA), só em caixas de WhatsApp
  def preview_conversation
    inbox_ids = Array(params[:inbox_ids]).map(&:to_i) & Current.account.inboxes.pluck(:id)
    probe = Crm::FollowupBot.new(account: Current.account, inbox_ids: inbox_ids)
    scope = Crm::FollowupBotJob.new.candidates(probe).joins(:inbox).where(inboxes: { channel_type: 'Channel::Whatsapp' })
    scope = scope.where(id: params[:conversation_id]) if params[:conversation_id].present?
    scope.reorder(last_activity_at: :desc).first
  end

  def preview_step
    { 'kind' => 'ai', 'ai_instructions' => params[:ai_instructions].to_s[0, 1500],
      'delay_value' => params[:delay_value].presence || 24, 'delay_unit' => params[:delay_unit].presence || 'hours' }
  end

  def bot_json(b)
    {
      id: b.id,
      name: b.name,
      inbox_id: b.inbox_id,
      inbox_name: b.inbox&.name,
      pipeline_id: b.pipeline_id,
      stage_id: b.stage_id,
      active: b.active,
      steps: b.ordered_steps,
      required_labels: b.required_labels || [],
      exclude_labels: b.exclude_labels || [],
      inbox_ids: b.acting_inbox_ids, stage_ids: b.acting_stage_ids, # item 315
      inbox_names: inbox_names.values_at(*b.acting_inbox_ids).compact,
      starts_at: b.starts_at, ends_at: b.ends_at,
      created_at: b.created_at,
      last_run_at: b.last_run_at,
      window_status: window_status(b),
      activity: activity_json(b)
    }
  end

  # por que o robô pode estar parado — pra tela avisar em vez de falhar em silêncio
  def window_status(bot)
    return 'pausado' unless bot.active
    return 'janela_encerrada' if bot.ends_at.present? && Time.current > bot.ends_at
    return 'ainda_nao_comecou' if bot.starts_at.present? && Time.current < bot.starts_at

    'ok'
  end

  def activity_json(bot)
    log = bot.activity_log.presence || {}
    { last_run: log['last_run'], events: Array(log['events']).first(30) }
  end
end
