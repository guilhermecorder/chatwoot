# 🔎 VIGIA DO AGENDAMENTO (item 433): a RODADA de uma conta (a cada 15 min).
#
# 1. FECHA os casos que se resolveram: consulta gravada ('agendou'), alguém da
#    equipe escreveu ('equipe assumiu'), o paciente voltou a conversar, ou o
#    caso ficou velho (saiu do alcance).
# 2. REGISTRA os casos novos (carimbo na conversa + linha no registro).
# 3. No modo 'ativo', AGE em cada caso aberto que ainda está "aguardando":
#    tipo 'sistema' → devolve a conversa ao Atendente de Agendamento com um
#                     aviso interno (retomada). Uma por caso, uma por conversa
#                     a cada 24 h, com teto diário, só entre 8h e 21h, só
#                     dentro da janela de 24 h do WhatsApp e sem pausa ativa;
#    tipo 'equipe'  → uma tarefa no Meu Painel (Crm::HandoffTask), sem duplicar.
#    Fora da janela de 24 h NADA é enviado: o caso fica "precisa de mensagem
#    modelo". No modo 'lista' nada é enviado e nenhuma tarefa é aberta.
#
# Idempotente: cada ação primeiro CARIMBA o caso sob trava (quem carimbou é
# quem age); rodar duas vezes não manda duas mensagens nem abre duas tarefas.
#
# 📡 COM O RADAR DO AGENDAMENTO LIGADO (item 434) as regras de texto ficam em
# REPOUSO: quem abre os casos e decide a ação é a leitura por IA do radar
# (Crm::SchedulingRadar::Pass, nas passadas de horário fixo). Esta rodada
# continua a cada 15 min só para (a) FECHAR os casos que se resolveram (consulta
# gravada, equipe assumiu, paciente voltou, saiu do alcance), (b) contar quem
# agendou depois da retomada e (c) conferir, 30 min depois, se a retomada pedida
# pelo radar saiu (se não saiu, vira tarefa). Caso aberto pelas regras antes de
# o radar ser ligado continua sendo fechado pelas regras; nenhum caso novo
# nasce delas e o vigia não inicia ação nenhuma.
class Crm::SchedulingWatch::Round # rubocop:disable Metrics/ClassLength
  W = Crm::SchedulingWatch
  SCAN_LIMIT = 600
  RESUME_HOURS = (8...21)          # retomada só entre 8h e 21h de São Paulo
  WINDOW_MARGIN = 30.minutes       # folga antes de a janela de 24 h do WhatsApp fechar
  QUIET_BEFORE_RESUME = 20.minutes # não empilha em cima de uma mensagem que acabou de sair
  RESUME_GAP = 24.hours            # no máximo uma retomada por conversa a cada 24 h
  RESUME_CHECK = 30.minutes        # a IA não escreveu depois da retomada? vira tarefa
  TASK_CAP = 30                    # teto de tarefas abertas pelo vigia por dia

  def initialize(settings, now: Time.current)
    @settings = settings
    @account = settings.account
    @now = now
    @ai_config = settings.ai_config || {}
    @cfg = W.config(@ai_config)
    @radar = Crm::SchedulingRadar.config(@ai_config)
    @result = { 'olhadas' => 0, 'novos' => 0, 'fechados' => 0, 'retomadas' => 0, 'tarefas' => 0, 'modelo' => 0 }
  end

  def call
    return @result unless @cfg['enabled'] || radar_on?

    seen = rules? ? scan_recent : []
    close_leftovers(seen)
    save_last_run
    @result
  end

  private

  def active?
    @cfg['mode'] == 'ativo'
  end

  # 📡 item 434: com o radar ligado, as regras de texto não abrem caso nem agem
  def radar_on?
    @radar['enabled']
  end

  def rules?
    @cfg['enabled'] && !radar_on?
  end

  def radar_case?(stamp)
    stamp['fonte'] == 'radar'
  end

  # alcance da rodada em horas (com o radar ligado vale o maior dos dois)
  def reach_hours
    radar_on? ? [@cfg['hours'], @radar['days'] * 24].max : @cfg['hours']
  end

  def inbox_ids
    @inbox_ids ||= W.inbox_ids(@account, @ai_config)
  end

  # conversas das caixas do Atendente de Agendamento com movimento no alcance
  def scan_recent
    return [] if inbox_ids.empty?

    since = @now - reach_hours.hours
    scope = @account.conversations.where(inbox_id: inbox_ids).where('last_activity_at >= ?', since)
                    .includes(:contact).order(last_activity_at: :desc).limit(SCAN_LIMIT)
    scope.map do |conversation|
      check(conversation)
      conversation.id
    end
  end

  # casos abertos que saíram do alcance da varredura (conversa parada há mais
  # tempo que o alcance, ou caixa tirada do atendente): confere e fecha
  # Com as regras em repouso (radar ligado) não há varredura: a rodada só
  # passa pelos casos já registrados (abertos, e os fechados dos últimos dias
  # para contar quem agendou depois da retomada).
  def close_leftovers(seen)
    W.case_conversations(@account, since: 30.days.ago).each do |conversation|
      next if seen.include?(conversation.id)
      next if rules? && !W.open?(W.stamp(conversation))

      check(conversation)
    end
  end

  def check(conversation) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    @result['olhadas'] += 1
    st = W.stamp(conversation)
    # regras de texto: sempre com o radar desligado; com ele ligado, só para
    # fechar o caso que as próprias regras abriram antes
    by_rules = rules? || (@cfg['enabled'] && W.open?(st) && !radar_case?(st))
    found = by_rules ? W.detect(conversation, now: @now, hours: @cfg['hours']) : nil
    if W.open?(st)
      return if settle(conversation, st, found)
    elsif rules? && found && !same_case?(st, found)
      open_case!(conversation, found)
    else
      booked_later!(conversation, st)
    end
    st = W.stamp(conversation) # o carimbo pode ter sido trocado acima
    act(conversation, st) if st['status'] == 'aberto' && acting?(st)
  rescue StandardError => e
    Rails.logger.error "[#{W::NAME}] conversa #{conversation.id}: #{e.message}"
    Crm::CronHealth.failed!('vigia_agendamento', e, account: @account, item: "conversa #{conversation.id}")
  end

  # o paciente respondeu à retomada (o caso fechou como "voltou a conversar")
  # e DEPOIS marcou: conta como "agendou depois da retomada"
  def booked_later!(conversation, stamp)
    return unless stamp['status'] == 'resolvido' && stamp['retomada_at'].present? && booked?(conversation)

    W.write_stamp!(conversation) do |st|
      next nil unless st['status'] == 'resolvido'

      st.merge('status' => 'agendou', 'fechado_at' => @now.utc.iso8601, 'fechado_motivo' => 'agendou depois da retomada')
    end
    W.log_event!(@settings, conversation, 'vigia_agendou', 'agendou depois da retomada')
  end

  # caso já registrado: fecha se resolveu, troca se o paciente escreveu de novo
  # e o problema é outro. Devolve true quando não há mais nada a fazer nele.
  def settle(conversation, stamp, found) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    return close!(conversation, 'agendou', 'consulta gravada na Agenda') if booked?(conversation)
    return close!(conversation, 'resolvido', 'saiu da varredura (parceiro, IA desligada de vez ou teste)') if W.excluded?(conversation)
    return close!(conversation, 'resolvido', 'alguém da equipe assumiu a conversa') if team_after?(conversation, stamp)

    if patient_wrote_after?(conversation, stamp)
      return close!(conversation, 'resolvido', 'o paciente voltou a conversar') if found.nil?

      open_case!(conversation, found, previous: stamp)
      return false
    end
    return close_expired!(conversation, stamp) if expired?(conversation)
    # ainda só registrado (ninguém agiu) e o detector não vê mais problema: fecha.
    # Caso do radar não passa pelas regras: quem o fecha é a próxima leitura da IA.
    return close!(conversation, 'resolvido', 'a conversa andou') if found.nil? && stamp['acao'] == 'aguardando' && !radar_case?(stamp)

    refresh_case!(conversation, stamp, found)
    false
  end

  # mesmo paciente esperando, mas o problema mudou (ex.: estava sem resposta, a
  # IA respondeu e o sistema recusou o horário): atualiza o caso que ainda está só registrado
  def refresh_case!(conversation, stamp, found)
    return if found.nil? || stamp['acao'] != 'aguardando' || found[:motivo] == stamp['motivo']

    W.write_stamp!(conversation) do |st|
      next nil unless W.open?(st) && st['acao'] == 'aguardando'

      st.merge('motivo' => found[:motivo], 'tipo' => found[:tipo], 'resumo' => found[:resumo], 'desde' => found[:desde].utc.iso8601)
    end
    W.log_event!(@settings, conversation, 'vigia_caso', "mudou para #{found[:rotulo]} (#{found[:tipo]}): #{found[:resumo]}")
  end

  def booked?(conversation)
    contact = conversation.contact
    contact.present? && Crm::AppointmentRecorder.future_appointment(@account, contact.phone_number, nil, contact).present?
  end

  # pessoa da equipe escreveu (mensagem ou nota à mão) depois de o caso nascer
  def team_after?(conversation, stamp)
    since = parse(stamp['detectado_at'])
    return false if since.nil?

    conversation.messages.where(message_type: :outgoing).where('created_at > ?', since).any? { |m| W.author(m) == :equipe }
  end

  def patient_wrote_after?(conversation, stamp)
    conversation.messages.where(message_type: :incoming, private: false).maximum(:id).to_i > stamp['msg'].to_i
  end

  # saiu do alcance: se ninguém marcou como visto, fica na lista como "expirado"
  def close_expired!(conversation, stamp)
    return close!(conversation, 'resolvido', 'visto pela equipe; saiu do alcance da varredura') if stamp['status'] == 'visto'
    return close!(conversation, 'resolvido', 'a IA retomou e o paciente não respondeu') if stamp['acao'] == 'retomou'
    return close!(conversation, 'resolvido', 'tarefa aberta para a equipe; saiu do alcance da varredura') if stamp['acao'] == 'tarefa'
    return close!(conversation, 'resolvido', 'mensagem modelo enviada e o paciente não respondeu') if stamp['acao'] == 'modelo_enviado'

    close!(conversation, 'expirado', 'saiu do alcance da varredura sem consulta e sem ninguém ver')
  end

  # a última fala do paciente ficou mais velha que o alcance da varredura
  def expired?(conversation)
    last_in = conversation.messages.where(message_type: :incoming, private: false).maximum(:created_at)
    last_in.nil? || last_in < @now - reach_hours.hours
  end

  # o mesmo caso de antes (mesma última mensagem do paciente)? Caso descartado
  # ou já fechado não reabre enquanto o paciente não escrever de novo.
  def same_case?(stamp, found)
    return false unless stamp.present? && stamp['msg'].to_i == found[:msg].to_i

    # descartado é decisão de gente: não volta. Fechado porque "a conversa
    # andou" e o problema agora é outro (a IA respondeu e deu errado): caso novo.
    stamp['status'] == 'descartado' || stamp['motivo'] == found[:motivo]
  end

  def open_case!(conversation, found, previous: nil)
    now_iso = @now.utc.iso8601
    saved = W.write_stamp!(conversation) do |old|
      keep = (previous || old || {}).slice('retomada_at') # a trava de 24 h entre retomadas atravessa os casos
      keep.merge('motivo' => found[:motivo], 'tipo' => found[:tipo], 'resumo' => found[:resumo], 'fase' => W::FASE_DO_VIGIA,
                 'desde' => found[:desde].utc.iso8601, 'msg' => found[:msg], 'status' => 'aberto', 'acao' => 'aguardando',
                 'detectado_at' => now_iso)
    end
    @result['novos'] += 1
    W.log_event!(@settings, conversation, 'vigia_caso', "#{found[:rotulo]} (#{found[:tipo]}): #{found[:resumo]}")
    saved
  end

  def close!(conversation, status, reason)
    W.write_stamp!(conversation) do |st|
      next nil unless W.open?(st)

      st.merge('status' => status, 'fechado_at' => @now.utc.iso8601, 'fechado_motivo' => reason)
    end
    @result['fechados'] += 1
    W.log_event!(@settings, conversation, "vigia_#{status}", reason) if %w[agendou expirado].include?(status)
    true
  end

  # ── modo ativo ──────────────────────────────────────────────────────────
  # quem age neste caso? Caso do radar: só a conferência da retomada, e só com
  # o radar ATIVO. Caso das regras: o vigia ativo, e só com o radar desligado.
  def acting?(stamp)
    radar_case?(stamp) ? Crm::SchedulingRadar.active?(@ai_config) : (active? && !radar_on?)
  end

  def act(conversation, stamp)
    case stamp['acao']
    when 'aguardando' then first_action(conversation, stamp) unless radar_case?(stamp)
    when 'retomou' then check_resume(conversation, stamp)
    end
  end

  def first_action(conversation, stamp)
    return open_task!(conversation, stamp) if stamp['tipo'] == 'equipe'

    blocker = resume_blocker(conversation, stamp)
    case blocker
    when nil then resume!(conversation, stamp)
    when :modelo then need_template!(conversation)
    when :equipe then open_task!(conversation, stamp, extra: 'A IA não pode retomar esta conversa sozinha.')
    end
    # :esperar → fica "aguardando" e a próxima rodada tenta de novo
  end

  # nil = pode retomar · :modelo = fora da janela de 24 h · :equipe = a IA não
  # atende esta conversa (vira tarefa) · :esperar = ainda não é hora
  def resume_blocker(conversation, stamp) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    return :modelo unless inside_whatsapp_window?(conversation)
    return :equipe unless conversation.open?
    return :equipe if Crm::ResponderPause.active?(conversation, @ai_config)
    return :equipe unless owned_by_scheduler?(conversation)
    return :esperar unless agent_live?
    return :esperar unless RESUME_HOURS.cover?(@now.in_time_zone(W::TZ).hour)
    return :esperar if recent_outgoing?(conversation)
    return :esperar if Redis::LockManager.new.locked?(format(Crm::ResponderAgentJob::LOCK_KEY, id: conversation.id))

    last = parse(stamp['retomada_at'])
    return :equipe if last && last > @now - RESUME_GAP # já houve retomada nas últimas 24 h: agora é com gente

    nil
  end

  def inside_whatsapp_window?(conversation)
    last_in = conversation.messages.where(message_type: :incoming, private: false).maximum(:created_at)
    last_in.present? && last_in > @now - 24.hours + WINDOW_MARGIN && conversation.can_reply?
  end

  def agent_cfg
    @agent_cfg ||= @ai_config.dig('agents', W::AGENT_KEY) || {}
  end

  def agent_live?
    agent_cfg['enabled'] == true && Crm::ResponderAgentJob.live_mode?(agent_cfg)
  end

  # a coluna do paciente é do Atendente de Agendamento? (a mesma regra do CrmListener)
  def owned_by_scheduler?(conversation)
    CrmListener.instance.send(:responder_owner_for, conversation, { W::AGENT_KEY => agent_cfg }) == W::AGENT_KEY
  end

  def recent_outgoing?(conversation)
    conversation.messages.where(message_type: :outgoing, private: false).exists?(['created_at > ?', @now - QUIET_BEFORE_RESUME])
  end

  # devolve a conversa ao Atendente de Agendamento (uma vez só por caso)
  def resume!(conversation, stamp)
    return unless take_ticket!('retomadas', @cfg['daily_cap'])

    floor = conversation.messages.maximum(:id).to_i
    claimed = claim!(conversation, stamp, 'retomou', { 'floor' => floor, 'retomada_at' => @now.utc.iso8601 })
    return give_back_ticket!('retomadas') unless claimed

    note!(conversation, "🔎 #{W::NAME}: #{W::MOTIVOS.dig(stamp['motivo'], :rotulo)}. Devolvi a conversa ao Atendente de Agendamento " \
                        'para retomar com horários reais da Agenda (uma vez só).')
    Crm::ResponderAgentJob.perform_later(conversation.id, stamp['msg'].to_i, W::AGENT_KEY)
    @result['retomadas'] += 1
    W.log_event!(@settings, conversation, 'vigia_retomada', "#{W::MOTIVOS.dig(stamp['motivo'], :rotulo)}: devolvi ao agente para retomar")
  end

  # a retomada foi pedida e a IA não escreveu (janela fechou, agente saiu do
  # ar, motor falhou): depois de 30 min o caso vira tarefa para a equipe
  def check_resume(conversation, stamp)
    asked = parse(stamp['retomada_at'])
    return if asked.nil? || asked > @now - RESUME_CHECK || stamp['task_id'].present?
    return if conversation.messages.where(message_type: :outgoing, private: false).exists?(['id > ?', stamp['floor'].to_i])

    open_task!(conversation, stamp, from: 'retomou', extra: 'A IA foi chamada para retomar e não escreveu.')
  end

  def need_template!(conversation)
    stamp = W.stamp(conversation)
    return unless claim!(conversation, stamp, 'modelo', { 'acao_nota' => 'fora da janela de 24 h do WhatsApp: só mensagem modelo chega' })

    @result['modelo'] += 1
    W.log_event!(@settings, conversation, 'vigia_modelo', 'fora da janela de 24 h: nada enviado; precisa de mensagem modelo')
  end

  # uma tarefa por caso no Meu Painel (Crm::HandoffTask já junta na tarefa
  # aberta do paciente, se houver)
  def open_task!(conversation, stamp, from: 'aguardando', extra: nil)
    return unless take_ticket!('tarefas', TASK_CAP)
    return give_back_ticket!('tarefas') unless claim!(conversation, stamp, 'tarefa', {}, from: from)

    label = W::MOTIVOS.dig(stamp['motivo'], :rotulo)
    window = inside_whatsapp_window?(conversation) ? nil : 'Fora da janela de 24 h do WhatsApp: para falar com ele, só com mensagem modelo.'
    outcome = create_task(conversation, stamp, label, [extra, window], from)
    W.write_stamp!(conversation) { |st| st.merge('task_id' => outcome[:task].id, 'acao_nota' => [extra, window].compact.join(' ').presence) }
    @result['tarefas'] += 1
    W.log_event!(@settings, conversation, 'vigia_tarefa', "#{label}: tarefa ##{outcome[:task].id} #{outcome[:created] ? 'aberta' : 'complementada'}")
  end

  def create_task(conversation, stamp, label, notes, from)
    Crm::HandoffTask.open!(
      account: @account, contact: conversation.contact, conversation: conversation, agent_key: W::NAME,
      motivo: "Quase agendou: #{label}", urgencia: 'normal',
      detalhes: [stamp['resumo'], *notes, 'O paciente quis marcar a avaliação e ficou sem consulta. Ver a conversa e oferecer um horário.']
                .compact.join("\n")
    )
  rescue StandardError => e
    # a tarefa não nasceu: o caso volta ao que era para a próxima rodada tentar
    W.write_stamp!(conversation) { |st| st['acao'] == 'tarefa' && st['task_id'].blank? ? st.merge('acao' => from) : nil }
    give_back_ticket!('tarefas')
    raise e
  end

  # carimba a ação SOB TRAVA: só passa quem encontrou o caso ainda aberto, na
  # ação esperada e com a mesma mensagem (duas rodadas juntas: uma só age)
  def claim!(conversation, stamp, action, extra = {}, from: 'aguardando')
    won = false
    W.write_stamp!(conversation) do |st|
      won = st['status'] == 'aberto' && st['acao'] == from && st['msg'].to_i == stamp['msg'].to_i
      won ? st.merge(extra).merge('acao' => action, 'acao_at' => @now.utc.iso8601) : nil
    end
    won
  end

  def note!(conversation, content)
    conversation.messages.create!(account_id: conversation.account_id, inbox_id: conversation.inbox_id,
                                  message_type: :activity, private: true, content: content)
  rescue StandardError => e
    Rails.logger.warn "[#{W::NAME}] nota (conversa #{conversation.id}): #{e.message}"
  end

  # ── teto diário (contador do dia no estado, sob a trava do crm_settings) ──
  def take_ticket!(kind, cap)
    return false unless cap.to_i.positive?

    taken = false
    update_day do |day|
      taken = day[kind].to_i < cap.to_i
      day[kind] = day[kind].to_i + 1 if taken
    end
    taken
  end

  def give_back_ticket!(kind)
    update_day { |day| day[kind] = [day[kind].to_i - 1, 0].max }
    nil
  end

  def update_day
    today = @now.in_time_zone(W::TZ).to_date.to_s
    Cevico::SettingMerge.merge_key!(@settings, :ai_config, W::STATE_KEY) do |state|
      days = state['days'].is_a?(Hash) ? state['days'] : {}
      day = days[today] || {}
      yield(day)
      state['days'] = days.merge(today => day).sort.last(14).to_h
      state
    end
  end

  def save_last_run
    summary = @result.merge('at' => @now.utc.iso8601, 'mode' => @cfg['mode'])
    Cevico::SettingMerge.merge_key!(@settings, :ai_config, W::STATE_KEY) do |state|
      state['last_run'] = summary
      state
    end
  end

  def parse(value)
    value.present? ? Time.zone.parse(value.to_s) : nil
  rescue ArgumentError, TypeError
    nil
  end
end
