# 📡 Item 427: para quem é um aviso do Radar (Meu Painel, popup e contador
# da barra lateral). Um aviso pode ir para UMA pessoa ('user_id'), para
# VÁRIAS ('user_ids' — duas vigias na mesma coluna, ex.: Natália e Vaneide)
# ou para todos (sem pessoa). Também diz se o Radar que criou o aviso está
# ligado (o da entrada e o da jornada têm interruptores separados).
module Crm::RadarAudience
  # marca do aviso → chave do agente que o criou
  RADAR_AGENTS = { 'jornada' => 'journey_radar' }.freeze

  module_function

  def targets(alert, now = Time.current)
    return [alert['backup_user_id'].to_i] if escalated?(alert, now)

    ids = Array(alert['user_ids']).map(&:to_i).reject(&:zero?)
    ids = [alert['user_id'].to_i] if ids.empty? && alert['user_id'].present?
    ids.uniq
  end

  def targeted?(alert, now = Time.current)
    targets(alert, now).any?
  end

  def for_user?(alert, user_id, now = Time.current)
    targets(alert, now).include?(user_id.to_i)
  end

  # 📡 "passa para": o paciente continua sem resposta (o aviso ainda existe)
  # e já passou a hora marcada → o aviso agora é da pessoa de reserva
  def escalated?(alert, now = Time.current)
    return false if alert['backup_user_id'].blank? || alert['escalate_at'].blank?

    at = Time.zone.parse(alert['escalate_at'].to_s)
    at.present? && at <= now
  rescue ArgumentError
    false
  end

  # o aviso como a tela deve mostrar: depois do prazo, com a dona nova
  # ("Vaneide · antes com Natália")
  def present(alert, now = Time.current)
    return alert unless escalated?(alert, now)

    from = alert['user_name'].presence
    name = [alert['backup_user_name'].presence || 'Reserva', ("antes com #{from}" if from)].compact.join(' · ')
    alert.except('user_ids').merge('user_id' => alert['backup_user_id'].to_i, 'user_name' => name, 'escalated' => true)
  end

  # direcionado a mim, ou aviso geral (sem pessoa)
  def visible_to?(alert, user_id, now = Time.current)
    !targeted?(alert, now) || for_user?(alert, user_id, now)
  end

  # o Radar que criou este aviso está ligado? (avisos extras — ligação
  # perdida, "não vou" da jornada, agentes — valem sempre)
  def radar_enabled?(alert, ai_config)
    return true if Crm::RadarExtraAlerts.extra?(alert)

    agent_key = RADAR_AGENTS.fetch(alert['radar'].to_s, 'opportunity')
    ai_config.to_h.dig('agents', agent_key, 'enabled') == true
  end
end
