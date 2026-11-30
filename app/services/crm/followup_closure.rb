# 🧠 FOLLOW-UP INTELIGENTE (13/10): o "em que pé a conversa parou" guardado na
# conversa (additional_attributes.cevico_conversa_leitura), compartilhado por
# todos os robôs:
#   { key, situacao, motivo, fonte, at, reativar_em, reativacao, reativacao_at }
#
# key = id da última fala REAL da clínica (cutucada do robô não conta). Quando
# a equipe/IA fala de novo, a key muda e a conversa é lida outra vez; quando o
# paciente fala, a âncora do silêncio muda e nada é cutucado até a clínica
# responder — aí a key também já é outra.
#
# Atalho sem custo: o Atendente de IA (WhatsApp e Instagram) carimba
# cevico_encerrou na fala de despedida (etapa encerramento / pausar). O robô
# respeita o carimbo mesmo que a leitura diga "aberta".
module Crm::FollowupClosure
  module_function

  ATTR = 'cevico_conversa_leitura'.freeze
  CLOSED = %w[encerrada adiada recusou].freeze
  # recusa clara → etiqueta da convenção da base (perda_* = nenhuma automação
  # ativa reativa: campanhas, régua, NPS, Colheitadeira, ligação, follow-up)
  REFUSAL_LABEL = 'perda_sem_interesse'.freeze

  # 📌 item 434 (30/11): MENSAGEM DE ROTINA = texto padrão da equipe que não é
  # atendimento (não pergunta, não oferece, não responde nada do caso). Em
  # produção a recepção manda a quase todo contato "Vou te pedir a gentileza de
  # salvar meu número, pra me encontrar com mais facilidade…". Antes ela contava
  # como "a clínica falou de novo": a leitura guardada perdia a validade e a
  # chamada de volta de quem adiou virava `conversa_mudou` (86 casos provados em
  # 30/11). Agora não conta como fala da clínica: nem para a leitura, nem para a
  # reativação, nem como "a equipe assumiu" no vigia e no radar do agendamento.
  # Para acrescentar outra frase de rotina: uma linha aqui (sem acento, minúsculo).
  ROUTINE_PATTERNS = [
    'salvar (o )?(meu|nosso|esse|este) (numero|contato)'
  ].freeze
  ROUTINE_RE = Regexp.union(ROUTINE_PATTERNS.map { |pattern| Regexp.new(pattern) })
  # a mesma lista para o banco (texto sem acento e minúsculo, sem depender de extensão)
  ROUTINE_SQL = ROUTINE_PATTERNS.map do |pattern|
    "translate(lower(COALESCE(messages.content, '')), 'áàâãéêíóôõúçÁÀÂÃÉÊÍÓÔÕÚÇ', 'aaaaeeioooucaaaaeeiooouc') ~ '#{pattern}'"
  end.join(' OR ').freeze

  def routine?(text)
    plain = text.to_s.unicode_normalize(:nfd).gsub(/\p{Mn}/, '').downcase
    plain.match?(ROUTINE_RE)
  end

  # [id, carimbo_encerrou] da última fala real da clínica (nil se não houver).
  # Não contam: cutucada de robô, reativação de quem adiou, mensagem modelo do
  # radar do agendamento (item 434) e mensagem de rotina da equipe.
  def last_clinic(conversation)
    conversation.messages
                .where(message_type: :outgoing, private: false)
                .where("messages.additional_attributes ->> 'cevico_followup_bot_id' IS NULL")
                .where("messages.additional_attributes ->> 'cevico_followup_reativacao' IS NULL")
                .where("messages.additional_attributes ->> 'cevico_radar_agendamento' IS NULL")
                .where.not(ROUTINE_SQL)
                .reorder(id: :desc)
                .pick(:id, Arel.sql("messages.additional_attributes ->> 'cevico_encerrou'"))
  end

  def stored(conversation)
    conversation.additional_attributes&.dig(ATTR) || {}
  end

  # leitura que vale para o silêncio ATUAL (mesma key), ou nil
  def current(conversation, clinic_id)
    data = stored(conversation)
    data.presence && data['key'].to_i == clinic_id.to_i ? data : nil
  end

  def save!(conversation, data)
    Cevico::AttributeMerge.merge!(conversation) do |attrs|
      attrs.merge(ATTR => (attrs[ATTR] || {}).merge(data.stringify_keys))
    end
  end

  # 📌 item 434: LEITURA NOVA substitui a antiga INTEIRA. Antes a leitura nova
  # era somada à antiga e o carimbo `reativacao` de um adiamento passado ficava
  # lá: quem adiava de novo nunca mais era chamado de volta (a busca da
  # reativação só pega quem não tem carimbo).
  def record!(conversation, data)
    Cevico::AttributeMerge.merge!(conversation) { |attrs| attrs.merge(ATTR => data.stringify_keys.compact) }
  end

  # ── etiquetas ───────────────────────────────────────────────────────────
  # "me chama mais pra frente": é adiamento, não perda. Nenhuma cutucada sai
  # (continua valendo como etiqueta de parada dos robôs), mas a chamada de volta
  # combinada (reativação de quem adiou) e o radar do agendamento não são
  # barrados por ela. Item 434.
  LATER_LABEL = 'perda_momento_futuro'.freeze

  # recusa: etiqueta no CONTATO (vale para todas as conversas) + nota visível à equipe
  def apply_refusal!(conversation, motivo)
    contact = conversation.contact
    return if contact.nil? || contact.label_list.include?(REFUSAL_LABEL)

    conversation.account.labels.find_or_create_by!(title: REFUSAL_LABEL) do |label|
      label.description = 'Paciente recusou (leitura do follow-up) — nenhuma automação ativa reativa'
      label.color = '#B91C1C'
      label.show_on_sidebar = false
    end
    contact.add_labels([REFUSAL_LABEL])
    conversation.messages.create!(
      account_id: conversation.account_id, inbox_id: conversation.inbox_id, message_type: :activity, private: true,
      content: "🧠 Leitura do follow-up: paciente recusou (#{motivo.to_s.truncate(100)}). Etiqueta #{REFUSAL_LABEL} " \
               'aplicada — robôs, campanhas e réguas não mandam mais nada. Foi engano? Remova a etiqueta.'
    )
  rescue StandardError => e
    Rails.logger.warn("[CEVICO followup] recusa sem etiqueta (conversa #{conversation.id}): #{e.message}")
  end
end
