# 🧮 TRIAGEM DA LIFE: os FATOS de cada conversa, lidos em lote (nunca uma consulta por conversa).
# Por fatia de até SLICE conversas:
#   1. a conversa (carimbos lidos de additional_attributes)
#   2. o contato (telefone, IA desligada de vez, celular de teste)
#   3. as etiquetas de parada (contato e conversa)
#   4. o cartão (coluna mais recente) e se já passou por "Orçamento Enviado"
#   5. as mensagens, agregadas (quem falou por último, se alguma PESSOA escreveu, a última fala de gente)
#   6. quem mandou a última mensagem pública
#   7. os pedidos de gente da IA (nota "pediu ATENDIMENTO HUMANO") que nenhuma pessoa respondeu ainda
#   8. (só quando o cliente falou por último, depois de a LIFE já ter falado) o texto dessa última fala e o da última
#      fala da LIFE, para saber se é só cortesia (Crm::LifeTriage::Courtesy); com anexo nunca é
# "Pessoa" = a mesma régua da Equipe no horário comercial (Crm::TeamResponse::HUMAN_SQL): enviada por um usuário sem
# carimbo de automação, ou escrita no celular (eco do app do WhatsApp).
# O texto das mensagens nunca vem em lote: o trecho é lido só para as linhas que vão para a tela.
class Crm::LifeTriage::Facts # rubocop:disable Metrics/ClassLength
  SLICE = 2_000

  Fact = Struct.new(
    :id, :display_id, :contact_id, :inbox_id, :open, :last_activity_at, :simulated, :leitura, :wa_state, :ig_state,
    :triagem, :sugestao, :phone, :blocked, :test_contact, :labels, :stage_id, :quote_entered,
    :last_public_id, :last_in_id, :last_in_at, :last_out_at, :last_out_id, :teve_pessoa, :last_human_at, :last_clinic_id, :last_kind,
    :request_at, :requests, :courtesy,
    keyword_init: true
  )

  IN = Message.message_types[:incoming]
  OUT = Message.message_types[:outgoing]
  ATTRS = 'messages.additional_attributes'.freeze
  HUMAN_SQL = Crm::TeamResponse::HUMAN_SQL
  TEXT_AGENTS_SQL = Crm::ResponderAgentJob::TEXT_AGENT_KEYS.map { |k| "'#{k.to_s.gsub(/[^a-z0-9_]/, '')}'" }.join(', ').freeze
  PUBLIC_OUT_SQL = "(messages.message_type = #{OUT} AND messages.private = false)".freeze
  PERSON_SQL = "(#{PUBLIC_OUT_SQL} AND #{HUMAN_SQL})".freeze
  # a fala real da empresa que ancora a leitura do follow-up (Crm::FollowupClosure.last_clinic)
  CLINIC_SQL = "(#{PUBLIC_OUT_SQL} AND #{ATTRS} ->> 'cevico_followup_bot_id' IS NULL " \
               "AND #{ATTRS} ->> 'cevico_followup_reativacao' IS NULL)".freeze
  KIND_SQL = <<~SQL.squish.freeze
    CASE
      WHEN messages.message_type = #{IN} THEN 'cliente'
      WHEN #{ATTRS} ->> 'cevico_ia_agent' IN (#{TEXT_AGENTS_SQL}) THEN 'ia'
      WHEN #{HUMAN_SQL} THEN 'equipe'
      ELSE 'auto'
    END
  SQL

  def self.object_sql(key)
    "conversations.additional_attributes -> '#{key}'"
  end

  CONVERSATION_COLUMNS = [
    'conversations.id', 'conversations.display_id', 'conversations.contact_id', 'conversations.inbox_id',
    'conversations.status', 'conversations.last_activity_at',
    "conversations.additional_attributes ->> 'cevico_simulado'",
    object_sql(Crm::FollowupClosure::ATTR),
    object_sql(Crm::ResponderAgentJob::STATE_KEY),
    object_sql('cevico_atendente_ia'),
    object_sql(Crm::LifeTriage::STAMP),
    "conversations.additional_attributes ->> 'cevico_sugestao_resposta'"
  ].map { |sql| Arel.sql(sql) }.freeze

  def initialize(account:, context:)
    @account = account
    @ctx = context
  end

  # fatos das conversas de um escopo (ActiveRecord::Relation de Conversation)
  def load(scope)
    scope.pluck(*CONVERSATION_COLUMNS).each_slice(SLICE).flat_map { |slice| load_slice(slice.map { |row| base_fact(row) }) }
  end

  private

  def base_fact(row)
    id, display_id, contact_id, inbox_id, status, last_activity_at, simulated, leitura, wa, ig, triagem, sugestao = row
    Fact.new(id: id, display_id: display_id, contact_id: contact_id, inbox_id: inbox_id, open: [0, 'open'].include?(status),
             last_activity_at: last_activity_at, simulated: simulated.to_s == 'true', leitura: hashify(leitura),
             wa_state: hashify(wa), ig_state: hashify(ig), triagem: hashify(triagem), sugestao: sugestao.to_s.presence,
             labels: [], teve_pessoa: false, quote_entered: false, requests: 0, courtesy: false)
  end

  def load_slice(facts)
    ids = facts.map(&:id)
    contact_ids = facts.filter_map(&:contact_id).uniq
    contacts = contact_rows(contact_ids)
    labels = label_rows(ids, contact_ids)
    cards = card_rows(contact_ids)
    quoted = quote_contact_ids(contact_ids)
    messages = message_rows(ids)
    kinds = kind_rows(messages.values.filter_map { |m| m[:last_public_id] })
    requests = request_rows(ids)
    facts.each do |fact|
      fill(fact, contacts, labels, cards, quoted, messages, kinds)
      fill_request(fact, requests[fact.id])
    end
    fill_courtesy(facts)
    facts
  end

  def fill(fact, contacts, labels, cards, quoted, messages, kinds) # rubocop:disable Metrics/ParameterLists, Metrics/AbcSize
    phone, blocked, test = contacts[fact.contact_id]
    fact.phone = phone
    fact.blocked = blocked == true
    fact.test_contact = test == true
    fact.labels = (labels[[:contact, fact.contact_id]] + labels[[:conversation, fact.id]]).uniq
    fact.stage_id = cards[fact.contact_id]
    fact.quote_entered = quoted.include?(fact.contact_id)
    (messages[fact.id] || {}).each { |key, value| fact[key] = value }
    fact.teve_pessoa = fact.teve_pessoa == true
    fact.last_kind = kinds[fact.last_public_id]
  end

  # pedido de gente em aberto: feito DEPOIS da última fala de uma pessoa (ou nunca respondido por gente)
  def fill_request(fact, times)
    open = Array(times).select { |at| fact.last_human_at.nil? || at > fact.last_human_at }
    fact.request_at = open.min
    fact.requests = open.size
  end

  # a última fala é do cliente, a LIFE já tinha falado antes e a mensagem é só texto de cortesia (ou só emoji)
  def fill_courtesy(facts) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    candidates = facts.select { |f| f.last_kind == 'cliente' && f.last_out_at.present? && f.last_public_id }
    return if candidates.empty?

    ids = candidates.map(&:last_public_id)
    texts = Message.unscope(:order).where(id: ids + candidates.filter_map(&:last_out_id)).pluck(:id, :content).to_h
    with_media = Attachment.where(message_id: ids).distinct.pluck(:message_id).to_set
    candidates.each do |fact|
      asked = texts[fact.last_out_id].to_s.include?('?')
      fact.courtesy = with_media.exclude?(fact.last_public_id) &&
                      Crm::LifeTriage::Courtesy.courtesy?(texts[fact.last_public_id], after_question: asked)
    end
  end

  # { contact_id => [telefone, IA desligada de vez?, celular de teste?] }
  def contact_rows(contact_ids)
    return {} if contact_ids.empty?

    Contact.where(id: contact_ids).pluck(
      :id, :phone_number,
      Arel.sql("(contacts.additional_attributes -> '#{Crm::AiBlock::KEY}') IS NOT NULL"),
      Arel.sql("COALESCE(contacts.additional_attributes ->> '#{Crm::Journey::TestContact::KEY}', '') <> ''")
    ).to_h { |id, phone, blocked, test| [id, [phone, blocked, test]] }
  end

  # etiquetas que interessam à triagem (nao_perturbe e perda_*), do contato e da conversa
  def label_rows(ids, contact_ids)
    out = Hash.new { |h, k| h[k] = [] }
    return out if ids.empty?

    sql = <<~SQL.squish
      SELECT taggings.taggable_type, taggings.taggable_id, lower(tags.name)
      FROM taggings INNER JOIN tags ON tags.id = taggings.tag_id
      WHERE taggings.context = 'labels'
        AND ((taggings.taggable_type = 'Contact' AND taggings.taggable_id IN (#{id_list(contact_ids)}))
          OR (taggings.taggable_type = 'Conversation' AND taggings.taggable_id IN (#{id_list(ids)})))
        AND (lower(tags.name) = 'nao_perturbe' OR lower(tags.name) LIKE 'perda\\_%')
    SQL
    ActiveRecord::Base.connection.select_rows(sql).each do |type, id, name|
      out[[type == 'Contact' ? :contact : :conversation, id.to_i]] << name
    end
    out
  end

  # coluna do cartão mais recente de cada contato
  def card_rows(contact_ids)
    return {} if contact_ids.empty?

    Crm::Contact.where(contact_id: contact_ids).order(:updated_at).pluck(:contact_id, :stage_id).to_h
  end

  # contatos que já ENTRARAM em "Orçamento Enviado" (histórico do cartão)
  def quote_contact_ids(contact_ids)
    return Set.new if contact_ids.empty? || @ctx.quote_stage_ids.empty?

    Crm::StageLog.joins('INNER JOIN crm_contacts ON crm_contacts.id = crm_contact_stage_logs.crm_contact_id')
                 .where(stage_id: @ctx.quote_stage_ids, event_type: 'entered')
                 .where(crm_contacts: { contact_id: contact_ids }).distinct.pluck('crm_contacts.contact_id').to_set
  end

  # agregado das mensagens por conversa (uma consulta por fatia)
  def message_rows(ids)
    return {} if ids.empty?

    sql = <<~SQL.squish
      SELECT messages.conversation_id,
        MAX(messages.id) FILTER (WHERE messages.private = false) AS last_public_id,
        MAX(messages.id) FILTER (WHERE messages.private = false AND messages.message_type = #{IN}) AS last_in_id,
        MAX(messages.created_at) FILTER (WHERE messages.private = false AND messages.message_type = #{IN}) AS last_in_at,
        MAX(messages.created_at) FILTER (WHERE #{PUBLIC_OUT_SQL}) AS last_out_at,
        MAX(messages.id) FILTER (WHERE #{PUBLIC_OUT_SQL}) AS last_out_id,
        COALESCE(BOOL_OR(#{PERSON_SQL}), false) AS teve_pessoa,
        MAX(messages.created_at) FILTER (WHERE #{PERSON_SQL}) AS last_human_at,
        MAX(messages.id) FILTER (WHERE #{CLINIC_SQL}) AS last_clinic_id
      FROM messages
      WHERE messages.conversation_id IN (#{id_list(ids)}) AND messages.message_type IN (#{IN}, #{OUT})
      GROUP BY messages.conversation_id
    SQL
    ActiveRecord::Base.connection.select_all(sql).cast_values.to_h { |row| [row.first.to_i, message_fact(row)] }
  end

  def message_fact(row)
    _cid, last_public_id, last_in_id, last_in_at, last_out_at, last_out_id, person, human_at, clinic_id = row
    { last_public_id: last_public_id&.to_i, last_in_id: last_in_id&.to_i, last_in_at: to_time(last_in_at),
      last_out_at: to_time(last_out_at), last_out_id: last_out_id&.to_i, teve_pessoa: [true, 't', 'true'].include?(person),
      last_human_at: to_time(human_at), last_clinic_id: clinic_id&.to_i }
  end

  # { message_id => 'cliente'|'ia'|'equipe'|'auto' } da última mensagem pública
  def kind_rows(message_ids)
    return {} if message_ids.empty?

    Message.unscope(:order).where(id: message_ids).pluck(:id, Arel.sql(KIND_SQL)).to_h
  end

  # { conversation_id => [quando a IA pediu gente, …] }
  def request_rows(ids)
    out = Hash.new { |h, k| h[k] = [] }
    return out if ids.empty?

    Message.unscope(:order).where(account_id: @account.id, conversation_id: ids, message_type: :activity)
           .where('content ILIKE ?', Crm::TeamResponse::HUMAN_REQUEST)
           .pluck(:conversation_id, :created_at).each { |cid, at| out[cid] << at }
    out
  end

  def id_list(ids)
    list = Array(ids).map(&:to_i).select(&:positive?)
    list.empty? ? '0' : list.join(', ')
  end

  def hashify(value)
    value = JSON.parse(value) if value.is_a?(String)
    value.is_a?(Hash) ? value : {}
  rescue JSON::ParserError
    {}
  end

  # valor de timestamp vindo do banco (sem fuso = UTC)
  def to_time(value)
    return nil if value.nil?
    return value.in_time_zone if value.respond_to?(:in_time_zone) && !value.is_a?(String)

    ActiveSupport::TimeZone['UTC'].parse(value.to_s)&.in_time_zone
  rescue ArgumentError
    nil
  end
end
