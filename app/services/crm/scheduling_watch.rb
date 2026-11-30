# 🔎 VIGIA DO AGENDAMENTO (item 433, 30/11/2026). Pedido do Guilherme: "a gente
# não pode perder nenhum paciente que quer agendar porque a IA não viu…
# preciso de alguma varredura que garanta que pelo menos foi visto".
#
# O que é: uma varredura (a cada 15 min, Crm::SchedulingWatchJob) das conversas
# das caixas do Atendente de Agendamento em que o paciente QUIS marcar a
# avaliação e terminou sem consulta. Cada conversa assim vira um CASO, com
# motivo e tipo:
#   tipo 'sistema'  a IA pode retomar sozinha (horário recusado, "reservado"
#                   sem gravar, parou a um passo, ficou sem resposta);
#   tipo 'equipe'   precisa de gente (IA negou dia/horário/unidade, pedido que
#                   a clínica não atende, IA pausada, IA chamou e ninguém veio).
#
# Peças:
#   Crm::SchedulingWatch::Detector  regras puras (conversa → caso ou nil)
#   Crm::SchedulingWatch::Round     a rodada de uma conta (registra, fecha, age)
#   Crm::SchedulingWatch::Notifier  aviso por WhatsApp para a responsável (11h e 14h)
#   este módulo                     configuração, carimbo do caso e leitura para a tela
#
# Onde fica guardado (sem migration):
#   conversation.additional_attributes['cevico_vigia_agendamento'] = o caso
#   ai_config['scheduling_watch']        = configuração (desligado por padrão)
#   ai_config['scheduling_watch_state']  = contadores do dia, avisos e registro
#
# Quem NUNCA entra: paciente de parceiro (Oftalmofácil, caixa 12), IA desligada
# de vez, conversa do simulador (caixa 13), celular de teste da equipe, quem já
# tem consulta na Agenda.
module Crm::SchedulingWatch # rubocop:disable Metrics/ModuleLength
  module_function

  TZ = ActiveSupport::TimeZone['America/Sao_Paulo']
  KEY = 'cevico_vigia_agendamento'.freeze
  CONFIG_KEY = 'scheduling_watch'.freeze
  STATE_KEY = 'scheduling_watch_state'.freeze
  AGENT_KEY = 'atendente_agendamento'.freeze
  # nome que aparece na tarefa e nas notas ("Vigia do agendamento abriu a tarefa #…")
  NAME = 'Vigia do agendamento'.freeze

  # motivo → rótulo da tela, tipo padrão e como entra no resumo do aviso
  MOTIVOS = {
    'horario_recusado' => { rotulo: 'Horário recusado pelo sistema', tipo: 'sistema', curto: 'com horário recusado' },
    'reservou_sem_gravar' => { rotulo: 'Prometeu reservar e não gravou', tipo: 'sistema', curto: 'com reserva não gravada' },
    'a_um_passo' => { rotulo: 'Escolheu e ficou a um passo', tipo: 'sistema', curto: 'a um passo de marcar' },
    'sem_resposta' => { rotulo: 'Sem resposta', tipo: 'sistema', curto: 'sem resposta' },
    'negado' => { rotulo: 'Dia, horário ou unidade negados', tipo: 'equipe', curto: 'com dia ou horário negado' },
    'nao_atende' => { rotulo: 'Pedido que a clínica não atende', tipo: 'equipe', curto: 'com pedido fora do atendimento' },
    'pediu_humano' => { rotulo: 'Pediu para falar com uma pessoa', tipo: 'equipe', curto: 'pedindo uma pessoa' }, # 📌 item 434
    # 📡 item 434: casos abertos pelo RADAR do agendamento (veredito da IA, não regra de texto)
    'agendar_agora' => { rotulo: 'Escolheu o horário e não foi gravado', tipo: 'sistema', curto: 'com horário escolhido sem gravar' },
    'retomar' => { rotulo: 'Parou no meio do agendamento', tipo: 'sistema', curto: 'parados no meio do agendamento' },
    'equipe' => { rotulo: 'Precisa de uma pessoa da equipe', tipo: 'equipe', curto: 'esperando uma pessoa da equipe' }
  }.freeze
  # o que o vigia fez com o caso
  ACOES = {
    'aguardando' => 'Aguardando',
    'retomou' => 'IA retomou',
    'tarefa' => 'Abriu tarefa',
    'modelo' => 'Precisa de mensagem modelo',
    'modelo_enviado' => 'Mensagem modelo enviada' # 📡 item 434
  }.freeze
  # ações em que o caso está com GENTE (o aviso às responsáveis conta só estes quando o radar está ligado)
  TEAM_ACTIONS = %w[tarefa modelo].freeze
  OPEN_STATUSES = %w[aberto visto].freeze
  # as fases da jornada (as mesmas dos painéis: agenda_config.panel_owners)
  FASES = {
    'agendamento' => 'Do primeiro contato até a consulta',
    'conducao' => 'Da consulta até a indicação de cirurgia',
    'cirurgia' => 'Da indicação até o fim'
  }.freeze
  FASE_DO_VIGIA = 'agendamento'.freeze

  MODES = %w[lista ativo].freeze
  # chave → [padrão, mínimo, máximo]
  LIMITS = { 'hours' => [72, 6, 168], 'daily_cap' => [15, 0, 100] }.freeze
  DEFAULT_TIMES = %w[11:00 14:00].freeze
  # modelo SUGERIDO na tela do aviso (o dono aprovou o texto em 30/11 e o modelo
  # foi criado na Meta). É só sugestão: nada é enviado enquanto o administrador
  # não escolher a caixa e o modelo na configuração.
  SUGGESTED_TEMPLATE = {
    'name' => 'aviso_equipe_pacientes_aguardando', 'language' => 'pt_BR', 'category' => 'UTILITY',
    'body' => 'Oi, {{1}}! Você tem {{2}} paciente(s) esperando para agendar no Meu Painel: {{3}}. Dá uma olhada quando puder?'
  }.freeze
  LIST_DAYS = 7      # a tela mostra os casos dos últimos 7 dias
  LIST_LIMIT = 300   # teto de linhas lidas para a tela
  EVENTS_CAP = 100   # registro de ações guardado no estado

  # ── configuração ────────────────────────────────────────────────────────
  def config(ai_config)
    raw = (ai_config || {})[CONFIG_KEY]
    raw = {} unless raw.is_a?(Hash)
    {
      'enabled' => raw['enabled'] == true,
      'mode' => MODES.include?(raw['mode']) ? raw['mode'] : 'lista',
      'hours' => limit(raw, 'hours'),
      'daily_cap' => limit(raw, 'daily_cap'),
      'notify' => notify_config(raw['notify'])
    }
  end

  def limit(raw, key)
    default, min, max = LIMITS.fetch(key)
    value = Integer(raw[key].to_s.strip, 10, exception: false)
    value.nil? ? default : value.clamp(min, max)
  end

  # aviso por WhatsApp para a responsável de cada fase
  def notify_config(raw)
    raw = {} unless raw.is_a?(Hash)
    params = raw['template_params'].is_a?(Hash) ? raw['template_params'].slice('name', 'language', 'category') : {}
    {
      'enabled' => raw['enabled'] == true,
      'inbox_id' => raw['inbox_id'].to_i.positive? ? raw['inbox_id'].to_i : nil,
      'template_params' => params['name'].present? ? params : {},
      'message_preview' => raw['message_preview'].to_s.first(1100),
      'times' => clean_times(raw['times']),
      'phases' => FASES.keys.index_with { |fase| phase_config((raw['phases'] || {})[fase]) }
    }
  end

  def phase_config(raw)
    raw = {} unless raw.is_a?(Hash)
    digits = raw['phone'].to_s.delete('^0-9').first(15)
    # digitou só DDD + número (10 ou 11 dígitos), sem o 55: é celular do Brasil.
    # Sem isto "11 97000-9999" virava "+11970009999" e o aviso nunca chegava.
    digits = "55#{digits}" if [10, 11].include?(digits.length)
    { 'name' => raw['name'].to_s.strip.first(40), 'phone' => digits.length >= 10 ? "+#{digits}" : '', 'enabled' => raw['enabled'] == true }
  end

  def clean_times(raw)
    Array(raw).filter_map { |t| clean_time(t) }.uniq.sort.first(4).presence || DEFAULT_TIMES
  end

  # "9:30" → "09:30"; só horários entre 07:00 e 20:59
  def clean_time(text)
    hh, mm = text.to_s.strip.match(/\A(\d{1,2}):(\d{2})\z/)&.captures&.map(&:to_i)
    return nil unless hh&.between?(7, 20) && mm.between?(0, 59)

    format('%<h>02d:%<m>02d', h: hh, m: mm)
  end

  def state(ai_config)
    value = (ai_config || {})[STATE_KEY]
    value.is_a?(Hash) ? value : {}
  end

  # caixas que o vigia olha: as do Atendente de Agendamento, menos as dos
  # parceiros (Oftalmofácil) e a do simulador
  def inbox_ids(account, ai_config)
    ids = Array((ai_config || {}).dig('agents', AGENT_KEY, 'inbox_ids')).map(&:to_i).select(&:positive?)
    ids - Crm::PartnerGuard.partner_inbox_ids(account) - Crm::AgentSimulator.inbox_ids(account)
  end

  def fixed_texts
    [Crm::ResponderAgentJob::SLOT_TAKEN_TEXT, Crm::ResponderAgentJob::MISSING_SLOT_TEXT]
  end

  # ── detecção em cima de uma conversa de verdade ─────────────────────────
  # devolve nil ou { motivo, tipo, rotulo, resumo, desde, msg }
  def detect(conversation, now: Time.current, hours: LIMITS['hours'].first) # rubocop:disable Metrics/CyclomaticComplexity
    return nil if conversation&.contact.blank?

    since = now - hours.hours
    messages = timeline(conversation, since)
    return nil if messages.none? { |m| m.from == :paciente }

    # as regras (baratas) primeiro; só quem virou candidato paga as conferências de banco
    found = Detector.new(messages: messages, now: now, pause: active_pause(conversation)).call
    return nil if found.nil? || excluded?(conversation) || appointment?(conversation, since)

    found
  end

  # quem nunca entra (nem na lista)
  def excluded?(conversation)
    contact = conversation&.contact
    return true if contact.blank?
    return true if Crm::AgentSimulator.simulated?(conversation) || Crm::Journey::TestContact.test_contact?(contact)
    return true if Crm::AiBlock.conversation_blocked?(conversation)

    Crm::PartnerGuard.partner_conversation?(conversation)
  end

  # já tem consulta: futura (a mesma regra dos atendentes) ou marcada para
  # dentro da janela (foi atendido ontem, por exemplo)
  def appointment?(conversation, since)
    contact = conversation.contact
    account = conversation.account
    return true if Crm::AppointmentRecorder.future_appointment(account, contact.phone_number, nil, contact).present?

    Task.for_patient(account, contact).where(task_type: 'consulta', canceled_at: nil).exists?(['due_at > ?', since])
  end

  # motivo da pausa que AINDA vale (pausa com prazo vencido não conta)
  def active_pause(conversation)
    Crm::ResponderPause.active?(conversation) ? (Crm::ResponderPause.state_of(conversation)['reason'].presence || 'pausado') : nil
  end

  # a conversa resumida para o detector (da janela para cá)
  def timeline(conversation, since)
    conversation.messages.where('created_at >= ?', since).where(message_type: %i[incoming outgoing activity])
                .includes(:attachments).reorder(:id).last(400).filter_map { |m| timeline_entry(m) }
  end

  def timeline_entry(message)
    from = author(message)
    return nil if from.nil?

    marks = from == :paciente ? message.attachments.map { |a| Crm::MediaReadingService.transcript_label(a) } : []
    text = [message.content.to_s.strip.presence, marks.presence&.join(' ')].compact.join(' ')
    Detector::Msg.new(id: message.id, from: from, text: text, at: message.created_at)
  end

  # quem falou: paciente, IA, equipe ou nota do sistema que interessa
  def author(message) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    if message.activity?
      return :nota_agendou if message.content.to_s.include?(' agendou: ')
      return :nota_humano if message.content.to_s.include?('pediu ATENDIMENTO HUMANO')

      return nil
    end
    return (message.private? ? nil : :paciente) if message.incoming?

    attrs = message.additional_attributes || {}
    # nota interna escrita à mão por alguém da equipe = a equipe viu
    return (message.sender.is_a?(User) ? :equipe : nil) if message.private?
    return :ia if Crm::ResponderAgentJob::TEXT_AGENT_KEYS.include?(attrs['cevico_ia_agent'].to_s)
    # lembrete, follow-up, campanha, jornada, mensagem modelo: não é conversa
    return nil if attrs['template_params'].present? || CrmListener::AUTOMATED_MARKS.any? { |k| attrs[k].present? }
    # 📌 item 434: texto de rotina da equipe ("salvar meu número") não é atendimento:
    # não encerra o assunto nem conta como "a equipe assumiu"
    return :rotina if Crm::FollowupClosure.routine?(message.content)

    :equipe
  end

  # ── o carimbo do caso na conversa ───────────────────────────────────────
  def stamp(conversation)
    value = (conversation.additional_attributes || {})[KEY]
    value.is_a?(Hash) ? value : {}
  end

  # grava o carimbo sob trava; o bloco recebe o carimbo FRESCO e devolve o
  # novo (ou nil para não mexer). Devolve o que ficou gravado.
  def write_stamp!(conversation)
    saved = nil
    Cevico::AttributeMerge.merge!(conversation) do |attrs|
      current = attrs[KEY].is_a?(Hash) ? attrs[KEY] : {}
      updated = yield(current.deep_dup)
      saved = updated || current
      updated ? attrs.merge(KEY => updated) : attrs
    end
    saved
  end

  def open?(stamp)
    OPEN_STATUSES.include?(stamp['status'])
  end

  # ── ganchos lidos pelo Atendente (retomada) ─────────────────────────────
  # A retomada devolve a conversa ao Crm::ResponderAgentJob com a ÚLTIMA
  # mensagem do paciente. Se a IA já tinha respondido àquela mensagem (foi ela
  # quem falou por último), o "já respondi" do job contaria os balões antigos
  # e calaria a retomada. Este piso diz ao job: só conte balões DEPOIS da
  # retomada. Sem retomada pendente para esta mensagem, devolve 0 (nada muda).
  def resume_floor(conversation, trigger_message_id)
    st = stamp(conversation)
    return 0 unless st['acao'] == 'retomou' && st['msg'].to_i == trigger_message_id.to_i

    st['floor'].to_i
  rescue StandardError
    0
  end

  # retomada pedida e ainda não respondida pela IA?
  def resume_pending?(conversation)
    st = stamp(conversation)
    return false unless st['acao'] == 'retomou' && open?(st) && st['floor'].to_i.positive?

    messages = conversation.messages.where(private: false)
    return false if messages.where(message_type: :incoming).maximum(:id).to_i != st['msg'].to_i

    !messages.where(message_type: :outgoing).exists?(['id > ?', st['floor'].to_i])
  end

  RESUME_LINES = {
    'horario_recusado' => 'o horário que ele escolheu não estava mais livre e o sistema pediu outra escolha; ele não respondeu. ' \
                          'Peça desculpas em meia frase e ofereça 2 horários livres perto do que ele queria (mesmo período e unidade, se houver).',
    'reservou_sem_gravar' => 'você escreveu que o horário ficava reservado, mas NADA foi gravado na Agenda. Se o horário combinado ainda ' \
                             'está na lista e você já tem o que o Roteiro exige, agende agora; se não está mais livre, diga a verdade ' \
                             'e ofereça os 2 mais próximos.',
    'a_um_passo' => 'ele já tinha escolhido o horário (ou respondido sim) e a conversa parou numa pergunta sua. Não pergunte de novo o que ' \
                    'ele já respondeu: se você já tem o que o Roteiro exige e o horário segue livre, agende agora; se falta um dado, ' \
                    'peça só esse dado.',
    'sem_resposta' => 'ele ficou sem resposta. Responda à última mensagem dele e leve ao agendamento com 2 horários reais.'
  }.freeze

  # aviso interno que entra no contexto do modelo na resposta da retomada
  def resume_line(conversation)
    return nil unless resume_pending?(conversation)

    st = stamp(conversation)
    # 📡 item 434: retomada pedida pelo RADAR traz o aviso pronto (de onde retomar, ou o horário que o paciente escolheu)
    detail = st['aviso'].presence || RESUME_LINES[st['motivo']] || RESUME_LINES['sem_resposta']
    who = st['fonte'] == 'radar' ? 'radar' : 'vigia'
    "- ATENÇÃO (#{who} do agendamento): este paciente quis marcar a avaliação e ficou SEM consulta gravada na Agenda. " \
      "O que aconteceu: #{detail} A última fala da conversa pode ser sua: mesmo assim escreva AGORA uma retomada curta " \
      '(1 ou 2 balões), sem se apresentar de novo e sem repetir a mensagem anterior. Ofereça só horários da lista HORÁRIOS ' \
      'DISPONÍVEIS abaixo (no máximo 2). Nunca diga que está reservado, marcado ou confirmado sem agendar de verdade nesta resposta.'
  rescue StandardError => e
    Rails.logger.warn "[#{NAME}] aviso da retomada: #{e.message}"
    nil
  end

  # ── leitura para a tela e para o aviso ──────────────────────────────────
  # conversas com caso registrado nos últimos dias, da mais recente para a mais antiga
  def case_conversations(account, since: LIST_DAYS.days.ago)
    account.conversations.where("(conversations.additional_attributes -> '#{KEY}') IS NOT NULL")
           .where("(conversations.additional_attributes -> '#{KEY}' ->> 'detectado_at') >= ?", since.utc.iso8601)
           .includes(:contact, :inbox).order(last_activity_at: :desc).limit(LIST_LIMIT)
  end

  # casos ainda em aberto (ninguém marcou visto/descartou, sem consulta).
  # team_only (item 434, radar ligado): só o que sobrou para GENTE (caso do tipo
  # equipe, tarefa aberta ou fora das 24 h sem modelo), não o que a IA conduz.
  def open_cases(account, fase: nil, team_only: false) # rubocop:disable Metrics/CyclomaticComplexity
    case_conversations(account).filter_map do |conversation|
      st = stamp(conversation)
      next unless st['status'] == 'aberto' && (fase.nil? || (st['fase'] || FASE_DO_VIGIA) == fase)
      next if team_only && !needs_team?(st)

      st
    end
  end

  def needs_team?(stamp)
    stamp['tipo'] == 'equipe' || TEAM_ACTIONS.include?(stamp['acao'])
  end

  # "3 com horário recusado, 2 sem resposta"
  def summary(stamps)
    stamps.group_by { |st| st['motivo'] }.sort_by { |_m, list| -list.size }.map do |motivo, list|
      "#{list.size} #{MOTIVOS.dig(motivo, :curto) || 'em aberto'}"
    end.join(', ')
  end

  def counts(rows, now: Time.current) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    today = now.in_time_zone(TZ).to_date
    open_rows = rows.select { |r| r[:status] == 'aberto' }
    {
      abertos: open_rows.size,
      abertos_hoje: open_rows.count { |r| r[:detectado_at].present? && Time.zone.parse(r[:detectado_at]).in_time_zone(TZ).to_date == today },
      vistos: rows.count { |r| r[:status] == 'visto' },
      retomados: rows.count { |r| r[:retomada_at].present? },
      agendaram_retomada: rows.count { |r| r[:status] == 'agendou' && r[:retomada_at].present? },
      agendaram: rows.count { |r| r[:status] == 'agendou' },
      expirados: rows.count { |r| r[:status] == 'expirado' },
      tarefas: rows.count { |r| r[:acao] == 'tarefa' },
      precisa_modelo: open_rows.count { |r| r[:acao] == 'modelo' },
      precisa_gente: open_rows.count { |r| r[:precisa_gente] },
      # 🌡️ item 438: temperatura dos casos em aberto (quente → frio)
      quentes: open_rows.count { |r| r[:temperatura] == 'quente' },
      mornos: open_rows.count { |r| r[:temperatura] == 'morno' },
      frios: open_rows.count { |r| r[:temperatura] == 'frio' }
    }
  end

  def row(conversation, now: Time.current) # rubocop:disable Metrics/AbcSize
    st = stamp(conversation)
    # 🌡️ item 438: a temperatura vem da última leitura do radar (IA) quando é recente; senão, da regra
    temp = Temperature.of(stamp: st, radar: Crm::SchedulingRadar.stamp(conversation), now: now)
    {
      conversation_id: conversation.display_id,
      contact_id: conversation.contact_id,
      name: conversation.contact&.name.to_s.presence || 'Paciente',
      inbox: conversation.inbox&.name,
      motivo: st['motivo'], rotulo: MOTIVOS.dig(st['motivo'], :rotulo) || st['motivo'],
      tipo: st['tipo'], resumo: st['resumo'], desde: st['desde'], detectado_at: st['detectado_at'],
      acao: st['acao'], acao_rotulo: ACOES[st['acao']] || st['acao'], acao_at: st['acao_at'], acao_nota: st['acao_nota'],
      retomada_at: st['retomada_at'], task_id: st['task_id'],
      status: st['status'], fechado_motivo: st['fechado_motivo'], visto_por: st['visto_por'], visto_at: st['visto_at'],
      # 📡 item 434: caso aberto pelo radar (veredito da IA) e o que ele faria / por que espera
      fonte: st['fonte'], passada: st['passada'], faria: st['faria'], espera: st['espera'] == true, precisa_gente: needs_team?(st),
      temperatura: temp[:temperatura], temperatura_motivo: temp[:motivo], temperatura_fonte: temp[:fonte],
      # 🧊 item 438: o Meu Painel 3 abre o balão da conversa direto do cartão (precisa da caixa e do canal)
      # e conta o que foi resolvido hoje (precisa de quando o caso fechou)
      inbox_id: conversation.inbox_id, channel_type: conversation.inbox&.channel_type, fechado_at: st['fechado_at']
    }
  end

  # "Visto" / "Descartar" da tela. Devolve o carimbo gravado (ou nil se não há caso).
  def mark!(conversation, status, user:)
    return nil unless %w[visto descartado].include?(status) && stamp(conversation).present?

    write_stamp!(conversation) do |st|
      next nil if st.blank?

      st.merge('status' => status, 'visto_por' => user&.name, 'visto_at' => Time.current.iso8601)
    end
  end

  # ── registro (auditoria) ────────────────────────────────────────────────
  # uma linha no registro do vigia E no registro do Atendente de Agendamento
  # (o que aparece no card do agente, junto de "resgate" e "horario_invalido")
  def log_event!(settings, conversation, type, note)
    event = { 'at' => Time.current.iso8601, 'type' => type, 'conversation_id' => conversation&.display_id,
              'contact' => conversation&.contact&.name.to_s.truncate(40).presence, 'note' => note.to_s.truncate(220) }.compact
    Cevico::SettingMerge.merge!(settings, :ai_config) do |cfg|
      push_event(cfg, STATE_KEY, event, EVENTS_CAP)
      push_event(cfg, "#{AGENT_KEY}_state", event, Crm::ResponderAgentJob::LOG_CAP)
      cfg
    end
  rescue StandardError => e
    Rails.logger.warn "[#{NAME}] registro: #{e.message}"
  end

  # põe o evento no começo da lista `events` da chave, respeitando o teto
  def push_event(cfg, key, event, cap)
    state = cfg[key].is_a?(Hash) ? cfg[key] : {}
    state['events'] = [event] + Array(state['events']).first(cap - 1)
    cfg[key] = state
  end
end
