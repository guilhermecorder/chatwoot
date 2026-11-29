class CrmAutomationFireJob < ApplicationJob
  # 🚦 Rodada 6 (RESIL-1): as ações que chamam a IA (pode levar minutos se a
  # Anthropic ficar lenta) vão para a fila 'ai_fundo' — cápsula própria de 2
  # linhas (config/sidekiq.yml). Assim um "mover 200 cards" com análise de IA não
  # lota as 10 linhas normais (mensagem do WhatsApp entrando, lembretes) nem a
  # fila 'ai' dos atendentes que respondem o paciente. O resto continua na default.
  AI_ACTIONS = %w[ai_analyze closing_extract nps_score schedule_appointment].freeze

  queue_as do
    action = Crm::Automation.where(id: arguments.first).pick(:action_type)
    AI_ACTIONS.include?(action) ? :ai_fundo : :default
  end

  # 🚧 item 231 (cerca dos parceiros): para paciente de PARCEIRO do hub só
  # passam ações internas (etiqueta, mover, avisar a equipe…). Tudo que fala
  # com ele ou manda dado pra fora (mensagem, modelo, n8n, webhook, eventos de
  # anúncio, agendar) é bloqueado — vale para entrou/saiu, parado, valor e
  # mensagem criada, porque todos passam por aqui.
  PARTNER_SAFE_ACTIONS = %w[apply_label log_timeline move_card notify_team set_value ai_analyze closing_extract nps_score].freeze

  def perform(automation_id, contact_id, extra_payload = {})
    automation = Crm::Automation.find_by(id: automation_id)
    return unless automation&.active?

    stage    = automation.stage
    pipeline = stage.pipeline

    # contato SEMPRE resolvido dentro da conta da automação (sem isso, um
    # contact_id de outra conta — o endpoint trigger recebe cru — vazava)
    contact = pipeline.account.contacts.find_by(id: contact_id)
    return unless contact

    if !PARTNER_SAFE_ACTIONS.include?(automation.action_type) && Crm::PartnerGuard.partner_contact?(contact)
      Crm::PartnerGuard.block!("automação #{automation.id} (#{automation.action_type})", contact: contact)
      return
    end
    # 🛑 item 428: IA desligada DE VEZ — nada que fale com o paciente; ações internas continuam
    if PARTNER_SAFE_ACTIONS.exclude?(automation.action_type) && Crm::AiBlock.blocked?(contact)
      Crm::AiBlock.skip!("automação #{automation.id} (#{automation.action_type})", contact: contact)
      return
    end

    # 🔐 Rodada 4 da auditoria (#119): card que NASCEU do formulário público
    # (origem 'formulario') e cujo paciente nunca escreveu para a clínica —
    # ninguém provou que o número é dele. Vale para card parado, entrou/saiu,
    # valor…: nada que fale com ele ou mande dado pra fora (mensagem modelo
    # paga, formulário, n8n, webhook, anúncios); ações internas continuam.
    # Vale também para cards 'formulario' ANTIGOS (antes da Rodada 4): o pulo
    # fica no log de automações (status 'cancelled') para a equipe ver o motivo.
    if PARTNER_SAFE_ACTIONS.exclude?(automation.action_type) && Crm::FormVerification.anonymous_card?(contact, pipeline)
      log_anonymous_skip(automation, contact)
      return
    end

    return unless should_fire?(automation, contact)
    return if conversion_already_sent?(automation, contact)

    payload = build_payload(automation, contact, stage, pipeline, extra_payload)

    case automation.action_type
    when 'webhook'
      fire_webhook(automation, payload)
    when 'apply_label'
      apply_label(automation, contact)
    when 'log_timeline'
      log_timeline(automation, contact, pipeline)
    when 'n8n_flow'
      fire_n8n(automation, payload)
    when 'move_card'
      move_card(automation, contact, pipeline)
    when 'notify_team'
      notify_team(automation, contact, pipeline, payload)
    when 'meta_ads_event'
      fire_meta_ads(automation, contact, pipeline)
    when 'google_ads_conversion'
      fire_google_ads(automation, contact, pipeline)
    when 'send_form'
      send_form(automation, contact, pipeline)
    when 'send_template'
      send_template(automation, contact, pipeline)
    when 'ai_analyze'
      ai_analyze(contact)
    when 'schedule_appointment'
      schedule_appointment(automation, contact, pipeline)
    when 'closing_extract'
      closing_extract(contact, pipeline)
    when 'nps_score'
      nps_score(contact)
    when 'set_value'
      set_value(automation, contact, pipeline)
    end

    stamp_automation_trail(automation, contact, stage)

    # Registra log de sucesso (🎯 item 371: com o que saiu na conversão —
    # valor, procedimento, gclid ou aprimorada — para a equipe conferir)
    payload = payload.merge(@conversion_info) if @conversion_info
    Crm::AutomationLog.create!(
      automation: automation,
      contact_id: contact_id,
      status: 'fired',
      payload: payload,
      fired_at: Time.current
    )
  rescue StandardError => e
    Rails.logger.error("[CrmAutomation] Failed for automation #{automation_id}: #{e.message}")
    Crm::AutomationLog.create!(
      automation_id: automation_id,
      contact_id: contact_id,
      status: 'failed',
      payload: extra_payload,
      error_message: e.message
    )
  ensure
    release_queued_mark(automation_id, contact_id)
  end

  # 🔐 #119: registra o pulo do card de formulário sem conversa — no máximo um
  # por automação + paciente por dia (o robô de card parado tenta a cada 6 h)
  ANONYMOUS_SKIP_MESSAGE = 'pulado — card do formulário público e o paciente nunca escreveu para a clínica'.freeze
  def log_anonymous_skip(automation, contact)
    Rails.logger.info "[CrmAutomationFire] automação #{automation.id} (#{automation.action_type}) pulada: " \
                      "card do formulário sem conversa do paciente (contato #{contact.id})"
    return if Crm::AutomationLog.exists?(automation_id: automation.id, contact_id: contact.id, status: 'cancelled',
                                         error_message: ANONYMOUS_SKIP_MESSAGE, created_at: 1.day.ago..)

    Crm::AutomationLog.create!(automation: automation, contact_id: contact.id, status: 'cancelled',
                               payload: {}, error_message: ANONYMOUS_SKIP_MESSAGE)
  rescue StandardError => e
    Rails.logger.warn "[CrmAutomationFire] log do pulo (automação #{automation.id}): #{e.message}"
  end

  # achado #194: nome da marca "já enfileirado" que o CrmListener grava no
  # Redis ao enfileirar (gatilho "Mensagem criada" com freio). Fica aqui para
  # listener e job usarem o MESMO nome.
  def self.queued_key(automation_id, contact_id)
    "CRM_AUTOMATION_QUEUED::#{automation_id}::#{contact_id}"
  end

  private

  # Fim do job (disparou, falhou ou não disparou): apaga a marca "já
  # enfileirado" do listener. Se disparou, o log com fired_at assume o freio
  # (como sempre foi); se falhou ou não disparou (etiqueta exigida ausente,
  # parceiro, modelo recusado pela Meta), a porta reabre e a próxima mensagem
  # do paciente tenta de novo — sem duplicar, porque a trava + a marca "já
  # enviei" do próprio envio seguram (send_once).
  def release_queued_mark(automation_id, contact_id)
    Redis::LockManager.new.unlock(self.class.queued_key(automation_id, contact_id))
  rescue StandardError => e
    Rails.logger.warn "[CrmAutomationFire] release_queued_mark: #{e.message}"
  end

  # Condições que seguram o disparo:
  # (a) automação de "entrou na coluna" com ATRASO: se o paciente já saiu da
  #     coluna nesse meio tempo, não dispara (evita mensagem fora de contexto
  #     pra quem já avançou). Disparo imediato (sem atraso) não é afetado.
  # (b) condição "caixa de chegada" (missão 03/08): automação restrita a
  #     leads que CHEGARAM pela(s) caixa(s) escolhida(s) — ex.: evento de
  #     conversão do Google só para a caixa GOOGLE. Mesma régua do Dashboard
  #     CRM (caixa da primeira conversa do contato).
  def should_fire?(automation, contact)
    return false if automation.trigger_type == 'card_entered' &&
                    automation.delay_minutes.to_i.positive? &&
                    !card_in_stage?(automation, contact)

    entry_inbox_matches?(automation, contact) && required_label_matches?(automation, contact)
  end

  # condição extra de QUALQUER gatilho (pedido 01/09): "card entrou E tem a
  # etiqueta XYZ" → dispara; sem a etiqueta, não faz nada. Checada na hora
  # do DISPARO (vale também pra automação com tempo de espera — se a
  # etiqueta saiu no meio do caminho, não dispara mais).
  def required_label_matches?(automation, contact)
    wanted = automation.action_config&.dig('required_label').to_s.strip
    return true if wanted.blank?

    contact.label_list.map(&:downcase).include?(wanted.downcase)
  end

  def entry_inbox_matches?(automation, contact)
    wanted = Array(automation.action_config&.dig('inbox_ids')).map(&:to_i).reject(&:zero?)
    return true if wanted.empty?

    # mesma régua do Dashboard: primeira conversa numa PORTA DE ENTRADA
    # (caixa de captação) vence; sem nenhuma, primeira conversa geral
    capture_ids = Crm::LeadsUniverse.capture_inbox_ids(contact.account)
    scope = contact.conversations
    entry_inbox_id = if capture_ids.any?
                       scope.reorder(Arel.sql("(CASE WHEN inbox_id IN (#{capture_ids.join(',')}) THEN 0 ELSE 1 END), created_at, id"))
                            .pick(:inbox_id)
                     else
                       scope.reorder(:created_at, :id).pick(:inbox_id)
                     end
    return false if entry_inbox_id.nil? # lead sem conversa não pertence a caixa nenhuma

    wanted.include?(entry_inbox_id)
  end

  # o card do contato ainda está na coluna da automação? (usado p/ segurar
  # disparo atrasado de card_entered quando o paciente já avançou)
  def card_in_stage?(automation, contact)
    Crm::Contact.exists?(
      contact_id: contact.id,
      pipeline_id: automation.stage.pipeline_id,
      stage_id: automation.stage_id
    )
  end

  # trilha de automações do PACIENTE: cada disparo fica gravado no contato
  # (o Espaço do Paciente mostra "por quais automações ele passou e quando" —
  # é assim que dá pra saber qual automação realmente ajudou)
  def stamp_automation_trail(automation, contact, stage)
    Cevico::AttributeMerge.merge!(contact) do |attrs|
      trail = Array(attrs['cevico_automation_trail'])
      trail << {
        'name' => automation.name,
        'action' => automation.action_type,
        'stage' => stage&.name,
        'at' => Time.current.iso8601
      }
      attrs.merge('cevico_automation_trail' => trail.last(60))
    end
  rescue StandardError => e
    Rails.logger.warn "[CrmAutomationFire] trilha: #{e.message}"
  end

  # A conversa que os agentes leem é a de ATIVIDADE mais recente — não a
  # criada por último. Paciente que segue conversando na mesma conversa
  # antiga (padrão no WhatsApp) era lido errado quando existia qualquer
  # conversa mais nova em outra caixa/canal.
  def latest_conversation(contact)
    contact.conversations.order(Arel.sql('last_activity_at DESC NULLS LAST, created_at DESC')).first
  end

  def build_payload(automation, contact, stage, pipeline, extra)
    previous = extra[:previous_stage] || {}
    {
      event_type: extra[:event_type] || 'automation_fired',
      automation_id: automation.id,
      automation_name: automation.name,
      contact_id: contact.id,
      contact_name: contact.name,
      contact_phone: contact.phone_number,
      contact_email: contact.email,
      funnel_id: pipeline.id,
      funnel_name: pipeline.name,
      previous_column_id: previous[:id],
      previous_column_name: previous[:name],
      current_column_id: stage.id,
      current_column_name: stage.name,
      tags: contact.label_list,
      fired_at: Time.current.iso8601
    }
  end

  def fire_webhook(automation, payload)
    url = automation.action_config['webhook_url']
    return unless url.present?

    HTTParty.post(
      url,
      body: payload.to_json,
      headers: { 'Content-Type' => 'application/json' },
      timeout: 10
    )
  end

  def apply_label(automation, contact)
    label_title = automation.action_config['label']
    return unless label_title.present?

    existing = contact.label_list
    # já tinha a etiqueta → nada a fazer (e nada de redisparar cadeia)
    return if existing.map(&:downcase).include?(label_title.downcase)

    contact.update!(label_list: (existing + [label_title]).uniq)

    # A etiqueta NOVA dispara as automações "Etiqueta adicionada" da coluna
    # atual do card — permite cadeias: mensagem com "catarata" → etiqueta
    # "catarata" → mover de coluna / definir valor. Antes, só a etiqueta
    # aplicada pela tela disparava; a aplicada por automação ficava muda.
    pipeline = automation.stage.pipeline
    card = Crm::Contact.find_by(contact_id: contact.id, pipeline_id: pipeline.id)
    return unless card&.stage

    CrmAutomationTriggerService.new(crm_contact: card, new_stage: card.stage,
                                    event_type: 'label_added', label: label_title).call
  end

  def log_timeline(automation, contact, pipeline)
    # Registra como nota interna na conversa mais recente do contato
    conversation = latest_conversation(contact)
    return unless conversation

    # inbox é obrigatória no Message — sem ela a nota falhava em silêncio
    conversation.messages.create!(
      account: pipeline.account,
      inbox: conversation.inbox,
      message_type: :activity,
      content: "🤖 Automação \"#{automation.name}\" disparada automaticamente.",
      private: true
    )
  end

  def move_card(automation, contact, pipeline)
    target_stage_id = automation.action_config['target_stage_id']
    return unless target_stage_id.present?

    target_stage = pipeline.stages.find_by(id: target_stage_id)
    return unless target_stage

    crm_contact = Crm::Contact.find_by(contact: contact, pipeline: pipeline)
    return unless crm_contact
    return if crm_contact.stage_id == target_stage.id # já está lá

    previous_stage = crm_contact.stage
    crm_contact.update!(stage: target_stage)

    # Dispara automações da nova coluna em background
    CrmAutomationTriggerService.new(
      crm_contact: crm_contact,
      new_stage: target_stage,
      previous_stage: previous_stage,
      event_type: 'card_entered'
    ).call
  end

  def notify_team(automation, contact, pipeline, payload)
    cfg = automation.action_config

    # Envia mensagem privada na última conversa do contato
    conversation = latest_conversation(contact)

    if conversation
      content_lines = ["📣 *Automação:* #{automation.name}"]
      content_lines << "👤 *Lead:* #{contact.name}" if contact.name.present?
      content_lines << "📌 *Etapa:* #{payload[:current_column_name]}" if payload[:current_column_name]
      content_lines << "💬 #{cfg['message']}" if cfg['message'].present?

      conversation.messages.create!(
        account: pipeline.account,
        inbox: conversation.inbox,
        message_type: :activity,
        content: content_lines.join("\n"),
        private: true
      )
    end

    # Se configurado um agente específico para notificar
    return unless cfg['assignee_id'].present?

    assignee = User.find_by(id: cfg['assignee_id'])
    return unless assignee && conversation

    # Atribui a conversa ao agente
    conversation.update!(assignee: assignee)
  end

  def fire_meta_ads(automation, contact, pipeline)
    event_name = automation.action_config['meta_event_name'].presence || 'Lead'
    # para a Meta vai SÓ valor e moeda: o evento sai com o telefone do
    # paciente (embaralhado), então o procedimento não viaja junto — dado de
    # saúde ligado a uma pessoa não sai do sistema (LGPD + regra da própria Meta)
    value = conversion_value(automation, contact, pipeline, closing: Cevico::ConversionEvents.closing_meta?(event_name),
                                                            consult: Cevico::ConversionEvents.consult_meta?(event_name))
    custom = value ? { value: value, currency: automation.action_config['currency'].presence || 'BRL' } : {}

    result = MetaAdsConversionsService.new(
      account: pipeline.account,
      event_name: event_name,
      contact: contact,
      custom_data: custom,
      event_id: "crm_auto_#{automation.id}_#{contact.id}_#{Time.current.to_i}"
    ).call
    # item 313: recusa da Meta (token vencido, evento inválido…) aparece como
    # FALHA no histórico da automação — antes ficava como "disparada"
    raise "Meta recusou o evento #{event_name}: #{result[:error]}" unless result[:success]
  end

  # 🎯 item 371 (27/10): com a API do Google Ads ligada (Integrações →
  # Google → "Conversões direto no Google Ads"), a conversão vai DIRETO ao
  # Ads pelo gclid do Protocolo (ou aprimorada, por telefone/e-mail), com
  # valor e procedimento. Desligada, segue pelo GA4 como antes (item 313).
  def fire_google_ads(automation, contact, pipeline)
    event_name = automation.action_config['ga4_event_name'].presence || 'generate_lead'
    extra = conversion_details(automation, contact, pipeline)
    value = conversion_value(automation, contact, pipeline, closing: Cevico::ConversionEvents.closing_ga4?(event_name),
                                                            consult: Cevico::ConversionEvents.consult_ga4?(event_name))
    extra[:value]    = value if value
    extra[:currency] = automation.action_config['currency'].presence || 'BRL'
    @conversion_info = { conversion: extra.merge(event: event_name, via: 'ga4') }

    return fire_google_ads_api(automation, contact, pipeline, event_name, extra) if Crm::GoogleAdsClickConversionService.enabled?(pipeline.account)

    result = GoogleAdsConversionsService.new(
      account: pipeline.account,
      event_name: event_name,
      contact: contact,
      params: extra
    ).call
    raise "Google recusou o evento #{event_name}: #{result[:error]}" unless result[:success]
  end

  def fire_google_ads_api(automation, contact, pipeline, event_name, extra)
    result = Crm::GoogleAdsClickConversionService.new(
      account: pipeline.account, event_name: event_name, contact: contact,
      value: extra[:value], currency: extra[:currency], procedure: extra[:procedimento], page: extra[:cevico_page],
      # mesmo paciente + mesma automação + mesmo dia = a mesma conversão (o
      # Google não conta duas vezes se o job repetir)
      order_id: "crm_#{automation.id}_#{contact.id}_#{Date.current.iso8601}"
    ).call
    @conversion_info = { conversion: extra.merge(event: event_name, via: 'ads_api', tied: result[:tied], mode: result[:mode]) }
    raise "Google Ads recusou o evento #{event_name}: #{result[:error]}" unless result[:success]
  end

  # Item 313 (só Google): o PROCEDIMENTO viaja dentro do evento (não no nome).
  # 🎯 item 371: a etiqueta exigida vence; sem ela, o sistema descobre o
  # procedimento no card, na cirurgia do Oftalmofácil, nas etiquetas ou na
  # página de origem (Cevico::Procedure) — sempre num nome fixo (lasik, prk…).
  def conversion_details(automation, contact, pipeline = nil)
    label = automation.action_config['required_label'].to_s.strip.downcase.presence
    slug, source = Cevico::Procedure.of_contact(contact, pipeline: pipeline, label: label)
    {
      procedimento: slug || label,
      procedimento_origem: (slug ? source : nil),
      cevico_page: contact.additional_attributes&.dig('page_ads', 'slug').presence
    }.compact
  end

  # valor digitado na automação vence; evento de FECHAMENTO sem valor digitado
  # leva o valor do card (o preço da cirurgia); 💰 item 345: automação na
  # coluna de AGENDAMENTO sem valor digitado leva o valor da consulta marcada
  # (o mesmo da confirmação — item 324/340: 150, 350, particular do médico…)
  # 🎯 item 371: evento de CONSULTA (agendou/compareceu) leva o valor da
  # consulta marcada ou realizada, em qualquer coluna; evento de FECHAMENTO
  # sem valor no card leva o valor da cirurgia no Oftalmofácil.
  def conversion_value(automation, contact, pipeline, closing:, consult: false)
    typed = automation.action_config['conversion_value']
    return typed.to_f if typed.present?
    return closing_value(contact, pipeline) if closing

    booked_consult_value(contact) if consult || booking_stage?(automation)
  end

  # fechamento: o valor do card; sem ele, o da cirurgia no Oftalmofácil
  def closing_value(contact, pipeline)
    card_value = Crm::Contact.find_by(contact_id: contact.id, pipeline_id: pipeline.id)&.value.to_f
    card_value.positive? ? card_value : surgery_value(contact)
  end

  # valor real da cirurgia no Oftalmofácil (pago, senão o combinado) — soma
  # dos itens do último ano (cada olho é um item)
  def surgery_value(contact)
    total = Crm::OftalmofacilSurgery.where(contact_id: contact.id).faturaveis.cirurgias
                                    .where('surgery_date IS NULL OR surgery_date > ?', 1.year.ago.to_date)
                                    .sum('CASE WHEN COALESCE(paid_amount, 0) > 0 THEN paid_amount ELSE COALESCE(amount, 0) END').to_f
    total.positive? ? total.round(2) : nil
  rescue StandardError => e
    Rails.logger.warn "[CrmAutomation] valor da cirurgia (contato #{contact.id}): #{e.message}"
    nil
  end

  def booking_stage?(automation)
    automation.stage_id == Crm::BookingRate.stage(automation.stage.pipeline.account)&.id
  end

  # a consulta que o paciente acabou de marcar: a próxima futura (ou a marcada
  # nos últimos 2 dias, se já passou) — valor em número; texto ("sem custo") = nil
  def booked_consult_value(contact)
    task = consult_task(contact)
    return nil unless task

    price = Crm::AppointmentPrice.resolve(Crm::AppointmentPrice.config(contact.account), task)
    number = Crm::AppointmentPrice.to_number(price&.dig(:text))
    number&.positive? ? number.to_f : nil
  rescue StandardError => e
    Rails.logger.warn "[CrmAutomation] valor da consulta (contato #{contact.id}): #{e.message}"
    nil
  end

  # a consulta do paciente: a próxima futura; senão a marcada nos últimos 2
  # dias; senão (🎯 item 371, "compareceu") a realizada mais recente
  def consult_task(contact)
    scope = contact.account.tasks.where(contact_id: contact.id, task_type: 'consulta', canceled_at: nil)
    scope.where('due_at > ?', Time.current).order(:due_at).first ||
      scope.where('created_at > ?', 2.days.ago).order(created_at: :desc).first ||
      scope.where(attendance: 'attended').where('due_at > ?', 90.days.ago).order(due_at: :desc).first
  end

  # 🔁 item 345 (14/10): CONVERSÃO (Google/Meta) sai UMA vez por paciente a
  # cada 7 dias por automação. A automação dispara a cada ENTRADA na coluna —
  # card que sai e volta (desmarcou e remarcou, ou o vai-e-volta de 13–14/10)
  # contava a mesma consulta duas vezes no Google. Cirurgia do 2º olho depois
  # de 7 dias conta de novo, como deve. O pulo fica no histórico ('cancelled').
  CONVERSION_ACTIONS = %w[meta_ads_event google_ads_conversion].freeze
  CONVERSION_ONCE_WINDOW = 7.days

  def conversion_already_sent?(automation, contact)
    return false unless CONVERSION_ACTIONS.include?(automation.action_type)

    # trava curta: dois disparos simultâneos do mesmo paciente não passam juntos
    lock = "CRM_CONVERSION_ONCE::#{automation.id}::#{contact.id}"
    locked = Redis::LockManager.new.lock(lock, 2.minutes)
    last = Crm::AutomationLog.where(automation_id: automation.id, contact_id: contact.id, status: 'fired')
                             .where('created_at > ?', CONVERSION_ONCE_WINDOW.ago).maximum(:created_at)
    return false if locked && last.nil?

    note = last ? "conversão já enviada para este paciente em #{last.in_time_zone('America/Sao_Paulo').strftime('%d/%m %H:%M')} — não repete em 7 dias" : 'conversão deste paciente já está saindo agora'
    Crm::AutomationLog.create!(automation: automation, contact_id: contact.id, status: 'cancelled', payload: {}, error_message: note)
    true
  end

  # Roda o Analista de Conversas (Claude) na conversa mais recente do
  # contato e salva o parecer — aparece no painel da conversa e no balão.
  # Adiciona/define o preço (value) do card do contato neste funil.
  # Modos: always (substitui) | if_empty (só se o card não tem valor) |
  # add (soma ao valor atual)
  def set_value(automation, contact, pipeline)
    amount = automation.action_config&.dig('value').to_f
    return if amount <= 0

    card = Crm::Contact.find_by(contact_id: contact.id, pipeline_id: pipeline.id)
    return unless card

    case automation.action_config&.dig('value_mode').presence || 'always'
    when 'if_empty'
      card.update!(value: amount) if card.value.to_f.zero?
    when 'add'
      card.update!(value: card.value.to_f + amount)
    else
      card.update!(value: amount)
    end
  end

  # Monitor de Fechamento: extrai valor/forma de pagamento/data da cirurgia
  # e grava no contato + preenche o valor do card se estiver vazio.
  def closing_extract(contact, pipeline)
    conversation = latest_conversation(contact)
    return unless conversation

    result = Crm::SurgeryClosingService.new(conversation: conversation).call
    if result[:error]
      Rails.logger.warn("[CrmAutomation] closing_extract: #{result[:error]}")
      return
    end
    return unless result[:closed]

    closing = {
      'value' => result[:value].positive? ? result[:value] : nil,
      'payment' => result[:payment].presence,
      'surgery_date' => result[:surgery_date]&.iso8601,
      'note' => result[:note].presence,
      'at' => Time.current.iso8601
    }.compact
    Cevico::AttributeMerge.merge!(contact) { |attrs| attrs.merge('surgery_closing' => closing) }

    # valor do card: preenche se ainda estiver vazio (não sobrescreve o manual)
    card = Crm::Contact.find_by(pipeline_id: pipeline.id, contact_id: contact.id)
    card.update!(value: result[:value]) if card && result[:value].positive? && card.value.to_f.zero?
  end

  # Agente de NPS: identifica a nota 0-10 e etiqueta o contato com a faixa
  # (nps-9-10 / nps-7-8 / nps-0-6) — alimenta o bloco de NPS do Dashboard CRM.
  def nps_score(contact)
    conversation = latest_conversation(contact)
    return unless conversation

    result = Crm::NpsService.new(conversation: conversation).call
    if result[:error]
      Rails.logger.warn("[CrmAutomation] nps_score: #{result[:error]}")
      return
    end
    return unless result[:answered]

    label = Crm::NpsService.label_for(result[:score])
    kept = contact.label_list.reject { |l| Crm::NpsService::NPS_LABELS.include?(l.to_s) }
    contact.update_labels(kept + [label])

    nps = { 'score' => result[:score], 'comment' => result[:comment].presence, 'at' => Time.current.iso8601 }.compact
    Cevico::AttributeMerge.merge!(contact) { |attrs| attrs.merge('nps' => nps) }
  end

  def ai_analyze(contact)
    conversation = latest_conversation(contact)
    return unless conversation

    result = Crm::ConversationInsightService.new(conversation: conversation).call
    return if result[:error]

    # merge atômico: a chamada de IA demora segundos — gravar com snapshot
    # velho apagava chaves recém-escritas (foi o gatilho do incidente do
    # follow-up de 18/07: o marcador de cutucadas enviadas sumia e o robô
    # reenviava a cada rodada)
    Cevico::AttributeMerge.merge!(conversation) do |attrs|
      attrs.merge('ai_insight' => result.stringify_keys)
    end
  end

  # Agente de Agendamento: lê a conversa e escreve o resultado na Agenda —
  # cria, REAGENDA ou CANCELA a consulta; sem dia/hora confirmados, cria uma
  # tarefa de revisão. A lógica inteira mora no Crm::AppointmentApplier
  # (rodada 148) — mesmo caminho da releitura automática do CrmListener.
  def schedule_appointment(automation, contact, pipeline)
    Crm::AppointmentApplier.call(
      account: pipeline.account,
      contact: contact,
      conversation: latest_conversation(contact),
      default_unit: automation.action_config['default_unit'].presence
    )
  end

  # Envia o link do formulário (ex: perguntas pré-operatórias) na conversa
  # mais recente do contato. Cada contato recebe seu link único (assinado).
  def send_form(automation, contact, pipeline)
    form = Crm::Form.find_by(id: automation.action_config['form_id'], account: pipeline.account)
    return unless form&.active

    # não reenvia para quem já respondeu este formulário
    return if form_answered?(form, contact)

    conversation = latest_conversation(contact)
    return unless conversation

    # nem para quem JÁ RECEBEU o link há pouco (evita rajada de links quando o
    # gatilho é "mensagem recebida": o paciente responde, dispara de novo...).
    # A marca é reservada ANTES de mandar — ver send_once.
    send_once(automation, contact, 'cevico_forms_sent', form.id, FORM_RESEND_COOLDOWN) do
      deliver_form_link(automation, contact, pipeline, form, conversation)
    end
  end

  # 🔐 achado #118: resposta "não confirmada" (link limpo em cadastro que já
  # existia) só conta como "já respondeu" se chegou DEPOIS de o sistema ter
  # mandado o link para esse paciente — aí foi ele mesmo que respondeu. Uma
  # resposta anônima que chegou sem link enviado não pode calar a automação
  # (senão alguém de fora impede o paciente real de receber o formulário).
  def form_answered?(form, contact)
    responses = form.responses.where(contact_id: contact.id).where.not(completed_at: nil).to_a
    return true if responses.any?(&:verified?)

    sent_at = form_link_sent_at(form, contact)
    sent_at.present? && responses.any? { |r| r.completed_at >= sent_at }
  end

  # quando o sistema mandou o link deste formulário para o contato (marca
  # reservada em send_once); nil = nunca mandou ou marca ilegível
  def form_link_sent_at(form, contact)
    raw = contact.additional_attributes&.dig('cevico_forms_sent', form.id.to_s)
    raw.is_a?(String) ? Time.zone.parse(raw) : raw.presence
  rescue ArgumentError
    nil
  end

  def deliver_form_link(automation, contact, pipeline, form, conversation)
    # 🔐 Rodada 4 (#119): link ASSINADO com o paciente (90 dias) — a resposta
    # já nasce confirmada no cadastro certo, sem código. Antes (decisão de
    # 01/09) ia o link LIMPO e o paciente se identificava digitando nome +
    # WhatsApp; com o código da Rodada 4 isso deixaria quase todo paciente
    # legítimo "não confirmado". Para voltar: trocar por form.public_short_link.
    link = form.public_link_for(contact)
    template = automation.action_config['message'].presence ||
               'Para agilizar seu atendimento, responda nosso formulário (leva 2 minutinhos): {{link}}'
    content = template.gsub('{{link}}', link)
                      .gsub('{{nome}}', contact.name.to_s.split(' ').first.to_s)

    conversation.messages.create!(
      account: pipeline.account,
      inbox: conversation.inbox,
      message_type: :outgoing,
      content: content
    )
    # contador de ENVIOS do hub dos Formulários (envio × respostas × %).
    # A mensagem JÁ saiu: se o contador falhar, a marca "já enviei" fica
    # (senão o paciente receberia o link de novo no próximo gatilho).
    begin
      Crm::Form.where(id: form.id).update_all('sent_count = sent_count + 1') # rubocop:disable Rails/SkipsModelValidations
    rescue StandardError => e
      Rails.logger.warn "[CrmAutomationFire] contador de envios do formulário #{form.id}: #{e.message}"
    end
    true
  end

  # ── enviar MENSAGEM MODELO do WhatsApp (aprovada na Meta) ───────────────
  # Reusa o Crm::SendTemplateService (o mesmo das Campanhas/Automações de
  # mensagem) com uma fonte leve montada da action_config. Trava: não
  # reenvia a MESMA automação pro mesmo contato dentro do cooldown — card
  # que entra-e-sai da coluna não vira rajada.
  TemplateSource = Crm::TemplateSource

  TEMPLATE_RESEND_COOLDOWN = 7.days

  def send_template(automation, contact, pipeline)
    cfg = automation.action_config || {}
    inbox = pipeline.account.inboxes.find_by(id: cfg['inbox_id'])
    return if inbox.nil? || cfg['template_params'].blank?
    return if contact.phone_number.blank?

    send_once(automation, contact, 'cevico_templates_sent', automation.id, TEMPLATE_RESEND_COOLDOWN) do
      source = TemplateSource.new(pipeline.account, inbox, nil,
                                  cfg['template_params'], cfg['message_preview'].presence,
                                  automation.name)
      Crm::SendTemplateService.new(source: source, contact: contact).perform
    end
  end

  FORM_RESEND_COOLDOWN = 7.days

  # ── trava de envio (achado #194 da auditoria de 07/10) ──────────────────
  # Dois jobs da MESMA automação pro MESMO paciente podiam rodar juntos no
  # Sidekiq (duas mensagens seguidas do paciente; entrar-sair-entrar na
  # coluna dentro do atraso) e os dois passavam pelo "ainda não enviou",
  # porque a marca só era gravada DEPOIS do envio → mensagem modelo /
  # formulário saía 2x. Agora: (1) trava no Redis por (automação, paciente):
  # o segundo job desiste; (2) a marca é reservada antes de enviar, dentro
  # do merge atômico (que segura a linha do contato), e devolvida se o envio
  # não sair. Mesmo desenho do claim_reminder! do lembrete de consulta.
  SEND_LOCK_TTL = 2.minutes

  def send_lock_key(automation, contact)
    "CRM_AUTOMATION_SEND_LOCK::#{automation.id}::#{contact.id}"
  end

  # Envia UMA vez: trava no Redis + reserva a marca + roda o bloco (que
  # devolve algo verdadeiro se saiu). Se o bloco devolver nil (sem telefone,
  # modelo recusado…) ou estourar erro, a marca volta — senão o paciente
  # ficaria 7 dias sem receber nada.
  def send_once(automation, contact, key, id, cooldown)
    with_send_lock(automation, contact) do
      next unless claim_sent_mark!(contact, key, id, cooldown)

      sent = begin
        yield
      rescue StandardError
        release_sent_mark(contact, key, id)
        raise
      end
      release_sent_mark(contact, key, id) unless sent
    end
  end

  def with_send_lock(automation, contact)
    lock_manager = Redis::LockManager.new
    key = send_lock_key(automation, contact)
    unless lock_manager.lock(key, SEND_LOCK_TTL.to_i)
      Rails.logger.info "[CrmAutomationFire] automação #{automation.id} já está enviando para o contato #{contact.id}; pulando"
      return
    end

    begin
      yield
    ensure
      lock_manager.unlock(key)
    end
  end

  # reserva a marca "já enviei" (chave => { id => quando }) ANTES do envio.
  # Devolve false se já tinha marca dentro do intervalo → não manda de novo.
  def claim_sent_mark!(contact, key, id, cooldown)
    claimed = false
    Cevico::AttributeMerge.merge!(contact) do |attrs|
      marks = attrs[key] || {}
      next attrs if sent_recently?(marks[id.to_s], cooldown)

      claimed = true
      attrs.merge(key => marks.merge(id.to_s => Time.current.iso8601))
    end
    claimed
  end

  # envio não saiu → tira a marca de volta
  def release_sent_mark(contact, key, id)
    Cevico::AttributeMerge.merge!(contact) do |attrs|
      attrs.merge(key => (attrs[key] || {}).except(id.to_s))
    end
  rescue StandardError => e
    Rails.logger.warn "[CrmAutomationFire] release_sent_mark: #{e.message}"
  end

  def sent_recently?(sent_at, cooldown)
    return false if sent_at.blank?

    Time.zone.parse(sent_at.to_s) > cooldown.ago
  rescue ArgumentError, TypeError
    false
  end

  def fire_n8n(automation, payload)
    cfg    = automation.action_config
    stage  = automation.stage
    settings = CrmSetting.find_by(account: stage.pipeline.account)

    # 1) URL direta do webhook configurada no n8n (campo manual ou auto-detectado)
    webhook_url = cfg['n8n_webhook_url']

    # 2) Se tiver workflow_id + settings configuradas → tenta via webhook path cacheado
    if webhook_url.blank? && cfg['n8n_workflow_id'].present? && settings&.n8n_configured?
      cached = settings.n8n_workflows.find { |w| w['id'].to_s == cfg['n8n_workflow_id'].to_s }
      webhook_url = cached&.dig('webhook_url')

      # 3) Fallback: executa via API REST do n8n
      if webhook_url.blank?
        HTTParty.post(
          "#{settings.n8n_base_url_clean}/api/v1/workflows/#{cfg['n8n_workflow_id']}/execute",
          body: { data: payload }.to_json,
          headers: {
            'Content-Type' => 'application/json',
            'X-N8N-API-KEY' => settings.n8n_api_key
          },
          timeout: 15
        )
        return
      end
    end

    return unless webhook_url.present?

    HTTParty.post(
      webhook_url,
      body: payload.to_json,
      headers: { 'Content-Type' => 'application/json' },
      timeout: 15
    )
  end
end
