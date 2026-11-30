# 🔎 VIGIA DO AGENDAMENTO (item 433): a lista "Quase agendou" da tela de
# Agendamentos (quem quis marcar e ficou sem consulta) e a configuração do vigia.
#   GET  scheduling_watch        lista + contadores + configuração
#   PUT  scheduling_watch        grava a configuração (só administrador)
#   POST scheduling_watch/mark   "Visto" / "Descartar" de um caso
#   POST scheduling_watch/scan   "Varrer agora" (só administrador)
# A varredura e as regras moram em Crm::SchedulingWatch.
class Api::V1::Accounts::Crm::SchedulingWatchesController < Api::V1::Accounts::BaseController
  before_action :require_administrator!, only: [:update, :scan]

  W = Crm::SchedulingWatch

  def show
    render json: payload
  end

  def update
    raw = params.require(:scheduling_watch).permit!.to_h
    Cevico::SettingMerge.merge_key!(settings, :ai_config, W::CONFIG_KEY) do |current|
      merged = current.merge(raw.slice('enabled', 'mode', 'hours', 'daily_cap'))
      merged['notify'] = merge_notify(current['notify'], raw['notify']) if raw['notify'].is_a?(Hash)
      W.config(W::CONFIG_KEY => merged) # passa pelo mesmo filtro da leitura: só valores válidos ficam gravados
    end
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
    return render json: { error: 'Ligue o vigia antes de varrer.' }, status: :unprocessable_entity unless W.config(settings.ai_config)['enabled']

    Crm::SchedulingWatchJob.perform_later(Current.account.id)
    render json: { queued: true }
  end

  private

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
      notices: notices_json(state)
    }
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
