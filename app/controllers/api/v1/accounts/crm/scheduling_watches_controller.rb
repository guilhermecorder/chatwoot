# 🔎 VIGIA DO AGENDAMENTO (item 433): a lista "Quase agendou" da tela de
# Agendamentos (quem quis marcar e ficou sem consulta) e a configuração do vigia.
#   GET  scheduling_watch        lista + contadores + configuração
#   PUT  scheduling_watch        grava a configuração (só administrador)
#   POST scheduling_watch/mark   "Visto" / "Descartar" de um caso
#   POST scheduling_watch/scan   "Varrer agora" (só administrador)
# A varredura e as regras moram em Crm::SchedulingWatch.
#
# 📡 item 434: o RADAR DO AGENDAMENTO usa a mesma tela e o mesmo endereço.
#   GET  scheduling_watch?audit=1     + as leituras da IA (o que leu, decidiu e fez)
#   PUT  scheduling_watch             aceita também `scheduling_radar` (só administrador)
#   POST scheduling_watch/radar_pass  "Passar agora" (só administrador)
class Api::V1::Accounts::Crm::SchedulingWatchesController < Api::V1::Accounts::BaseController
  before_action :require_administrator!, only: [:update, :scan, :radar_pass]

  W = Crm::SchedulingWatch
  R = Crm::SchedulingRadar
  RADAR_FIELDS = (%w[enabled mode times weekend stage_ids no_card model template] + R::LIMITS.keys).freeze

  def show
    render json: payload
  end

  def update
    update_watch(params[:scheduling_watch].permit!.to_h) if params[:scheduling_watch].present?
    update_radar(params[:scheduling_radar].permit!.to_h) if params[:scheduling_radar].present?
    render json: payload
  end

  def mark
    conversation = Current.account.conversations.find_by!(display_id: params[:conversation_id])
    stamp = W.mark!(conversation, params[:status].to_s, user: Current.user)
    return render json: { error: 'Caso não encontrado.' }, status: :unprocessable_entity if stamp.blank?

    W.log_event!(settings, conversation, "vigia_#{params[:status]}", "#{Current.user.name} marcou como #{params[:status]}")
    render json: W.row(conversation)
  end

  def scan
    unless W.config(settings.ai_config)['enabled'] || R.enabled?(settings.ai_config)
      return render json: { error: 'Ligue o vigia antes de varrer.' }, status: :unprocessable_entity
    end

    Crm::SchedulingWatchJob.perform_later(Current.account.id)
    render json: { queued: true }
  end

  # 📡 "Passar agora": uma passada do radar fora dos horários marcados (vale o
  # modo em que ele está: na sombra só registra o que faria)
  def radar_pass
    return render json: { error: 'Ligue o radar antes de passar.' }, status: :unprocessable_entity unless R.enabled?(settings.ai_config)

    slot = "#{Time.current.in_time_zone(R::TZ).strftime('%Y-%m-%d %H:%M')} manual"
    Crm::SchedulingRadarJob.perform_later(Current.account.id, slot)
    render json: { queued: true, slot: slot }
  end

  private

  def update_watch(raw)
    Cevico::SettingMerge.merge_key!(settings, :ai_config, W::CONFIG_KEY) do |current|
      merged = current.merge(raw.slice('enabled', 'mode', 'hours', 'daily_cap'))
      merged['notify'] = merge_notify(current['notify'], raw['notify']) if raw['notify'].is_a?(Hash)
      W.config(W::CONFIG_KEY => merged) # passa pelo mesmo filtro da leitura: só valores válidos ficam gravados
    end
  end

  # só os campos conhecidos, e sempre pelo filtro da leitura (valor fora da faixa cai no padrão)
  def update_radar(raw)
    Cevico::SettingMerge.merge_key!(settings, :ai_config, R::CONFIG_KEY) do |current|
      R.config(R::CONFIG_KEY => current.merge(raw.slice(*RADAR_FIELDS)))
    end
  end

  def settings
    @settings ||= CrmSetting.find_or_create_by!(account: Current.account)
  end

  # as fases e o modelo chegam aos pedaços (a tela salva um campo por vez)
  def merge_notify(current, raw)
    current = {} unless current.is_a?(Hash)
    merged = current.merge(raw.slice('enabled', 'inbox_id', 'template_params', 'message_preview', 'times'))
    if raw['phases'].is_a?(Hash)
      phases = current['phases'].is_a?(Hash) ? current['phases'] : {}
      merged['phases'] = phases.merge(raw['phases'].slice(*W::FASES.keys)) { |_fase, old, new| (old || {}).merge(new || {}) }
    end
    merged
  end

  def payload
    ai_config = settings.reload.ai_config || {}
    rows = W.case_conversations(Current.account).map { |conversation| W.row(conversation) }
    state = W.state(ai_config)
    {
      config: config_json(W.config(ai_config)),
      can_configure: admin?,
      rows: rows.reject { |r| r[:status] == 'descartado' },
      counts: W.counts(rows),
      motivos: W::MOTIVOS.transform_values { |m| m.slice(:rotulo, :tipo) },
      phases: W::FASES,
      phase_owners: phase_owners,
      suggested_template: W::SUGGESTED_TEMPLATE,
      last_run: state['last_run'],
      notices: notices_json(state),
      radar: radar_json(ai_config)
    }
  end

  # 📡 item 434: configuração, placar das passadas e (com ?audit=1) as leituras da IA
  def radar_json(ai_config) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity
    cfg = R.config(ai_config)
    agent = R.agent_config(ai_config)
    {
      config: cfg, hours: [R::HOURS.first, R::HOURS.last], limits: R::LIMITS,
      vereditos: R::VEREDITOS.transform_values { |v| v.slice(:rotulo, :caso) }, acoes: R::ACOES,
      passes: R.passes(ai_config),
      next_slot: R.due_slot(cfg),
      today: R.state(ai_config).dig('days', Time.current.in_time_zone(R::TZ).to_date.to_s) || {},
      agent_live: agent['enabled'] == true && Crm::ResponderAgentJob.live_mode?(agent),
      stages: Crm::StageEngine.rows(Current.account, agent).map { |row| radar_stage(cfg, agent, row) },
      inboxes: radar_inboxes(ai_config, cfg),
      models: admin? ? radar_models(ai_config) : [],
      rows: params[:audit].present? ? R.read_conversations(Current.account).map { |conversation| R.row(conversation) } : nil
    }
  end

  def radar_stage(cfg, agent, row)
    stage_id = row[:slot] == Crm::StageEngine::NO_CARD ? nil : row[:slot].to_i
    { slot: row[:slot], name: row[:name], on: R.stage_covered?(cfg, agent, stage_id) }
  end

  # cada caixa do radar e se a mensagem modelo da retomada está aprovada nela
  def radar_inboxes(ai_config, cfg)
    Current.account.inboxes.where(id: R.inbox_ids(Current.account, ai_config)).order(:id).map do |inbox|
      template, why = R.template_for(inbox, cfg['template'])
      { id: inbox.id, name: inbox.name, template_ok: template.present?, template_note: why, template_body: template&.dig('body') }
    end
  end

  # motores que a conta pode usar no leitor (só os fornecedores com chave salva)
  def radar_models(ai_config)
    Crm::LlmCatalog.catalog(Current.account, ai_config: ai_config).select { |provider| provider[:key_set] }.flat_map do |provider|
      provider[:models].map { |model| { value: model[:value], label: model[:label], hint: model[:hint] } }
    end
  end

  def admin?
    Current.account_user&.administrator? == true
  end

  # os últimos avisos por WhatsApp (enviado / não saiu e por quê): só para administrador
  def notices_json(state)
    return [] unless admin?

    log = state[Crm::SchedulingWatch::Notifier::LOG_KEY] || {}
    log.to_a.last(6).reverse.map { |key, entry| entry.merge('key' => key) }
  end

  # o telefone da responsável só aparece para administrador
  def config_json(config)
    return config if admin?

    config.merge('notify' => config['notify'].merge('phases' => config['notify']['phases'].transform_values { |p| p.except('phone') }))
  end

  # quem já é dona de cada fase nos painéis (Configurações → Painéis): vira a sugestão de nome
  def phase_owners
    owners = (settings.agenda_config || {})['panel_owners'] || {}
    users = Current.account.users.where(id: owners.values).index_by(&:id)
    W::FASES.keys.index_with { |fase| users[owners[fase].to_i]&.available_name }
  end
end
