class CrmListener < BaseListener # rubocop:disable Metrics/ClassLength
  # Toda nova conversa garante um card no funil de entrada do CRM.
  # O card nasce na primeira coluna (menor position) do primeiro pipeline;
  # se o contato já tem card nesse pipeline, nada acontece.
  def conversation_created(event) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity
    conversation, account = extract_conversation_and_account(event)
    contact = conversation.contact
    return unless patient_contact?(contact)

    # 🏷️ item 322: a 1ª conversa é evidência de quem é o paciente — a caixa em
    # que ela nasceu diz a fonte (primeira evidência carimba)
    env_id = Crm::Environments.environment_id_for_inbox(account, conversation.inbox_id)
    Crm::Stamp.claim_contact!(contact, env_id)
    # 🧭 item 341 (Ambientes do CRM): caixa de OUTRO ambiente (ex.: caixa 12
    # Oftalmofácil) → o card nasce no funil DESSE ambiente, em "Novo Contato";
    # nunca no funil da CEVICO
    return place_environment_card(account, conversation, contact, env_id) if Crm::Environments.partner_environment_id?(account, env_id)
    # 🚧 item 231 (cerca dos parceiros): paciente de parceiro do hub / conversa
    # na caixa dos parceiros NÃO ganha card no funil da CEVICO
    return if Crm::PartnerGuard.partner_conversation?(conversation)

    pipeline = Crm::Environments.entry_pipeline(account, Crm::Environments.own_id(account))
    return if pipeline.blank?

    entry_stage = entry_stage_for(account, pipeline, contact)
    return if entry_stage.blank?

    Crm::Stamp.with(via: conversation_via(conversation)) do
      Crm::Contact.find_or_create_by!(contact_id: contact.id, pipeline_id: pipeline.id) do |card|
        card.stage_id = entry_stage.id
        card.origin = conversation.inbox&.name
      end
    end
  rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique
    # corrida entre eventos simultâneos do mesmo contato — card já existe
    nil
  end

  # 🧭 item 341: card de entrada no funil do ambiente da caixa. Paciente que já
  # era da CEVICO (regra B) e escreveu na caixa do parceiro não ganha card lá
  # (nem aqui — a conversa continua só da caixa do parceiro)
  def place_environment_card(account, conversation, contact, env_id) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    return nil unless Crm::Environments.contact_environment_id(account, contact) == env_id

    source = Crm::Environments.source(account, env_id)
    Crm::Stamp.with(via: conversation_via(conversation)) do
      next Crm::PartnerFunnel.place!(account, contact, :new) if source&.legacy_partner?

      pipeline = Crm::Environments.entry_pipeline(account, env_id)
      stage = pipeline&.stages&.order(:position)&.first
      next nil if stage.nil?

      Crm::Contact.find_or_create_by!(contact_id: contact.id, pipeline_id: pipeline.id) do |card|
        card.stage_id = stage.id
        card.origin = conversation.inbox&.name
      end
    end
  end

  # 🧪 celular de teste da jornada (R3 #416) não é paciente: sem carimbo de
  # origem e sem card no funil (não entra em indicador, público nem IA)
  def patient_contact?(contact)
    contact.present? && !Crm::Journey::TestContact.test_contact?(contact)
  end

  # 🏷️ item 322: como nasceu o card de uma conversa nova — o paciente escreveu
  # (o normal), a equipe abriu a conversa ou um robô mandou a 1ª mensagem
  def conversation_via(conversation)
    first = conversation.messages.where(message_type: %w[incoming outgoing]).order(:id).first
    return 'paciente' if first.nil? || first.message_type == 'incoming'

    first.sender_type == 'User' ? 'equipe' : 'robo'
  end

  # Gatilho "Mensagem criada" das automações de coluna: quando chega uma
  # mensagem na conversa, dispara as automações desse gatilho na coluna
  # onde o card do contato está AGORA. Config na automação (action_config):
  # - message_direction: incoming (padrão) | outgoing | both
  # - message_contains: frases-chave (vírgula = OU, "aspas" = frase exata;
  #   ignora acento/maiúsculas). Vazio = qualquer mensagem.
  # - throttle_minutes: no máximo 1 disparo a cada N min por contato
  #   (0/vazio = sem limite — ex.: acionar fluxo n8n a cada mensagem)
  def message_created(event)
    message = event.data[:message]
    return if message.blank? || message.private?
    return unless %w[incoming outgoing].include?(message.message_type)

    # 🚧 item 231 (cerca dos parceiros): conversa de paciente de parceiro do
    # hub (ou na caixa dos parceiros) — nenhum agente de IA, robô, secretário
    # ou automação de coluna; só o pedido de "pare" (opt-out) continua valendo
    if Crm::PartnerGuard.partner_conversation?(message.conversation)
      Crm::PartnerGuard.block!('mensagem (agentes/automações)', conversation: message.conversation) if message.message_type == 'incoming'
      partner_contact = message.conversation&.contact
      handle_opt_out(message, partner_contact) if partner_contact.present?
      # "sim/não" ao lembrete de confirmação (lido por palavra, sem IA) — o
      # lembrete pode ir para eles pela caixa liberada no card de Confirmação
      handle_appointment_confirmation(message, partner_contact) if partner_contact.present?
      return
    end

    handle_instagram_agent(message) # Atendente IA das caixas configuradas
    # 📊 item 256: nota da pesquisa de satisfação lida ANTES do atendente (ele já
    # recebe a nota gravada no contexto quando responde)
    Crm::NpsSurvey.handle_reply(message, message.conversation&.contact) if message.message_type == 'incoming'
    handle_responder_agents(message) # 🗣️ respondedores do WhatsApp por coluna (rodada 188)

    contact = message.conversation&.contact
    return if contact.blank?

    handle_opt_out(message, contact)

    # 💰 item 236: a clínica mandou um VALOR → card anda para "Envio de Orçamento"
    Crm::BudgetSideEffects.apply(account: message.account, contact: contact, message: message) if message.message_type == 'outgoing'

    # releitura do Secretário da Agenda (rodada 148): resposta de quem tem
    # tarefa de revisão aberta, ou pedido de remarcar/cancelar de quem tem
    # consulta futura — roda MESMO sem card no funil
    handle_scheduler_recheck(message, contact)

    # 📅 item 200: "Consulta confirmada: …" / "remarquei: …" / "consulta
    # cancelada" enviados pelo robô do N8N ou pela equipe → o Secretário lê a
    # conversa e registra na Agenda (etiqueta + card vêm de brinde)
    handle_booking_anchor(message, contact)

    # ✅ confirmação do lembrete D-1 (item 156): "sim/confirmo" de quem
    # recebeu o lembrete da véspera → marca a consulta como confirmada
    handle_appointment_confirmation(message, contact)

    # 🗺️ resposta a uma mensagem da jornada (item 168): "confirmo" / "não vou"
    Crm::Journey::ReplyService.handle(message, contact)

    # 2 consultas leves por mensagem, indexadas — barato mesmo em produção
    stage_ids = Crm::Contact.where(contact_id: contact.id).pluck(:stage_id).compact
    return if stage_ids.empty?

    Crm::Automation.where(stage_id: stage_ids, active: true, trigger_type: 'message_created').find_each do |automation|
      next unless direction_matches?(automation, message)
      next if automated_outgoing?(automation, message)
      next unless content_matches?(automation, message)
      next if throttled?(automation, contact)

      delay = automation.delay_minutes.to_i
      job = delay.positive? ? CrmAutomationFireJob.set(wait: delay.minutes) : CrmAutomationFireJob
      job.perform_later(automation.id, contact.id, {
                          event_type: 'message_created',
                          message_id: message.id,
                          message_direction: message.message_type
                        })
    end
  end

  private

  # ── RELEITURA DO SECRETÁRIO DA AGENDA (rodada 148) ──
  # O gatilho de coluna lê a conversa quando o card ENTRA — muitas vezes antes
  # de dia/hora estarem combinados. Aqui a leitura ganha segunda chance:
  # (a) paciente com tarefa "⚠️ Confirmar consulta"/"⚠️ Pediu cancelar" aberta
  #     responde → relê (qualquer mensagem dele; é a confirmação chegando);
  # (b) mensagem fala em remarcar/cancelar E o paciente tem consulta futura
  #     na Agenda → relê (reagendamento/cancelamento entram sozinhos).
  # Freios: 1 releitura por paciente a cada 10 min + espera de 20s (junta
  # mensagens picadas) + o próprio Applier corta leituras quase simultâneas.
  RECHECK_TERMS = [
    'remarcar', 'reagendar', 'desmarcar', 'cancelar', 'adiar',
    'mudar o horario', 'trocar o horario', 'outro horario', 'outro dia',
    'nao vou conseguir', 'nao vou poder', 'nao poderei'
  ].freeze
  RECHECK_THROTTLE = 10.minutes

  # 🛑 "PARE / SAIR / não quero mais": opt-out automático (conformidade 20/09)
  # 🚦 16/10: mensagem inteira = nao_perturbe (certo); no meio da frase =
  # suspeita_nao_quer; quem escreve deixa de ser suspeita de bloqueio
  def handle_opt_out(message, contact)
    return unless message.incoming?

    Crm::StopSignals.on_incoming(message, contact)
    Crm::OptOut.handle_incoming!(message, contact)
  end

  # ── ÂNCORAS DE AGENDAMENTO (item 200, 22/09) ──
  # Antes, o "Deu certo 😊" do robô era o único sinal de que a consulta tinha
  # sido marcada — e a carinha PAUSAVA o robô. Agora o robô roda solto e o
  # sinal é o TEXTO da confirmação: qualquer mensagem ENVIADA (robô do N8N ou
  # equipe) com "Consulta confirmada", "remarquei", "consulta cancelada"…
  # dispara o Secretário da Agenda em 15 s. Ele lê a conversa, grava/remarca/
  # cancela na Agenda e o Crm::BookingSideEffects etiqueta o paciente e move o
  # card. Mensagens do Atendente interno (que grava sozinho, na ordem segura),
  # da jornada e dos robôs de follow-up ficam de fora. Freio: 1 leitura por
  # paciente a cada 90 s (a confirmação chega picada em 2–3 balões).
  BOOKING_ANCHORS = Regexp.union(
    /consulta\s+(confirmada|agendada|marcada|remarcada|reagendada|cancelada|desmarcada)/i,
    /\b(remarquei|reagendei|cancelei|desmarquei)\b/i
  ).freeze
  ANCHOR_THROTTLE = 90.seconds

  # item 217: na CAIXA DO LEMBRETE (confirmação da véspera) "consulta
  # confirmada/agendada/marcada" é a equipe confirmando uma consulta que JÁ
  # existe — não dispara leitura (virava consulta nova); remarcação e
  # cancelamento continuam valendo lá também
  RESCHEDULE_OR_CANCEL_ANCHORS = Regexp.union(
    /consulta\s+(remarcada|reagendada|cancelada|desmarcada)/i,
    /\b(remarquei|reagendei|cancelei|desmarquei)\b/i
  ).freeze

  def handle_booking_anchor(message, contact)
    return unless booking_anchor?(message)
    return if automated_message?(message) || anchor_recently?(contact)
    return if reminder_inbox?(message) && !message.content.to_s.match?(RESCHEDULE_OR_CANCEL_ANCHORS)

    Cevico::AttributeMerge.merge!(contact) do |attrs|
      attrs.merge('cevico_anchor_read_at' => Time.current.iso8601)
    end
    Crm::SchedulerRecheckJob.set(wait: 15.seconds).perform_later(message.conversation_id)
  rescue StandardError => e
    Rails.logger.error "[CrmListener] âncora de agendamento: #{e.message}"
  end

  def booking_anchor?(message)
    message.message_type == 'outgoing' && message.content.to_s.match?(BOOKING_ANCHORS)
  end

  # caixas dos lembretes D-1/D-0 (Automações → Robôs → Lembretes do dia da consulta)
  def reminder_inbox?(message)
    cfg = CrmSetting.find_by(account_id: message.account_id)&.agenda_config&.dig('appointment_reminders') || {}
    ids = %w[d1 d0].filter_map { |r| cfg.dig(r, 'inbox_id').presence&.to_i }
    ids.include?(message.inbox_id)
  end

  # mensagem de robô/jornada/agente interno (marcas em additional_attributes)
  def automated_message?(message)
    attrs = message.additional_attributes || {}
    AUTOMATED_MARKS.any? { |mark| attrs[mark].present? }
  end

  def anchor_recently?(contact)
    last = contact.additional_attributes&.dig('cevico_anchor_read_at')
    return false if last.blank?

    Time.zone.parse(last.to_s) > ANCHOR_THROTTLE.ago
  rescue ArgumentError, TypeError
    false
  end

  def handle_scheduler_recheck(message, contact)
    return unless message.message_type == 'incoming'
    return if recheck_recently?(contact)

    account = message.conversation.account
    return unless recheck_trigger?(account, contact, message)

    Cevico::AttributeMerge.merge!(contact) do |attrs|
      attrs.merge('cevico_scheduler_recheck_at' => Time.current.iso8601)
    end
    Crm::SchedulerRecheckJob.set(wait: 20.seconds).perform_later(message.conversation_id)
  rescue StandardError => e
    Rails.logger.error "[CrmListener] releitura do Secretário: #{e.message}"
  end

  # ✅ confirmação do lembrete D-1 (item 156): só age em quem TEM lembrete
  # enviado e consulta de hoje/amanhã ainda não confirmada — por isso um
  # "sim" solto de outra conversa não marca nada por engano
  CONFIRM_WORDS = Regexp.union(
    /\b(sim|s|confirmo|confirmado|confirmada|confirmar|estarei)\b/i,
    /\b(vou\s+sim|pode\s+confirmar|presenca\s+confirmada|ok|okay|blz|beleza|combinado|certo)\b/i
  )

  # ❌ item 217: "NÃO" ao lembrete (botão do modelo ou texto) → a consulta fica
  # marcada como NÃO CONFIRMOU (declined_at), etiqueta confirmar_urgente no
  # paciente e na conversa, nota na conversa e aviso no Meu Painel de quem
  # cuida — NUNCA cancela sozinho (decisão dele: a equipe liga e decide)
  DECLINE_WORDS = Regexp.union(
    /\A\s*(nao|n|no|nope)\s*[.!]*\s*\z/i,
    /\b(nao\s+vou|nao\s+posso|nao\s+poderei|nao\s+consigo|nao\s+confirmo|nao\s+da\b|nao\s+vai\s+dar|desmarc|cancel)/i
  )
  DECLINE_LABEL = Crm::AppointmentConfirmation::DECLINE_LABEL

  def handle_appointment_confirmation(message, contact) # rubocop:disable Metrics/CyclomaticComplexity
    return unless message.message_type == 'incoming'

    # recusa VENCE: "ok, não vou conseguir" / "certo, preciso remarcar" não é um sim (varredura 03/10)
    declined = decline_text?(message.content)
    confirmed = !declined && confirmation_text?(message.content)
    return unless confirmed || declined

    marks = (contact.additional_attributes || {})['cevico_appt_reminders'] || {}
    return if marks.empty?

    task = pending_confirmation_task(contact, marks)
    return if task.nil?

    # as outras consultas do mesmo dia são respondidas junto, dentro de
    # Crm::AppointmentConfirmation (mesmo caminho da ligação e do botão da equipe)
    confirmed ? record_confirmation(message, contact, task) : record_decline(message, contact, task)
  rescue StandardError => e
    Rails.logger.error "[CrmListener] confirmação de consulta: #{e.message}"
  end

  def confirmation_text?(raw)
    return true if raw.to_s.include?('👍')

    text = normalize_reply(raw)
    text.present? && text.match?(CONFIRM_WORDS)
  end

  def decline_text?(raw)
    return true if raw.to_s.include?('👎')

    text = normalize_reply(raw)
    text.present? && text.match?(DECLINE_WORDS)
  end

  def normalize_reply(raw)
    raw.to_s.unicode_normalize(:nfd).gsub(/\p{Mn}/, '').downcase.strip
  end

  # a consulta dos próximos dias que RECEBEU um lembrete de confirmação (1 a 7
  # dias antes — item 253) e ainda não foi confirmada — sem lembrete enviado, um
  # "sim" solto não marca nada. Janela de 8 dias cobre o lembrete mais longe.
  # Devolve TODAS as pendentes, da mais próxima para a mais longe.
  def pending_confirmation_tasks(contact, marks)
    today = ActiveSupport::TimeZone['America/Sao_Paulo'].now.beginning_of_day
    contact.account.tasks
           .where(id: marks.keys.map(&:to_i), task_type: 'consulta', canceled_at: nil)
           .where(due_at: today..(today + 8.days))
           .where(attendance: [nil, ''])
           .order(:due_at)
           .select { |t| awaiting_confirmation?(marks[t.id.to_s]) }
  end

  def pending_confirmation_task(contact, marks)
    pending_confirmation_tasks(contact, marks).first
  end

  CONFIRMATION_MARKS = (1..7).map { |n| "d#{n}" }.freeze

  def awaiting_confirmation?(entry)
    entry ||= {}
    CONFIRMATION_MARKS.any? { |k| entry[k].present? } && entry['confirmed'].blank?
  end

  def record_confirmation(message, contact, task)
    # item 217: a confirmação fica NA CONSULTA (painel Agendamentos "Confirmada",
    # indicador "Consultas confirmadas"); um NÃO anterior é desfeito. Item 300:
    # o card anda para "Consulta Confirmada" — no funil do Oftalmofácil quando o
    # paciente é de lá (sem automação), senão no da CEVICO. Item 333: o mesmo
    # caminho da ligação (Crm::AppointmentConfirmation) — as outras consultas do
    # mesmo dia (#462/#472) vão junto; a nota cita todas as horas confirmadas
    tz = ActiveSupport::TimeZone['America/Sao_Paulo']
    outras = Crm::AppointmentConfirmation.same_day_pending(task, :confirmed_at).map { |t| t.due_at.in_time_zone(tz).strftime('%H:%M') }
    moved_to = Crm::AppointmentConfirmation.confirm!(account: contact.account, task: task, contact: contact)
    dia = task.due_at.in_time_zone(tz)
    message.conversation.messages.create!(
      account_id: contact.account_id,
      inbox_id: message.conversation.inbox_id,
      message_type: :outgoing,
      private: true,
      content: "✅ Paciente CONFIRMOU a consulta de #{dia.strftime('%d/%m às %H:%M')} respondendo ao lembrete." \
               "#{" (também a das #{outras.join(', ')} do mesmo dia.)" if outras.any?}" \
               "#{" Card → #{moved_to}." if moved_to.present?}"
    )
    # 💙 item 435: resposta fixa ao paciente ("Maravilha, Fulana!…") — sem deixar no ar
    Crm::ConfirmationThanks.deliver(message: message, contact: contact, task: task, other_times: outras)
  end

  def record_decline(message, contact, task)
    conversation = message.conversation
    dia = task.due_at.in_time_zone(ActiveSupport::TimeZone['America/Sao_Paulo'])
    conversation.messages.create!(
      account_id: contact.account_id,
      inbox_id: conversation.inbox_id,
      message_type: :outgoing,
      private: true,
      content: "❌ Paciente respondeu NÃO ao lembrete da consulta de #{dia.strftime('%d/%m às %H:%M')}. " \
               'A consulta continua na Agenda — ligue para remarcar ou cancelar (etiqueta confirmar_urgente).'
    )
    # item 333: etiqueta, marca e aviso no Meu Painel no mesmo caminho da ligação
    Crm::AppointmentConfirmation.decline!(account: contact.account, task: task, contact: contact, conversation: conversation,
                                          agent_key: 'lembrete')
  end

  def recheck_recently?(contact)
    last = contact.additional_attributes&.dig('cevico_scheduler_recheck_at')
    return false if last.blank?

    Time.zone.parse(last.to_s) > RECHECK_THROTTLE.ago
  rescue ArgumentError, TypeError
    false
  end

  def recheck_trigger?(account, contact, message)
    open_tasks = account.tasks.where(status: %i[todo doing], contact_id: contact.id)
    # (a) tarefa de revisão aberta do paciente → qualquer resposta reabre a leitura
    return true if open_tasks.where("title LIKE '⚠️ Confirmar consulta%' OR title LIKE '⚠️ Pediu cancelar%'").exists?

    # (b) palavras de remarcação/cancelamento de quem TEM consulta futura
    content = normalize_text(message.content)
    return false if content.blank?
    return false unless RECHECK_TERMS.any? { |t| content.include?(t) }

    account.tasks.where(task_type: 'consulta', canceled_at: nil, contact_id: contact.id)
           .where('due_at > ?', Time.current)
           .where.not(status: 'done')
           .exists?
  end

  # ── ATENDENTE INSTAGRAM (agente respondedor por caixa) ──
  # incoming na caixa configurada → agenda o job com 12s de espera (junta
  # mensagens picadas). Outgoing HUMANO na mesma caixa → PAUSA o agente;
  # humano mandando 👍 → REATIVA. Mensagens do próprio agente e de robôs
  # de follow-up não mexem na pausa.
  def handle_instagram_agent(message)
    conversation = message.conversation
    return if conversation.blank?

    cfg = CrmSetting.find_by(account_id: conversation.account_id)&.ai_config || {}
    agent = (cfg['agents'] || {})['instagram'] || {}
    return unless agent['enabled'] == true
    return unless Array(agent['inbox_ids']).map(&:to_i).include?(conversation.inbox_id)
    # 🛑 item 428: IA desligada DE VEZ para o paciente — nem responde nem o 👍 religa
    return Crm::AiBlock.skip!('atendente instagram', conversation: conversation) if Crm::AiBlock.conversation_blocked?(conversation)

    if message.message_type == 'incoming'
      state = conversation.additional_attributes&.[]('cevico_atendente_ia') || {}
      return if state['paused']

      Crm::InstagramAgentJob.set(wait: 12.seconds).perform_later(conversation.id, message.id)
    else # outgoing
      # item 212 (23/09): SÓ pessoa de verdade pausa — robô de follow-up,
      # jornada, lembretes, campanhas e o próprio agente são "sistema"
      return unless human_outgoing?(message)

      if message.content.to_s.strip == '👍'
        set_instagram_pause(conversation, false)
        note_instagram(conversation, '▶️ Atendente IA reativado nesta conversa (👍 do atendimento).')
      else
        state = conversation.additional_attributes&.[]('cevico_atendente_ia') || {}
        return if state['paused'] # já estava pausado — não repete a nota

        set_instagram_pause(conversation, true, reason: 'humano_assumiu')
        note_instagram(conversation, "⏸ Atendente IA pausado — #{human_name(message)} assumiu esta conversa. Mande 👍 para reativar.")
      end
    end
  rescue StandardError => e
    Rails.logger.error "[CrmListener] atendente instagram: #{e.message}"
  end

  # ── RESPONDEDORES DO WHATSAPP POR COLUNA (rodada 188) ──
  # A COLUNA do card decide quem fala: cada agente respondedor tem suas
  # colunas (stage_ids) e, o de agendamento, também o "sem card". Mensagem do
  # paciente numa caixa permitida → acha o agente dono da coluna → job com 12s
  # de espera. Em SOMBRA nada pausa e nenhuma nota de pausa é escrita (o N8N
  # e a equipe continuam respondendo; a sombra só observa). AO VIVO, humano
  # respondendo pausa o agente e 👍 reativa — igual ao Atendente Instagram,
  # mas com estado próprio (cevico_atendente_wa).
  # 🩺 item 251: + Atendente de Pós-operatório (colunas de cirurgia realizada / pós-op)
  RESPONDER_KEYS = %w[atendente_agendamento atendente_pos atendente_pos_op].freeze
  RESPONDER_STATE_KEY = Crm::ResponderAgentJob::STATE_KEY

  def handle_responder_agents(message)
    conversation = message.conversation
    return if conversation.blank?

    cfg = CrmSetting.find_by(account_id: conversation.account_id)&.ai_config || {}
    agents = (cfg['agents'] || {}).slice(*RESPONDER_KEYS).select do |_key, a|
      a['enabled'] == true && Array(a['inbox_ids']).map(&:to_i).include?(conversation.inbox_id)
    end
    return if agents.empty?

    if message.message_type == 'incoming'
      # 👂🖼️ item 204: áudio/imagem do paciente vira texto na hora (equipe vê
      # embaixo do anexo; o Atendente lê como se fosse escrito) — em toda caixa
      # atendida, mesmo que a coluna não tenha dono ou o agente esteja pausado
      Crm::MediaReadingJob.perform_later(message.id) if Crm::MediaReadingService.message_has_media?(message)
      # 🛑 item 428: IA desligada DE VEZ para o paciente (botão vermelho)
      return Crm::AiBlock.skip!('atendente whatsapp', conversation: conversation) if Crm::AiBlock.conversation_blocked?(conversation)

      key = responder_owner_for(conversation, agents)
      return if key.blank?

      if Crm::ResponderAgentJob.live_mode?(agents[key])
        # 🔁 23/11 (atendimento sem buraco): pausa com prazo VENCIDO (equipe em
        # silêncio há N min) é limpa aqui mesmo e a mensagem segue para o agente
        state = Crm::ResponderPause.refresh!(conversation, cfg)
        # 🚨 auditoria 10/2026 (#443): pausado por URGÊNCIA clínica, a mensagem
        # ainda vai ao job — ele só repete a orientação de pronto atendimento
        if state['paused'] && !state['urgente']
          # a IA chamou a equipe e o paciente escreveu: se ninguém responder
          # no prazo, o Crm::ResponderResumeJob devolve a conversa ao agente
          Crm::ResponderPause.schedule_handoff_resume(conversation, state, cfg)
          return
        end
      end
      # item 200: responde entre 5 e 10 s da mensagem do paciente (config
      # reply_delay_seconds do agente; padrão 6 s; junta mensagens picadas)
      Crm::ResponderAgentJob.set(wait: responder_delay(agents[key])).perform_later(conversation.id, message.id, key)
    else # outgoing: só importa para quem está AO VIVO
      return unless agents.values.any? { |a| Crm::ResponderAgentJob.live_mode?(a) }
      # 🛑 item 428: com a IA desligada de vez, o 👍 não religa nada (nem a nota engana)
      return if Crm::AiBlock.conversation_blocked?(conversation)
      # item 212 (23/09): SÓ pessoa de verdade pausa — robô de follow-up,
      # jornada, lembretes, campanhas e o próprio agente são "sistema"
      return unless human_outgoing?(message)

      state = conversation.additional_attributes&.[](RESPONDER_STATE_KEY) || {}
      if message.content.to_s.strip == '👍'
        set_responder_pause(conversation, false)
        note_instagram(conversation, '▶️ Atendente IA do WhatsApp reativado nesta conversa (👍 do atendimento).')
      elsif state['urgente']
        # 🚨 auditoria 10/2026 (#443): pausada por URGÊNCIA clínica e uma pessoa
        # da equipe respondeu: a urgência agora é dela — a pausa continua, mas
        # sem a marca (o job para de repetir a orientação de pronto atendimento
        # no meio da conversa humana). 🔁 23/11: esta pausa NÃO religa sozinha
        # (sem_prazo): caso clínico urgente fica com a pessoa até ela religar.
        set_responder_pause(conversation, true, reason: 'humano_assumiu', by: human_name(message), no_expiry: true)
        note_instagram(conversation, "🙋 #{human_name(message)} assumiu esta conversa — o agente para de repetir a orientação de urgência.")
      elsif !state['paused']
        set_responder_pause(conversation, true, reason: 'humano_assumiu', by: human_name(message))
        note_instagram(conversation, "⏸ Atendente IA do WhatsApp pausado — #{human_name(message)} assumiu esta conversa. " \
                                     "#{responder_resume_hint(cfg)}")
        Crm::ResponderPause.schedule_resume(conversation, cfg, 'responder_resume_after_human_minutes')
      elsif responder_pause_renewable?(state)
        # 🔁 23/11: a equipe escreveu de novo (ou respondeu ao pedido da IA): o
        # prazo de religar conta a partir DESTA mensagem. Sem nota repetida.
        set_responder_pause(conversation, true, reason: 'humano_assumiu', by: human_name(message))
        Crm::ResponderPause.schedule_resume(conversation, cfg, 'responder_resume_after_human_minutes')
      end
    end
  rescue StandardError => e
    Rails.logger.error "[CrmListener] respondedores: #{e.message}"
  end

  DEFAULT_REPLY_DELAY = 6

  def responder_delay(cfg)
    secs = cfg['reply_delay_seconds'].to_i
    secs = DEFAULT_REPLY_DELAY unless secs.positive?
    secs.clamp(3, 30).seconds
  end

  # agente dono da coluna atual do card (ou do "sem card")
  def responder_owner_for(conversation, agents) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    contact = conversation.contact
    return nil if contact.blank?

    # 📊 item 256: quem recebeu a pesquisa de satisfação há pouco conversa com o
    # Atendente de Pós-operatório (a nota e as outras dúvidas), seja qual for a coluna
    return 'atendente_pos_op' if agents.key?('atendente_pos_op') && Crm::NpsSurvey.recent?(contact)

    stage_id = Crm::Contact.where(contact_id: contact.id).order(:updated_at).last&.stage_id
    agents.each do |key, a|
      return key if stage_id.present? && Array(a['stage_ids']).map(&:to_i).include?(stage_id)
      return key if stage_id.nil? && a['no_card'] == true
    end
    # rubocop:disable Style/CombinableLoops -- de propósito: a COLUNA vence; a cirurgia recente só vale se nenhuma coluna casou
    # 🩺 item 251: a AGENDA também decide — paciente com cirurgia realizada nos
    # últimos N dias (recent_surgery_days) é do Pós-operatório mesmo que o card
    # não esteja na coluna certa (ou não exista)
    agents.each do |key, a|
      days = a['recent_surgery_days'].to_i
      return key if days.positive? && recent_surgery?(conversation.account, contact, days)
    end
    # rubocop:enable Style/CombinableLoops
    nil
  end

  def recent_surgery?(account, contact, days)
    Task.for_patient(account, contact).where(task_type: 'cirurgia', canceled_at: nil)
        .exists?(due_at: days.days.ago..Time.current)
  rescue StandardError
    false
  end

  # no_expiry (23/11): pausa que NÃO religa sozinha (quem assumiu uma urgência clínica)
  def set_responder_pause(conversation, paused, reason: nil, by: nil, no_expiry: false)
    value = paused ? { 'paused' => true, 'reason' => reason, 'by' => by, 'at' => Time.current.iso8601 }.compact : {}
    value['sem_prazo'] = true if paused && no_expiry
    Cevico::AttributeMerge.merge!(conversation) { |attrs| attrs.merge(RESPONDER_STATE_KEY => value) }
  end

  # 🔁 23/11: pausa que a mensagem seguinte da equipe RENOVA — a de quem já
  # assumiu (o prazo recomeça) e a da IA que chamou a equipe (a pessoa
  # respondeu ao pedido: agora é ela quem conduz). Chavinha, teto diário e a
  # pausa sem prazo (urgência) ficam como estão.
  def responder_pause_renewable?(state)
    return false if state['sem_prazo']

    [Crm::ResponderPause::HUMAN, Crm::ResponderPause::HANDOFF].include?(state['reason'])
  end

  # fim da nota de pausa: diz quando a IA volta sozinha (ou como religar à mão)
  def responder_resume_hint(cfg)
    minutes = Crm::ResponderPause.setting(cfg, 'responder_resume_after_human_minutes')
    return 'Ligue de novo pela chavinha no topo da conversa (ou mande 👍).' unless minutes.positive?

    "Volta sozinho #{minutes} min depois da última mensagem da equipe; para deixar desligado, use a chavinha no topo da conversa."
  end

  # item 212: mensagem ENVIADA por uma pessoa da equipe? Tudo o que é
  # automático (agente de IA, robô de follow-up, régua da jornada, lembrete,
  # campanha, formulário disparado por automação — sem remetente ou com uma
  # das marcas) é SISTEMA e não mexe na pausa do Atendente IA.
  def human_outgoing?(message)
    return false unless message.message_type == 'outgoing'
    return false unless message.sender.is_a?(User)

    attrs = message.additional_attributes || {}
    # 📨 23/11: MODELO do WhatsApp (confirmação de cirurgia, dados da cirurgia…)
    # é disparo, não conversa: sai pela API em nome de um usuário (ou pela
    # tela) só com template_params, sem as marcas de robô. Não é "humano assumiu".
    return false if attrs['template_params'].present? || attrs[:template_params].present?

    AUTOMATED_MARKS.none? { |k| attrs[k].present? }
  end

  def human_name(message)
    message.sender&.name.presence || 'o atendimento humano'
  end

  def set_instagram_pause(conversation, paused, reason: nil)
    value = paused ? { 'paused' => true, 'reason' => reason, 'at' => Time.current.iso8601 }.compact : {}
    # merge atômico: não atropela o estado do follow-up gravado em paralelo
    Cevico::AttributeMerge.merge!(conversation) { |attrs| attrs.merge('cevico_atendente_ia' => value) }
  end

  def note_instagram(conversation, content)
    conversation.messages.create!(
      account_id: conversation.account_id, inbox_id: conversation.inbox_id,
      message_type: :activity, private: true, content: content
    )
  end

  # Paciente que JÁ TEM consulta futura na Agenda e ainda não tinha card (ex.:
  # a conversa nasceu do lembrete de véspera) NÃO é "Novo Contato": entra na
  # coluna "ao agendar" do Atendente de Agendamento. Feedback da Vaneide
  # (21/09): esses pacientes caíam em Novos Contatos e a automação da coluna
  # ("mensagem enviada → Envio de Orçamento") os jogava na coluna errada.
  # Sem coluna configurada (ou de outro funil), vale a primeira coluna.
  def entry_stage_for(account, pipeline, contact)
    first = pipeline.stages.order(:position).first
    return first if first.blank?
    return first unless Crm::AppointmentRecorder.future_appointment(account, contact.phone_number, nil, contact)

    booked_id = CrmSetting.find_by(account: account)&.ai_config&.dig('agents', 'atendente_agendamento', 'after_booking_stage_id').to_i
    (booked_id.positive? && pipeline.stages.find_by(id: booked_id)) || first
  rescue StandardError => e
    Rails.logger.warn "[CrmListener] coluna de entrada: #{e.message}"
    first
  end

  # Mensagem AUTOMÁTICA da clínica (lembrete de véspera, régua da jornada,
  # campanha, robô de follow-up, agente de IA) não é "atendente respondeu":
  # não dispara automação de coluna por mensagem ENVIADA — a menos que a
  # automação peça de propósito (action_config.include_automated = true).
  # 23/11: cevico_followup_reativacao (modelo de quem "adiou") também é disparo
  # automático — sem a marca aqui, automação de coluna de "mensagem enviada"
  # disparava como se a equipe tivesse escrito
  AUTOMATED_MARKS = %w[cevico_auto cevico_journey cevico_followup_bot_id cevico_followup_reativacao cevico_ia_agent].freeze
  def automated_outgoing?(automation, message)
    return false unless message.message_type == 'outgoing'
    return false if automation.action_config&.dig('include_automated') == true

    attrs = message.additional_attributes || {}
    AUTOMATED_MARKS.any? { |k| attrs[k].present? }
  end

  def direction_matches?(automation, message)
    direction = automation.action_config&.dig('message_direction').presence || 'incoming'
    direction == 'both' || message.message_type == direction
  end

  # frases-chave: mesma sintaxe do Tratamento de dados (vírgula = OU,
  # "aspas" = frase exata como uma peça só), ignorando acento e caixa
  def content_matches?(automation, message)
    raw = automation.action_config&.dig('message_contains').to_s
    return true if raw.blank?

    terms = Crm::RetroLabelJob.parse_terms(raw)
    return true if terms.empty?

    content = normalize_text(message.content)
    return false if content.blank?

    terms.any? { |term| content.include?(normalize_text(term)) }
  end

  def normalize_text(text)
    ActiveSupport::Inflector.transliterate(text.to_s).downcase
  end

  def throttled?(automation, contact)
    throttle = automation.action_config&.dig('throttle_minutes').to_i
    return false unless throttle.positive?

    return true if Crm::AutomationLog.where(automation: automation, contact_id: contact.id)
                                     .exists?(['fired_at > ?', throttle.minutes.ago])

    # achado #194 da auditoria: o log de disparo só nasce no FIM do job —
    # entre enfileirar e terminar, outra mensagem do paciente enfileirava um
    # segundo disparo da mesma automação. A reserva da marca "já enfileirado"
    # no Redis É a própria checagem (grava só se ainda não existe): quem não
    # consegue a chave está freado — assim duas mensagens chegando no mesmo
    # instante em dois processos não enfileiram duas vezes.
    !reserve_queued_mark(automation, contact, throttle)
  end

  # marca "já enfileirado" por (automação, paciente): vale do enfileirar até
  # o fim da janela (atraso + freio) ou até o job terminar — aí o
  # CrmAutomationFireJob apaga a marca e o log de disparo assume o freio.
  # Devolve true se reservou (ninguém tinha enfileirado antes).
  def reserve_queued_mark(automation, contact, throttle)
    ttl = (automation.delay_minutes.to_i + throttle).minutes.to_i
    Redis::LockManager.new.lock(CrmAutomationFireJob.queued_key(automation.id, contact.id), ttl)
  end
end
