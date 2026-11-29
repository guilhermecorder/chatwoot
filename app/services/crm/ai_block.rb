# 🛑 IA DESLIGADA DE VEZ (item 428, 27/11/2026). Pedido do Guilherme: "é
# importante a gente ter um botão de realmente desligar a IA… tem algumas
# pessoas que nós queremos realmente que desative… um botãozinho vermelho,
# ele fica sempre cinzinha, mas quando a pessoa realmente quer desativar e
# manter desativo… um terceiro botão".
#
# A chavinha "IA ligada / desligada" (item 207/212) vale só para UMA conversa
# e volta sozinha (👍 da equipe, prazo da pausa vencido, conversa nova). Este
# bloqueio é do PACIENTE (contato): vale em todas as caixas e conversas, de
# agora e futuras, e cala TUDO que manda mensagem sozinho — atendentes de IA
# (WhatsApp e Instagram), robôs de follow-up, lembretes e confirmações,
# jornada, campanhas e lotes, régua, colheita, NPS, automações, agente de
# ligação. A equipe continua falando com ele normalmente, à mão.
#
# Nada tira o bloqueio sozinho: só uma pessoa da equipe, pelo botão. Quem
# desligou, quando e por quê ficam gravados no contato (com histórico) e numa
# nota interna em cada conversa aberta dele.
#
# Gravado em contact.additional_attributes (sem migration):
#   cevico_ia_desligada      => { by, by_id, at, reason, reason_text, obs }
#   cevico_ia_desligada_hist => [ { acao: 'desligou'|'religou', by, by_id, at, reason } … ] (últimos 20)
module Crm::AiBlock
  module_function

  KEY = 'cevico_ia_desligada'.freeze
  HIST_KEY = 'cevico_ia_desligada_hist'.freeze
  HIST_MAX = 20
  OBS_MAX = 280

  REASONS = {
    'pediu' => 'o paciente pediu para não receber mensagens automáticas',
    'equipe' => 'a equipe conduz este paciente só à mão',
    'sensivel' => 'caso sensível (reclamação ou cuidado especial)',
    'outro' => 'outro motivo'
  }.freeze

  def state(contact)
    value = contact&.additional_attributes&.[](KEY)
    value.is_a?(Hash) ? value : nil
  end

  def blocked?(contact)
    state(contact).present?
  end

  def conversation_blocked?(conversation)
    conversation.present? && blocked?(conversation.contact)
  end

  # ids de todos os pacientes com a IA desligada de vez (públicos de campanha,
  # lotes, régua, colheita, discador). Consulta direta, sem cache: quem acabou
  # de desligar não pode entrar no lote que sai no minuto seguinte.
  def blocked_contact_ids(account)
    return [] if account.blank?

    account.contacts.where("(additional_attributes ->> '#{KEY}') IS NOT NULL").pluck(:id)
  end

  # o que a tela da conversa precisa (botão cinza/vermelho + quem/quando/por quê)
  def as_json(contact, can_unblock: false)
    st = state(contact) || {}
    {
      blocked: st.present?,
      by: st['by'], at: st['at'], reason: st['reason'], reason_text: st['reason_text'], obs: st['obs'],
      can_unblock: can_unblock,
      reasons: REASONS,
      history: history(contact).last(5).reverse
    }
  end

  def history(contact)
    Array(contact&.additional_attributes&.[](HIST_KEY))
  end

  def block!(contact, user:, reason: nil, obs: nil, conversation: nil)
    reason = REASONS.key?(reason.to_s) ? reason.to_s : 'outro'
    now = Time.current.iso8601
    value = { 'by' => user&.name, 'by_id' => user&.id, 'at' => now, 'reason' => reason,
              'reason_text' => REASONS[reason], 'obs' => obs.to_s.strip.first(OBS_MAX).presence }.compact
    Cevico::AttributeMerge.merge!(contact) do |attrs|
      attrs.merge(KEY => value, HIST_KEY => push_history(attrs, 'desligou', user, now, reason))
    end
    note_open_conversations!(contact, block_note(value), conversation)
    value
  end

  def unblock!(contact, user:, conversation: nil)
    now = Time.current.iso8601
    Cevico::AttributeMerge.merge!(contact) do |attrs|
      attrs.except(KEY).merge(HIST_KEY => push_history(attrs, 'religou', user, now, nil))
    end
    note_open_conversations!(contact, "✅ IA LIGADA DE NOVO para este paciente por #{user&.name} " \
                                      '(tirou o bloqueio "IA desligada de vez"). Os robôs e atendentes de IA voltam a valer.', conversation)
  end

  # uma linha no log, como a cerca dos parceiros; devolve true
  def skip!(where, contact: nil, conversation: nil)
    Rails.logger.info "[IA desligada de vez] pulou: #{where} · contato #{contact&.id || conversation&.contact_id} · conversa #{conversation&.id}"
    true
  end

  def push_history(attrs, acao, user, at, reason)
    entry = { 'acao' => acao, 'by' => user&.name, 'by_id' => user&.id, 'at' => at, 'reason' => reason }.compact
    (Array(attrs[HIST_KEY]) + [entry]).last(HIST_MAX)
  end

  def block_note(value)
    obs = value['obs'].present? ? " Observação: #{value['obs']}" : ''
    "🛑 IA DESLIGADA DE VEZ para este paciente por #{value['by']} — #{value['reason_text']}.#{obs} " \
      'Nenhum atendente de IA, robô, lembrete ou campanha manda mensagem sozinho, em nenhuma caixa, ' \
      'até alguém da equipe tirar o bloqueio no botão vermelho.'
  end

  # nota em cada conversa ABERTA do paciente (todas as caixas) e na conversa
  # em que a equipe clicou, mesmo se ela já estiver resolvida
  def note_open_conversations!(contact, content, conversation = nil)
    convs = contact.conversations.open.to_a
    convs << conversation if conversation.present? && convs.none? { |c| c.id == conversation.id }
    convs.each do |conv|
      conv.messages.create!(account_id: conv.account_id, inbox_id: conv.inbox_id,
                            message_type: :activity, private: true, content: content)
    end
  end
end
