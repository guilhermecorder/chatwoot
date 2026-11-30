# 🔎 item 433: ajudantes dos testes do vigia do agendamento
module CrmSchedulingWatchHelpers
  SLOT_OFFER = 'Tenho segunda 30/11 às 08:00 ou terça 01/12 às 09:30 na Paulista. Qual prefere?'.freeze

  # watch_talk(conversation, [[:paciente, 'oi', 120], [:ia, 'olá', 119]]) → minutos atrás.
  # Quem: :paciente, :ia (balão do Atendente de Agendamento), :equipe (pessoa),
  # :lembrete (mensagem modelo automática), :nota_agendou, :nota_humano.
  def watch_talk(conversation, lines, user: nil)
    last = lines.map do |from, text, minutes_ago|
      attrs = watch_message_attrs(from, user)
      create(:message, account: conversation.account, inbox: conversation.inbox, conversation: conversation,
                       content: text, created_at: minutes_ago.minutes.ago, **attrs)
    end.last
    newest = lines.map(&:last).min
    # rubocop:disable Rails/SkipsModelValidations
    conversation.update_columns(last_activity_at: newest.minutes.ago, status: Conversation.statuses[:open])
    # rubocop:enable Rails/SkipsModelValidations
    last
  end

  def watch_message_attrs(from, user)
    case from
    when :paciente then { message_type: :incoming }
    when :ia then { message_type: :outgoing, sender: nil, additional_attributes: { 'cevico_ia_agent' => 'atendente_agendamento' } }
    when :equipe then { message_type: :outgoing, sender: user }
    when :lembrete then { message_type: :outgoing, sender: nil, additional_attributes: { 'cevico_auto' => 'Lembrete' } }
    when :nota_agendou, :nota_humano then { message_type: :activity, private: true, sender: nil }
    end
  end

  def watch_stamp(conversation)
    Crm::SchedulingWatch.stamp(conversation.reload)
  end
end

RSpec.configure { |config| config.include CrmSchedulingWatchHelpers }
