# 📊 ITEM 459 (03/12): PESQUISA DE SATISFAÇÃO enviada À MÃO (tela no menu
# Atendimento, logo abaixo de Indicações cirúrgicas). Pedido dele: "um ambiente
# em que ela vai lá, aperta o botão envio de NPS, o próprio sistema já puxa as
# informações, ela só dá o OK, e a pessoa recebe a mensagem e o agente de IA já
# está pronto… bem simplificada".
#
# QUEM APARECE: cirurgia realizada na Agenda/hub (presença marcada ou concluída)
# no período + quem entrou nas colunas de pós-operatório do funil da clínica
# (Cirurgia Realizada, Pós Operatório, 2º Olho, Consulta Pós Op) — a equipe às
# vezes pula a coluna Realizada (item 401). O dia certo vem das regras do envio
# automático (Crm::NpsSurvey: LASIK/SMILE 1 dia, PRK 29, catarata 15…): antes
# dele a linha aparece como "ainda cedo", mas o botão funciona.
#
# O ENVIO grava no contato a MESMA marca do envio automático (cevico_nps_survey):
# com ela, a nota do botão é lida sem IA (etiqueta, nota interna, tarefa para
# 1–6) e, por 10 dias, a conversa fica com o Atendente de Pós-operatório
# (CrmListener#responder_owner_for). As cercas do automático valem aqui:
# 1 pesquisa por cirurgia, intervalo mínimo entre pesquisas (segundo olho),
# parceiro (Oftalmofácil), nao_perturbe e IA desligada de vez (item 428).
#
# A mensagem sai pelo número em que o paciente já conversa (como o item 410);
# se o modelo não estiver aprovado nesse número, a tela avisa e NÃO desvia.
class Crm::NpsManual # rubocop:disable Metrics/ClassLength
  TZ = Crm::NpsSurvey::TZ
  MARK = Crm::NpsSurvey::MARK_KEY
  # o modelo aprovado na Meta (caixa "Antigo NPS"); o card do NPS pode apontar outro
  DEFAULT_TEMPLATE = 'nps_pesquisa_de_satisfacao'.freeze
  LIMIT = 400
  # colunas de quem já operou, pelo NOME (o id muda entre contas e no ambiente local)
  STAGE_PATTERN = /cirurgia realizada|pos[\s-]*op|\b2.{0,3}olho/
  PARTNER_TEXT = 'Paciente do Oftalmofácil: fica fora da pesquisa de satisfação.'.freeze

  attr_reader :account, :user

  def initialize(account:, user: nil)
    @account = account
    @user = user
    @cfg = Crm::NpsSurvey.config(account)
  end

  def template_name
    @cfg.dig('template_params', 'name').presence || DEFAULT_TEMPLATE
  end

  # ── a lista da tela ────────────────────────────────────────────────────
  def rows(since, until_at)
    items = surgery_items(since, until_at) + column_items(since, until_at)
    refused = Crm::SendTemplateService.refused(items.filter_map { |i| mark_of(i[:contact])['message_id'] })
    # Oftalmofácil fica FORA da pesquisa (decisão dele, 03/12): nem aparece na lista
    items.reject { |item| partner?(item[:task], item[:contact]) }.first(LIMIT).map { |item| row_json(item, refused) }
  end

  def counts(rows)
    %w[para_enviar enviada respondeu].index_with { |s| rows.count { |r| r[:status] == s } }
  end

  # cada número de WhatsApp: o modelo da pesquisa e o Pós-operatório ligado ou não
  def numbers
    candidate_inboxes.map do |inbox|
      { inbox_id: inbox.id, inbox: inbox.name, status: template_status(inbox), pos_op: pos_op_live?(inbox) }
    end
  end

  # ── prévia de UM paciente ──────────────────────────────────────────────
  def preview(key)
    item = find_item(key)
    return { error: 'Paciente não encontrado nesta lista. Atualize a página.' } unless item

    row = row_json(item, {})
    inbox, why = chosen_inbox(item[:contact])
    tpl = template_for_display(inbox)
    {
      row: row, blocked: row[:blocked], inbox_id: inbox&.id, inbox_reason: why,
      inboxes: candidate_inboxes.map { |i| inbox_json(i, item[:contact]) },
      template: template_name, header: component_text(tpl, 'HEADER'), body: component_text(tpl, 'BODY'),
      footer: component_text(tpl, 'FOOTER'), buttons: buttons_of(tpl), reply_days: (Crm::NpsSurvey::REPLY_WINDOW / 1.day).to_i
    }
  end

  # ── envio ──────────────────────────────────────────────────────────────
  def deliver(key, inbox_id) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/MethodLength, Metrics/PerceivedComplexity
    item = find_item(key)
    return failure('Paciente não encontrado nesta lista. Atualize a página.') unless item

    row = row_json(item, {})
    return failure(row[:blocked]) if row[:blocked]
    return failure('A pesquisa desta cirurgia já foi enviada.') if row[:status] != 'para_enviar'

    inbox = candidate_inboxes.find { |i| i.id == inbox_id.to_i }
    return failure('Escolha o número do WhatsApp por onde a pesquisa sai.') unless inbox

    tpl = approved_template(inbox)
    return failure("O modelo da pesquisa ainda não está aprovado pela Meta no número #{inbox.name}.") unless tpl

    contact = item[:contact]
    before = claim!(contact, item[:task], inbox)
    return failure('Outra pessoa acabou de enviar a pesquisa para este paciente.') if before == :taken

    conversation, message = send_template(inbox, tpl, contact)
    unless conversation && message
      release!(contact, before)
      return failure('Não deu para montar a mensagem para este paciente.')
    end

    remember_message!(contact, message.id)
    hand_to_pos_op!(conversation, inbox)
    { ok: true, conversation_id: conversation.display_id, row: row_json(find_item(key), {}) }
  rescue StandardError => e
    Rails.logger.error "[CEVICO NPS manual] envio #{key}: #{e.class}: #{e.message}"
    release!(contact, before) if contact && before.is_a?(Hash) && !message&.persisted?
    failure('Não deu para enviar agora. Tente de novo ou abra a conversa pelo balão.')
  end

  private

  def failure(text)
    { ok: false, error: text }
  end

  # ── quem aparece ───────────────────────────────────────────────────────
  # cirurgias realizadas (presença marcada ou concluída) no período
  def surgery_items(since, until_at)
    surgeries.where(due_at: since..until_at).includes(:contact).order(due_at: :desc).limit(LIMIT).filter_map do |task|
      contact = task.contact || Task.match_contact(account, task.phone)
      { key: "t#{task.id}", task: task, contact: contact, via: 'agenda' } if contact
    end
  end

  # quem ENTROU nas colunas de pós-operatório no período e não tem cirurgia na lista acima
  def column_items(since, until_at) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity
    stage_ids = pos_op_stage_ids
    return [] if stage_ids.empty?

    cards = Crm::Contact.where(stage_id: stage_ids).where('COALESCE(stage_moved_at, updated_at) BETWEEN ? AND ?', since, until_at)
                        .includes(:contact, :stage).order(Arel.sql('COALESCE(stage_moved_at, updated_at) DESC')).limit(LIMIT)
    seen = Set.new
    cards.filter_map do |card|
      contact = card.contact
      next if contact.nil? || !seen.add?(contact.id)

      task = done_surgeries(Task.for_patient(account, contact)).order(due_at: :desc).first
      { key: task ? "t#{task.id}" : "c#{contact.id}", task: task, contact: contact, via: 'coluna', stage: card.stage&.name,
        entered_at: card.stage_moved_at || card.updated_at }
    end
  end

  def surgeries
    done_surgeries(account.tasks)
  end

  def done_surgeries(scope)
    scope.where(task_type: 'cirurgia', canceled_at: nil, archived_at: nil)
         .where("tasks.attendance = 'attended' OR tasks.status = ?", Task.statuses[:done])
  end

  # as colunas de quem já operou, no funil da CLÍNICA (o do parceiro fica fora)
  def pos_op_stage_ids
    partner = Crm::PartnerGuard.partner_pipeline_id(account)
    Crm::Stage.joins(:pipeline).where(crm_pipelines: { account_id: account.id }).where.not(pipeline_id: partner)
              .pluck(:id, :name).select { |_id, name| Crm::NpsSurvey.normalize(name).match?(STAGE_PATTERN) }.map(&:first)
  end

  def find_item(key) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    kind = key.to_s[0]
    id = key.to_s[1..].to_i
    return nil if id.zero?

    if kind == 't'
      task = surgeries.find_by(id: id)
      contact = task && (task.contact || Task.match_contact(account, task.phone))
      return nil unless contact

      { key: key.to_s, task: task, contact: contact, via: 'agenda', stage: card_stage(contact) }
    elsif kind == 'c'
      contact = account.contacts.find_by(id: id)
      contact && { key: key.to_s, task: nil, contact: contact, via: 'coluna', stage: card_stage(contact) }
    end
  end

  def card_stage(contact)
    Crm::Contact.where(contact_id: contact.id).includes(:stage).order(:updated_at).last&.stage&.name
  end

  # ── uma linha ──────────────────────────────────────────────────────────
  def row_json(item, refused) # rubocop:disable Metrics/AbcSize, Metrics/MethodLength, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    task = item[:task]
    contact = item[:contact]
    survey = mark_of(contact)
    status, band = status_of(survey, task)
    rule = task && Crm::NpsSurvey.rule_for(@cfg['rules'], task)
    surgery_day = task&.due_at&.in_time_zone(TZ)&.to_date
    ideal = surgery_day && rule ? surgery_day + rule['days_after'].to_i : nil
    # ready nil = sem a cirurgia na Agenda (não dá para saber o dia certo)
    {
      key: item[:key], contact_id: contact.id, task_id: task&.id,
      name: patient_name(task, contact), phone: contact.phone_number.presence || task&.phone,
      surgery_at: task&.due_at, procedure: task&.procedure.to_s.split('·').first.to_s.strip.presence,
      doctor: task&.doctor, rule: rule&.dig('label'), days_after: rule&.dig('days_after'),
      ideal_on: ideal&.iso8601, ready: ideal && ideal <= today, days_since: surgery_day && (today - surgery_day).to_i,
      stage: item[:stage] || card_stage(contact), via: item[:via],
      partner: partner?(task, contact), status: status, band: band,
      sent_at: status == 'para_enviar' ? nil : survey['pending_at'], sent_by: status == 'para_enviar' ? nil : survey['by'],
      answered_at: status == 'respondeu' ? survey['answered_at'] : nil,
      refused: status == 'enviada' ? refused[survey['message_id']] : refused_note(survey, task),
      blocked: status == 'para_enviar' ? blocker(task, contact, survey) : nil
    }
  end

  # para_enviar | enviada | respondeu (+ a faixa da nota)
  def status_of(survey, task)
    sent = task ? Array(survey['task_ids']).include?(task.id) : (survey['pending_at'].present? && survey['manual_contact'])
    return ['para_enviar', nil] unless sent

    current = task ? survey['task_id'] == task.id : survey['task_id'].blank?
    return ['respondeu', survey['band']] if current && survey['band'].present?

    ['enviada', nil]
  end

  def refused_note(survey, task)
    return nil unless task && survey.dig('refused', 'task_id') == task.id

    "a Meta recusou o envio anterior (#{survey.dig('refused', 'error').to_s.truncate(80)})"
  end

  def blocker(task, contact, survey) # rubocop:disable Metrics/CyclomaticComplexity
    return 'Sem telefone no cadastro.' if contact.phone_number.blank?
    return PARTNER_TEXT if partner?(task, contact)
    return 'A IA está desligada de vez para este paciente.' if Crm::AiBlock.blocked?(contact)
    return 'O paciente pediu para não receber mensagens.' if Crm::NpsSurvey.quiet?(contact)

    within = survey['pending_at'].present? && Time.zone.parse(survey['pending_at'].to_s) > min_interval_days.days.ago
    "Já recebeu uma pesquisa há menos de #{min_interval_days} dias (outra cirurgia)." if within
  rescue ArgumentError, TypeError
    nil
  end

  def min_interval_days
    (@cfg['min_interval_days'].presence || 60).to_i
  end

  def partner?(task, contact)
    (task && Crm::PartnerGuard.partner_task?(task)) || Crm::PartnerGuard.partner_contact?(contact)
  end

  def patient_name(task, contact)
    title = task&.title.to_s.sub(/\A(Consulta|Teleconsulta|Exame|Cirurgia):\s*/i, '').strip
    title.presence || contact.name.presence || 'Paciente'
  end

  def mark_of(contact)
    (contact&.additional_attributes || {})[MARK] || {}
  end

  def today
    TZ.now.to_date
  end

  # ── números e modelo ───────────────────────────────────────────────────
  def whatsapp_inboxes
    @whatsapp_inboxes ||= account.inboxes.where(channel_type: 'Channel::Whatsapp').includes(:channel).order(:id).to_a
  end

  # a pesquisa nunca sai pela caixa do parceiro (regra de ouro)
  def candidate_inboxes
    partner_ids = Crm::PartnerGuard.partner_inbox_ids(account)
    whatsapp_inboxes.reject { |i| partner_ids.include?(i.id) }
  end

  def templates_in(inbox)
    Array(inbox&.channel.try(:message_templates)).select { |t| t['name'] == template_name }
  end

  def approved_template(inbox)
    templates_in(inbox).find { |t| t['status'].to_s.casecmp?('approved') }
  end

  # approved | pending | rejected | missing
  def template_status(inbox)
    found = templates_in(inbox)
    return 'missing' if found.empty?
    return 'approved' if found.any? { |t| t['status'].to_s.casecmp?('approved') }

    found.any? { |t| t['status'].to_s.casecmp?('rejected') } ? 'rejected' : 'pending'
  end

  # o texto que a tela mostra: o do número escolhido ou, se lá não houver, o de qualquer número que tenha
  def template_for_display(inbox)
    approved_template(inbox) || templates_in(inbox).first ||
      whatsapp_inboxes.lazy.map { |i| approved_template(i) }.find(&:itself)
  end

  def component_text(tpl, type)
    Array(tpl && tpl['components']).find { |c| c['type'].to_s.casecmp?(type) }&.dig('text')
  end

  def buttons_of(tpl)
    comp = Array(tpl && tpl['components']).find { |c| c['type'].to_s.casecmp?('BUTTONS') }
    Array(comp && comp['buttons']).filter_map { |b| b['text'].to_s.strip.presence }
  end

  # o Atendente de Pós-operatório responde neste número agora?
  def pos_op_live?(inbox)
    agent = (CrmSetting.find_by(account: account)&.ai_config || {}).dig('agents', 'atendente_pos_op') || {}
    agent['enabled'] == true && Array(agent['inbox_ids']).map(&:to_i).include?(inbox.id) &&
      Crm::ResponderAgentJob.live_mode?(agent)
  end

  def inbox_json(inbox, contact)
    { id: inbox.id, name: inbox.name, status: template_status(inbox), pos_op: pos_op_live?(inbox),
      talks: last_spoke_at(contact)[inbox.id].present? }
  end

  # 📱 como o item 410: o número em que o paciente FALOU por último; senão o do
  # último contato; senão o primeiro com o modelo aprovado
  def chosen_inbox(contact) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    boxes = candidate_inboxes
    spoke = boxes.select { |i| last_spoke_at(contact)[i.id] }.max_by { |i| last_spoke_at(contact)[i.id] }
    return [spoke, 'conversa'] if spoke

    recent = account.conversations.where(contact_id: contact.id, inbox_id: boxes.map(&:id)).order(last_activity_at: :desc).first
    return [boxes.find { |i| i.id == recent.inbox_id }, 'ultimo_contato'] if recent

    [boxes.find { |i| approved_template(i) } || boxes.first, 'sem_conversa']
  end

  def last_spoke_at(contact)
    @last_spoke_at ||= {}
    @last_spoke_at[contact.id] ||= Message.unscope(:order).where(account_id: account.id, message_type: :incoming, private: false)
                                          .joins(:conversation).where(conversations: { contact_id: contact.id })
                                          .group('messages.inbox_id').maximum('messages.created_at')
  end

  # ── envio de fato ──────────────────────────────────────────────────────
  # a MESMA marca do envio automático (+ quem enviou e por onde), dentro da trava do contato
  def claim!(contact, task, inbox) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    before = :taken
    Cevico::AttributeMerge.merge!(contact) do |attrs|
      survey = attrs[MARK] || {}
      next attrs if task && Array(survey['task_ids']).include?(task.id)

      before = survey
      ids = (Array(survey['task_ids']) + [task&.id]).compact.last(20)
      attrs.merge(MARK => { 'pending_at' => Time.current.iso8601, 'task_ids' => ids, 'task_id' => task&.id,
                            'manual_contact' => task ? nil : true, 'source' => 'manual', 'by' => user&.name,
                            'by_id' => user&.id, 'inbox_id' => inbox.id }.compact)
    end
    before
  end

  def release!(contact, before)
    Cevico::AttributeMerge.merge!(contact) do |attrs|
      before.blank? ? attrs.except(MARK) : attrs.merge(MARK => before)
    end
  end

  def remember_message!(contact, message_id)
    Cevico::AttributeMerge.merge!(contact) do |attrs|
      attrs.merge(MARK => (attrs[MARK] || {}).merge('message_id' => message_id))
    end
  end

  def send_template(inbox, tpl, contact)
    params = { 'name' => tpl['name'], 'category' => tpl['category'].presence || 'UTILITY',
               'language' => tpl['language'].presence || 'pt_BR', 'processed_params' => { 'body' => {} } }
    text = [component_text(tpl, 'HEADER'), component_text(tpl, 'BODY')].compact_blank.join("\n\n")
    source = Crm::TemplateSource.new(account, inbox, user, params, text, 'Pesquisa de satisfação (NPS)')
    source.define_singleton_method(:auto_label) { 'nps' }
    service = Crm::SendTemplateService.new(source: source, contact: contact)
    conversation = service.perform
    [conversation, service.message]
  end

  # 🤖 a resposta é do Atendente de Pós-operatório: tira a pausa comum da IA
  # nesta conversa (ex.: a de 30 dias da mensagem da indicação). Urgência
  # clínica e pausa sem prazo ficam como estão — essas são da equipe.
  def hand_to_pos_op!(conversation, inbox) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    state = Crm::ResponderPause.state_of(conversation)
    if state['paused'] && !state['urgente'] && !state['sem_prazo']
      Cevico::AttributeMerge.merge!(conversation) { |attrs| attrs.merge(Crm::ResponderAgentJob::STATE_KEY => {}) }
    end
    who = if pos_op_live?(inbox)
            'o Atendente de Pós-operatório responde'
          else
            'a equipe responde (o Atendente de Pós-operatório não está ligado neste número)'
          end
    conversation.messages.create!(
      account_id: account.id, inbox_id: conversation.inbox_id, message_type: :activity, private: true,
      content: "📊 Pesquisa de satisfação enviada por #{user&.name || 'a equipe'}. Quando o paciente tocar na nota, #{who}."
    )
  rescue StandardError => e
    Rails.logger.warn "[CEVICO NPS manual] conversa #{conversation&.id}: #{e.message}"
  end
end
