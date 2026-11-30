# ⏸ TRIAGEM (item 439): a pausa do Atendente do WhatsApp lida SEM banco.
# Espelho do Crm::ResponderPause.active? / .due / .handoff_pending?, para rodar
# em lote: o único dado que lá vem do banco (a 1ª fala do paciente depois de a
# IA chamar a equipe) chega pronto em `wrote_at` (Crm::Triage::Facts).
# Se as regras do Crm::ResponderPause mudarem, mudar aqui também.
module Crm::Triage::Pause
  module_function

  # pausada DE VERDADE agora? (pausa vencida não conta)
  def active?(state, ai_config, now:, wrote_at: nil)
    return false unless state.is_a?(Hash) && state['paused']

    !due?(state, ai_config, now, wrote_at)
  end

  # a pausa gravada JÁ VENCEU? (mesmos prazos do Crm::ResponderPause.due)
  def due?(state, ai_config, now, wrote_at) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    return false if state['urgente'] || state['sem_prazo']

    at = parse_time(state['at'])
    return false if at.nil?

    case state['reason']
    when Crm::ResponderPause::HUMAN
      minutes = Crm::ResponderPause.setting(ai_config, 'responder_resume_after_human_minutes')
      minutes.positive? && at <= now - minutes.minutes
    when Crm::ResponderPause::HANDOFF
      minutes = Crm::ResponderPause.setting(ai_config, 'responder_resume_after_handoff_minutes')
      minutes.positive? && wrote_at.present? && wrote_at <= now - minutes.minutes
    when Crm::ResponderPause::INDICATION
      limit = parse_time(state['until'])
      limit.present? && limit <= now
    else
      false
    end
  end

  # a IA voltou a responder SEM a equipe ter atendido o pedido dela? (vale 24 h)
  def handoff_pending?(state, now)
    pending = state.is_a?(Hash) ? state[Crm::ResponderPause::PENDING_KEY] : nil
    return false unless pending.is_a?(Hash)

    at = parse_time(pending['at'])
    at.present? && at > now - Crm::ResponderPause::PENDING_TTL
  end

  def parse_time(value)
    return nil if value.blank?

    Time.zone.parse(value.to_s)
  rescue ArgumentError, TypeError
    nil
  end
end
