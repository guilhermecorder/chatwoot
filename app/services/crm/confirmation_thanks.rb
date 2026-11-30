# 💙 RESPOSTA AUTOMÁTICA AO "SIM" DO LEMBRETE (item 435, 30/11/2026). Pedido
# do Guilherme: "a pessoa recebe a mensagem de confirmação… seria legal que
# ela recebesse e já tivesse uma microautomaçãozinha falando, ah, beleza,
# maravilha… será uma honra para nós te ajudar… finalizando, só para não
# deixar a pessoa no ar". Antes, alguém da equipe digitava à mão
# ("Agradecemos a confirmação, até breve.").
#
# Texto FIXO (sem IA), com o primeiro nome, o dia e a hora da consulta. Sai
# logo depois da nota "✅ Paciente CONFIRMOU…" (CrmListener#record_confirmation).
#
# NÃO sai quando:
#   · o "sim" veio junto com outra coisa (pergunta, pedido): aí quem responde é
#     o Atendente IA ou a equipe, como antes — o agradecimento não pode tapar
#     a pergunta;
#   · conversa de parceiro / Oftalmofácil (regra de ouro: só a caixa deles fala);
#   · paciente com a IA desligada DE VEZ (item 428 cala lembretes e confirmações);
#   · janela de 24 h do WhatsApp fechada;
#   · desligado em ai_config['confirmacao_resposta']['enabled'] = false.
#
# A mensagem leva a marca `cevico_auto` (não pausa o Atendente IA, não conta
# como "humano assumiu") e o Atendente IA a reconhece como "já respondido"
# (Crm::ResponderAgentJob.already_replied?) — o "SIM" não ganha duas respostas.
# Leva também `cevico_encerrou`: o robô de follow-up entende como despedida.
module Crm::ConfirmationThanks
  MARK = 'confirmacao_lembrete'.freeze
  TZ = 'America/Sao_Paulo'.freeze
  # "sim", "confirmo", "sim, obrigada!", "ok, estarei lá 👍" — curto e sem pergunta
  MAX_LENGTH = 40
  WEEKDAYS = %w[domingo segunda-feira terça-feira quarta-feira quinta-feira sexta-feira sábado].freeze

  module_function

  # devolve a mensagem criada (ou nil quando não cabia responder)
  def deliver(message:, contact:, task:, other_times: [])
    conversation = message.conversation
    return unless send?(message, conversation)

    conversation.messages.create!(
      account_id: conversation.account_id,
      inbox_id: conversation.inbox_id,
      message_type: :outgoing,
      content: text(contact: contact, task: task, other_times: other_times),
      # cevico_encerrou: é despedida — o robô de follow-up não cutuca depois (Crm::FollowupClosure)
      additional_attributes: { 'cevico_auto' => MARK, 'cevico_encerrou' => true }
    )
  rescue StandardError => e
    Rails.logger.error "[ConfirmationThanks] #{e.class}: #{e.message}"
    nil
  end

  def send?(message, conversation)
    return false if conversation.blank?
    return false unless enabled?(conversation.account_id)
    return false unless plain_confirmation?(message.content)
    return false if Crm::PartnerGuard.partner_conversation?(conversation)
    return false if Crm::AiBlock.conversation_blocked?(conversation)

    conversation.can_reply?
  end

  def enabled?(account_id)
    cfg = CrmSetting.find_by(account_id: account_id)&.ai_config || {}
    (cfg['confirmacao_resposta'] || {})['enabled'] != false
  end

  def plain_confirmation?(raw)
    text = raw.to_s.strip
    text.present? && text.length <= MAX_LENGTH && text.exclude?('?')
  end

  def text(contact:, task:, other_times: [])
    day = task.due_at.in_time_zone(TZ)
    name = first_name(contact)
    times = ([hour(day)] + Array(other_times).map { |t| hour_from_string(t) }).compact.uniq
    when_txt = "#{WEEKDAYS[day.wday]}, #{day.strftime('%d/%m')}, #{times.map { |t| "às #{t}" }.join(' e ')}"
    which = times.size > 1 ? 'Suas consultas estão confirmadas' : 'Sua consulta está confirmada'

    [
      name ? "Maravilha, #{name}! 🙌" : 'Maravilha! 🙌',
      "#{which} para #{when_txt}.",
      'Será uma honra para nós cuidar de você. Se surgir qualquer dúvida até lá, é só chamar aqui.',
      'Até breve! 💙'
    ].join("\n\n")
  end

  def first_name(contact)
    raw = contact&.name.to_s.strip.split(/\s+/).first.to_s
    return nil if raw.blank? || raw.match?(/\d/) || raw.length < 2

    raw[0].upcase + raw[1..].downcase
  end

  def hour(time)
    time.min.zero? ? time.strftime('%Hh') : time.strftime('%Hh%M')
  end

  # "09:30" → "09h30"; "14:00" → "14h"
  def hour_from_string(value)
    h, m = value.to_s.split(':')
    return nil if h.blank?

    m.to_i.zero? ? "#{h}h" : "#{h}h#{m}"
  end
end
