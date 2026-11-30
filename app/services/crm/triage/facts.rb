# 🧮 TRIAGEM (item 439): os FATOS de cada conversa, lidos em lote.
#
# Uma passada por FATIA de até SLICE conversas, com um punhado de consultas
# fixas (nunca uma por conversa):
#   1. a conversa (carimbos lidos em additional_attributes, sem o histórico do radar)
#   2. o contato (telefone, IA desligada de vez, celular de teste)
#   3. as etiquetas de parada (contato e conversa)
#   4. o card (coluna do card mais recente) e a passagem pela coluna de orçamento
#   5. as mensagens, agregadas por conversa (quem falou por último, a última fala
#      do paciente, se alguma PESSOA digitou, a âncora da leitura do follow-up e a
#      impressão digital do radar)
#   6. quem mandou a última mensagem pública (uma linha por conversa, pela chave)
#   7. (só quem a IA chamou a equipe) a 1ª fala do paciente depois do pedido
# O texto das mensagens NUNCA vem em lote: o trecho é lido só para as linhas devolvidas.
class Crm::Triage::Facts # rubocop:disable Metrics/ClassLength
  SLICE = 2_000

  Fact = Struct.new(
    :id, :display_id, :contact_id, :inbox_id, :open, :last_activity_at, :simulated,
    :watch, :radar, :leitura, :wa_state, :ig_state, :ia_agendou_at, :triagem,
    :phone, :blocked, :test_contact, :labels, :stage_id, :budget_entered,
    :last_public_id, :last_in_id, :last_in_at, :last_out_at, :teve_pessoa, :last_clinic_id, :last_real_out_id,
    :last_kind, :handoff_wrote_at,
    keyword_init: true
  )

  IN = Message.message_types[:incoming]
  OUT = Message.message_types[:outgoing]
  ATTRS = 'messages.additional_attributes'.freeze
  # (chaves fixas do código, só letras e _; sem conexão com o banco ao carregar a classe)
  TEXT_AGENTS_SQL = Crm::ResponderAgentJob::TEXT_AGENT_KEYS.map { |k| "'#{k.to_s.gsub(/[^a-z0-9_]/, '')}'" }.join(', ').freeze
  # mensagem modelo (template_params preenchido)
  TEMPLATE_SQL = "COALESCE(#{ATTRS} ->> 'template_params', '') NOT IN ('', '{}', 'null')".freeze
  # alguma marca de automação (as mesmas do CrmListener#human_outgoing?) ou a marca do radar
  MARKS_SQL = (CrmListener::AUTOMATED_MARKS + [Crm::SchedulingRadar::MESSAGE_MARK]).map do |mark|
    "COALESCE(#{ATTRS} ->> '#{mark}', '') <> ''"
  end.join(' OR ').freeze
  ROUTINE_SQL = "(#{Crm::FollowupClosure::ROUTINE_SQL})".freeze
  # DIGITADA POR UMA PESSOA: pública, enviada, remetente é usuário, não é modelo,
  # não tem marca de robô e não é texto de rotina. A cutucada do robô de follow-up
  # sai em nome de um usuário, mas tem a marca: não conta.
  PERSON_SQL = "(messages.message_type = #{OUT} AND messages.private = false AND messages.sender_type = 'User' " \
               "AND NOT (#{TEMPLATE_SQL}) AND NOT (#{MARKS_SQL}) AND NOT #{ROUTINE_SQL})".freeze
  # a fala REAL da clínica que ancora a leitura do follow-up (Crm::FollowupClosure.last_clinic)
  CLINIC_SQL = "(messages.message_type = #{OUT} AND messages.private = false " \
               "AND #{ATTRS} ->> 'cevico_followup_bot_id' IS NULL AND #{ATTRS} ->> 'cevico_followup_reativacao' IS NULL " \
               "AND #{ATTRS} ->> '#{Crm::SchedulingRadar::MESSAGE_MARK}' IS NULL AND NOT #{ROUTINE_SQL})".freeze
  # a última fala da clínica na impressão digital do radar (Crm::SchedulingRadar.view:
  # IA, pessoa da equipe ou nota interna à mão; com texto)
  REAL_OUT_SQL = "(messages.message_type = #{OUT} AND COALESCE(btrim(messages.content), '') <> '' AND (" \
                 "(messages.private = true AND messages.sender_type = 'User') OR (messages.private = false AND (" \
                 "#{ATTRS} ->> 'cevico_ia_agent' IN (#{TEXT_AGENTS_SQL}) OR " \
                 "(NOT (#{TEMPLATE_SQL}) AND NOT (#{MARKS_SQL}) AND NOT #{ROUTINE_SQL})))))".freeze
  # quem mandou a última mensagem pública (a mesma ordem do Crm::SchedulingWatch.author)
  KIND_SQL = <<~SQL.squish.freeze
    CASE
      WHEN messages.message_type = #{IN} THEN 'paciente'
      WHEN #{ATTRS} ->> 'cevico_ia_agent' IN (#{TEXT_AGENTS_SQL}) THEN 'ia'
      WHEN #{TEMPLATE_SQL} OR #{MARKS_SQL} THEN 'auto'
      WHEN #{ROUTINE_SQL} THEN 'rotina'
      WHEN messages.sender_type = 'User' THEN 'equipe'
      ELSE 'auto'
    END
  SQL

  def self.object_sql(key, drop = [])
    value = "conversations.additional_attributes -> '#{key}'"
    return value if drop.empty?

    "CASE WHEN jsonb_typeof(#{value}) = 'object' THEN (#{value}) #{drop.map { |d| "- '#{d}'::text" }.join(' ')} END"
  end

  CONVERSATION_COLUMNS = [
    'conversations.id', 'conversations.display_id', 'conversations.contact_id', 'conversations.inbox_id',
    'conversations.status', 'conversations.last_activity_at',
    "conversations.additional_attributes ->> 'cevico_simulado'",
    object_sql(Crm::SchedulingWatch::KEY),
    object_sql(Crm::SchedulingRadar::KEY, %w[historico leitura retomadas]),
    object_sql(Crm::FollowupClosure::ATTR),
    object_sql(Crm::ResponderAgentJob::STATE_KEY),
    object_sql('cevico_atendente_ia'),
    "conversations.additional_attributes -> '#{Crm::AttendanceUsage::STAMP}' ->> 'agendou_at'",
    object_sql('cevico_triagem')
  ].map { |sql| Arel.sql(sql) }.freeze

  def initialize(account:, ai_config:, budget_stage_id:)
    @account = account
    @ai_config = ai_config || {}
    @budget_stage_id = budget_stage_id
  end

  # fatos das conversas de um escopo (ActiveRecord::Relation de Conversation)
  def load(scope)
    scope.pluck(*CONVERSATION_COLUMNS).each_slice(SLICE).flat_map { |slice| load_slice(slice.map { |row| base_fact(row) }) }
  end

  private

  def base_fact(row)
    id, display_id, contact_id, inbox_id, status, last_activity_at, simulated, watch, radar, leitura, wa, ig, agendou_at, triagem = row
    Fact.new(id: id, display_id: display_id, contact_id: contact_id, inbox_id: inbox_id, open: [0, 'open'].include?(status),
             last_activity_at: last_activity_at, simulated: simulated.to_s == 'true', watch: hashify(watch), radar: hashify(radar),
             leitura: hashify(leitura), wa_state: hashify(wa), ig_state: hashify(ig), ia_agendou_at: parse_time(agendou_at),
             triagem: hashify(triagem), labels: [], teve_pessoa: false, budget_entered: false)
  end

  def load_slice(facts)
    ids = facts.map(&:id)
    contact_ids = facts.filter_map(&:contact_id).uniq
    contacts = contact_rows(contact_ids)
    labels = label_rows(ids, contact_ids)
    cards = card_rows(contact_ids)
    budget = budget_contact_ids(contact_ids)
    messages = message_rows(ids)
    kinds = kind_rows(messages.values.filter_map { |m| m[:last_public_id] })
    facts.each { |fact| fill(fact, contacts, labels, cards, budget, messages, kinds) }
    fill_handoff_wrote_at(facts)
    facts
  end

  def fill(fact, contacts, labels, cards, budget, messages, kinds) # rubocop:disable Metrics/ParameterLists, Metrics/AbcSize
    phone, blocked, test = contacts[fact.contact_id]
    fact.phone = phone
    fact.blocked = blocked == true
    fact.test_contact = test == true
    fact.labels = (labels[[:contact, fact.contact_id]] + labels[[:conversation, fact.id]]).uniq
    fact.stage_id = cards[fact.contact_id]
    fact.budget_entered = budget.include?(fact.contact_id)
    msg = messages[fact.id] || {}
    msg.each { |key, value| fact[key] = value }
    fact.teve_pessoa = msg[:teve_pessoa] == true
    fact.last_kind = kinds[fact.last_public_id]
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

    # ids inteiros direto no texto: o SQL tem "?" de expressão regular e não passa pelo sanitize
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

  # coluna do card mais recente de cada contato (regra da casa: Crm::StageEngine.stage_id_for)
  def card_rows(contact_ids)
    return {} if contact_ids.empty?

    Crm::Contact.where(contact_id: contact_ids).order(:updated_at).pluck(:contact_id, :stage_id).to_h
  end

  # contatos que já ENTRARAM na coluna de orçamento (histórico do card)
  def budget_contact_ids(contact_ids)
    return Set.new if contact_ids.empty? || @budget_stage_id.nil?

    Crm::StageLog.joins('INNER JOIN crm_contacts ON crm_contacts.id = crm_contact_stage_logs.crm_contact_id')
                 .where(stage_id: @budget_stage_id, event_type: 'entered')
                 .where(crm_contacts: { contact_id: contact_ids }).distinct.pluck('crm_contacts.contact_id').to_set
  end

  # agregado das mensagens por conversa (uma consulta por fatia)
  def message_rows(ids) # rubocop:disable Metrics/MethodLength
    return {} if ids.empty?

    # ids inteiros direto no texto: ROUTINE_SQL tem "?" de expressão regular (o sanitize trocaria)
    sql = <<~SQL.squish
      SELECT messages.conversation_id,
        MAX(messages.id) FILTER (WHERE messages.private = false) AS last_public_id,
        MAX(messages.id) FILTER (WHERE messages.private = false AND messages.message_type = #{IN}) AS last_in_id,
        MAX(messages.created_at) FILTER (WHERE messages.private = false AND messages.message_type = #{IN}) AS last_in_at,
        MAX(messages.created_at) FILTER (WHERE messages.private = false AND messages.message_type = #{OUT}) AS last_out_at,
        COALESCE(BOOL_OR(#{PERSON_SQL}), false) AS teve_pessoa,
        MAX(messages.id) FILTER (WHERE #{CLINIC_SQL}) AS last_clinic_id,
        MAX(messages.id) FILTER (WHERE #{REAL_OUT_SQL}) AS last_real_out_id
      FROM messages
      WHERE messages.conversation_id IN (#{id_list(ids)}) AND messages.message_type IN (#{IN}, #{OUT})
      GROUP BY messages.conversation_id
    SQL
    result = ActiveRecord::Base.connection.select_all(sql)
    result.cast_values.to_h do |cid, last_public_id, last_in_id, last_in_at, last_out_at, person, clinic_id, real_out_id|
      [cid.to_i, { last_public_id: last_public_id&.to_i, last_in_id: last_in_id&.to_i, last_in_at: to_time(last_in_at),
                   last_out_at: to_time(last_out_at), teve_pessoa: [true, 't', 'true'].include?(person),
                   last_clinic_id: clinic_id&.to_i, last_real_out_id: real_out_id&.to_i }]
    end
  end

  # { message_id => 'paciente'|'ia'|'equipe'|'rotina'|'auto' } da última mensagem pública
  def kind_rows(message_ids)
    return {} if message_ids.empty?

    Message.unscope(:order).where(id: message_ids).pluck(:id, Arel.sql(KIND_SQL)).to_h
  end

  # 🔁 a pausa "IA chamou a equipe" vence N min depois da 1ª fala do paciente
  # DEPOIS do pedido (Crm::ResponderPause#patient_wrote_after). Só para essas
  # conversas, numa consulta só.
  def fill_handoff_wrote_at(facts) # rubocop:disable Metrics/AbcSize
    wanted = facts.select do |f|
      st = f.wa_state
      st['paused'] && st['reason'] == Crm::ResponderPause::HANDOFF && !st['urgente'] && !st['sem_prazo'] &&
        parse_time(st['at']) && f.last_in_id.to_i.positive?
    end
    return if wanted.empty?

    values = wanted.map do |f|
      ActiveRecord::Base.sanitize_sql_array(['(?::bigint, ?::bigint, ?::timestamp)', f.id, f.wa_state['msg'].to_i, parse_time(f.wa_state['at']).utc])
    end
    sql = <<~SQL.squish
      SELECT messages.conversation_id, MIN(messages.created_at)
      FROM messages INNER JOIN (VALUES #{values.join(', ')}) AS v(cid, mid, at) ON messages.conversation_id = v.cid
      WHERE messages.message_type = #{IN} AND messages.private = false
        AND ((v.mid > 0 AND messages.id > v.mid) OR (v.mid = 0 AND messages.created_at > v.at))
      GROUP BY messages.conversation_id
    SQL
    found = ActiveRecord::Base.connection.select_all(sql).cast_values.to_h { |cid, at| [cid.to_i, to_time(at)] }
    wanted.each { |f| f.handoff_wrote_at = found[f.id] }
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

  def parse_time(value)
    return nil if value.blank?
    return value.in_time_zone if value.respond_to?(:in_time_zone) && !value.is_a?(String)

    Time.zone.parse(value.to_s)
  rescue ArgumentError, TypeError
    nil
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
