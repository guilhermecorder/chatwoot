# 📡 RADAR DO AGENDAMENTO (item 434): a PASSADA de uma conta.
#
# 1. Junta as conversas das colunas do radar (caixas do Atendente de
#    Agendamento) em que o paciente falou dentro do alcance. Uma por paciente.
# 2. Cercas, sem gastar IA: parceiro, simulador, celular de teste, IA desligada
#    de vez, quem já tem consulta, etiqueta de parada, conversa andando (acabou
#    de receber mensagem), equipe conduzindo (pessoa falou há pouco ou pausa de
#    quem assumiu).
# 3. LÊ com a IA só o que mudou desde a última leitura (a "impressão digital" é
#    a última fala do paciente + a última fala de atendimento). Conversa igual
#    reaproveita o veredito guardado, sem custo.
# 4. Abre, atualiza ou fecha o caso na lista "Quase agendou" (o mesmo carimbo
#    do vigia, com a marca fonte = radar).
# 5. No modo ATIVO faz UMA ação por paciente; no modo SOMBRA só registra o que
#    faria. Nada é enviado nem gravado na sombra.
#
# O que cada veredito faz no modo ativo:
#   agendar_agora  devolve a conversa ao Atendente de Agendamento com o dia, a
#                  hora e a unidade que o paciente escolheu: quem grava é o
#                  MESMO caminho de sempre (trava da vaga, conferência,
#                  Crm::AppointmentRecorder, "Deu certo" só depois de gravar).
#                  Horário já ocupado: o Atendente oferece os 2 mais próximos.
#   retomar        dentro das 24 h do WhatsApp: devolve ao Atendente com o aviso
#                  "de onde retomar"; fora: mensagem modelo da caixa, no máximo
#                  uma por conversa a cada N dias.
#   encerrar       grava a leitura do follow-up (recusou, com a etiqueta
#                  perda_sem_interesse quando a recusa é clara; senão encerrada).
#   adiou          grava a leitura "adiada" com a data da chamada de volta.
#   equipe         abre ou complementa UMA tarefa no Meu Painel.
#   nada           nada.
#
# Idempotente: cada ação primeiro carimba a conversa SOB TRAVA para aquela
# situação (quem carimbou é quem age). Rodar a mesma passada duas vezes, ou
# duas passadas juntas, não manda duas mensagens, não devolve duas vezes a
# conversa e não abre duas tarefas. A passada inteira também é única por
# horário (marca no estado antes de começar).
class Crm::SchedulingRadar::Pass # rubocop:disable Metrics/ClassLength
  R = Crm::SchedulingRadar
  W = Crm::SchedulingWatch
  WINDOW_MARGIN = 30.minutes # folga antes de a janela de 24 h do WhatsApp fechar
  COUNTERS = %w[candidatas lidas ja_lidas agendar retomadas modelos encerradas adiadas equipe sem_acao aguardando erros].freeze
  SCORE_OF = { 'agendar' => 'agendar', 'retomou' => 'retomadas', 'modelo' => 'modelos', 'encerrou' => 'encerradas', 'adiou' => 'adiadas',
               'tarefa' => 'equipe', 'nada' => 'sem_acao', 'limite' => 'sem_acao', 'aguardando' => 'aguardando',
               'precisa_modelo' => 'aguardando' }.freeze
  BOOKING_CAP_NOTE = 'Teto diário de agendamentos pelo radar atingido: o paciente escolheu o horário, gravar à mão.'.freeze
  Outcome = Struct.new(:acao, :nota, :exec, :final, :data, keyword_init: true)

  attr_reader :score

  def initialize(settings, slot:, now: Time.current)
    @settings = settings
    @account = settings.account
    @slot = slot.to_s
    @now = now
    @ai_config = settings.ai_config || {}
    @cfg = R.config(@ai_config)
    @score = COUNTERS.index_with { 0 }.merge('puladas' => Hash.new(0), 'custo' => 0.0)
    @reads = 0
    @templates = Hash.new(0)
  end

  # devolve o placar da passada, ou nil quando não rodou (radar desligado ou
  # este horário já foi feito)
  def call
    return nil unless @cfg['enabled'] && claim_pass!

    begin
      candidates.each { |conversation| process(conversation) }
      finish!('ok')
    rescue StandardError => e
      finish!('erro', e.message)
      raise
    end
    @score
  end

  private

  def active?
    @cfg['mode'] == 'ativo'
  end

  def local
    @local ||= @now.in_time_zone(R::TZ)
  end

  def reach
    @reach ||= @now - @cfg['days'].days
  end

  def agent_cfg
    @agent_cfg ||= R.agent_config(@ai_config)
  end

  # ── a marca da passada (uma por horário) ────────────────────────────────
  def claim_pass!
    won = false
    Cevico::SettingMerge.merge_key!(@settings, :ai_config, R::STATE_KEY) do |state|
      passes = state['passes'].is_a?(Hash) ? state['passes'] : {}
      won = passes[@slot].blank?
      passes = passes.merge(@slot => { 'status' => 'rodando', 'mode' => @cfg['mode'], 'started_at' => @now.utc.iso8601 }) if won
      state.merge('passes' => passes.sort_by { |_slot, entry| entry['started_at'].to_s }.last(R::PASSES_KEPT).to_h)
    end
    won
  end

  def finish!(status, error = nil)
    entry = @score.except('puladas').merge('puladas' => @score['puladas'].to_h, 'custo' => @score['custo'].round(4), 'status' => status,
                                           'mode' => @cfg['mode'], 'started_at' => @now.utc.iso8601,
                                           'finished_at' => Time.current.utc.iso8601, 'erro' => error&.truncate(160)).compact
    Cevico::SettingMerge.merge_key!(@settings, :ai_config, R::STATE_KEY) do |state|
      passes = state['passes'].is_a?(Hash) ? state['passes'] : {}
      state.merge('passes' => passes.merge(@slot => entry))
    end
  end

  # ── quem entra ──────────────────────────────────────────────────────────
  # conversas das caixas do radar com fala do paciente no alcance, uma por
  # paciente, na coluna certa. Primeiro quem está com a janela de 24 h aberta
  # (a que fecha antes vem antes); depois as outras, da mais recente para a mais antiga.
  def candidates # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    inbox_ids = R.inbox_ids(@account, @ai_config)
    return [] if inbox_ids.empty?

    ids = @account.conversations.where(inbox_id: inbox_ids).where('conversations.last_activity_at >= ?', reach)
                  .select('DISTINCT ON (conversations.contact_id) conversations.id')
                  .order('conversations.contact_id, conversations.last_activity_at DESC').map(&:id)
    return [] if ids.empty?

    last_in = Message.unscope(:order).where(conversation_id: ids, message_type: :incoming, private: false)
                     .group(:conversation_id).maximum(:created_at).select { |_id, at| at >= reach }
    rows = Conversation.where(id: last_in.keys).includes(:contact, :inbox).to_a
    stages = Crm::Contact.where(contact_id: rows.filter_map(&:contact_id)).order(:updated_at).pluck(:contact_id, :stage_id).to_h
    rows.select { |c| R.stage_covered?(@cfg, agent_cfg, stages[c.contact_id]) }
        .sort_by { |c| last_in[c.id] > @now - 24.hours ? [0, last_in[c.id].to_f] : [1, -last_in[c.id].to_f] }
  end

  def process(conversation) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    @score['candidatas'] += 1
    return skip('fora_do_radar') if W.excluded?(conversation)
    return skip('ja_tem_consulta') if W.appointment?(conversation, reach)
    return skip('etiqueta_de_parada') if stop_label?(conversation)

    view = R.view(conversation)
    return skip('sem_fala_do_paciente') if view.last_in.nil? || view.last_in.at < reach
    return skip('conversa_andando') if view.last_real_at && view.last_real_at > @now - @cfg['quiet_minutes'].minutes
    return skip('equipe_conduzindo') if team_conducting?(conversation, view)

    stamp = reading_for(conversation, view)
    handle(conversation, view, stamp) if stamp
  rescue StandardError => e
    @score['erros'] += 1
    Rails.logger.error "[#{R::NAME}] conversa #{conversation.id}: #{e.class}: #{e.message}"
    Crm::CronHealth.failed!('vigia_agendamento', e, account: @account, item: "radar conversa #{conversation.id}")
  end

  def skip(reason)
    @score['puladas'][reason] += 1
    nil
  end

  # etiqueta de parada (nao_perturbe, perda_*, as da conta) ou follow-up
  # pausado para o paciente. "Me chama mais pra frente" não barra a leitura.
  def stop_label?(conversation)
    @labels ||= Crm::FollowupBotJob.new
    @labels.send(:stop_label?, @account, conversation, later_ok: true) || @labels.send(:paused_for_patient?, conversation)
  end

  # pessoa da equipe falou há pouco, ou assumiu a conversa (pausa que ainda vale)
  def team_conducting?(conversation, view)
    return true if view.last_team_at && view.last_team_at > @now - @cfg['team_hours'].hours
    return false unless Crm::ResponderPause.active?(conversation, @ai_config)

    [Crm::ResponderPause::HUMAN, Crm::ResponderPause::INDICATION].include?(Crm::ResponderPause.state_of(conversation)['reason'])
  end

  # ── a leitura ───────────────────────────────────────────────────────────
  # devolve o carimbo com o veredito desta situação (lido agora ou reaproveitado)
  def reading_for(conversation, view) # rubocop:disable Metrics/AbcSize
    stamp = R.stamp(conversation)
    if stamp['fp'] == view.fingerprint && stamp['veredito'].present?
      @score['ja_lidas'] += 1
      return stamp
    end
    return skip('fila_de_leitura') if @reads >= @cfg['reads_per_pass']

    @reads += 1
    result = read(conversation, view, stamp)
    # falha passageira do fornecedor (resposta vazia, tempo esgotado): UMA nova tentativa na hora
    result = read(conversation, view, stamp) if result[:error] && !result[:error].to_s.match?(R::Reader::PERMANENT_ERRORS)
    if result[:error]
      @score['erros'] += 1
      Rails.logger.warn "[#{R::NAME}] conversa #{conversation.id} sem leitura: #{result[:error]}"
      return nil
    end
    @score['lidas'] += 1
    @score['custo'] += result['custo'].to_f
    save_reading!(conversation, view, result)
  end

  def read(conversation, view, stamp)
    R::Reader.new(account: @account, transcript: R.transcript(view),
                  patient_texts: view.falas.select { |e| e.who == :paciente }.map(&:text),
                  context: context_lines(conversation, view, stamp), model: @cfg['model'], now: @now).call
  end

  def context_lines(conversation, view, stamp)
    resumes = Array(stamp['retomadas']).select { |r| r['msg'].to_i == view.last_in.id }
    pause = W.active_pause(conversation)
    [
      ("O atendente de IA está PAUSADO nesta conversa (#{pause})." if pause),
      ("O radar JÁ retomou esta conversa #{resumes.size} vez(es) depois da última fala do paciente." if resumes.any?)
    ].compact
  end

  def save_reading!(conversation, view, result) # rubocop:disable Metrics/AbcSize
    detail = result.slice('retomar_de', 'dia', 'hora', 'unidade', 'evidencia', 'motivo', 'recusa_clara', 'voltar_em', 'rebaixado')
    # 🌡️ item 438: temperatura da leitura (quente/morno/frio); fora disso, nil (a lista usa a regra)
    detail['temperatura'] = R::Reader::TEMPERATURAS.include?(result['temperatura'].to_s) ? result['temperatura'].to_s : nil
    R.write_stamp!(conversation) do |old|
      history = old['veredito'].present? ? [old.slice('veredito', 'leitura', 'lido_at', 'passada', 'modo', 'acao', 'feito', 'nota')] : []
      { 'fp' => view.fingerprint, 'msg' => view.last_in.id, 'veredito' => result['veredito'], 'leitura' => result['leitura'],
        'confianca' => result['confianca'], 'detalhe' => detail, 'lido_at' => @now.utc.iso8601, 'passada' => @slot,
        'modo' => @cfg['mode'], 'custo' => result['custo'], 'modelo' => result['modelo'],
        'retomadas' => Array(old['retomadas']).last(10),
        'historico' => (history + Array(old['historico'])).first(R::HISTORY_KEPT) }
    end
  end

  # ── decidir e agir ──────────────────────────────────────────────────────
  def handle(conversation, view, stamp)
    # esta situação já teve ação de verdade (em qualquer modo) ou já foi tratada neste modo: nada a repetir
    return skip('ja_tratada') if stamp['feito_fp'] == view.fingerprint
    return skip('ja_tratada') if stamp['tratada_fp'] == view.fingerprint && stamp['tratada_modo'] == @cfg['mode']

    sync_case!(conversation, view, stamp)
    outcome = plan(conversation, view, stamp)
    outcome = execute(conversation, view, stamp, outcome) if active? && outcome.exec
    return if outcome.nil? # outra passada carimbou primeiro: ela é quem age

    record!(conversation, view, outcome)
  end

  def final(acao, nota = nil)
    Outcome.new(acao: acao, nota: nota, final: true)
  end

  def wait(nota, acao: 'aguardando')
    Outcome.new(acao: acao, nota: nota, final: false)
  end

  def step(exec, acao, nota = nil, data = {})
    Outcome.new(acao: acao, nota: nota, exec: exec, final: true, data: data)
  end

  # o que fazer com esta conversa (só leitura: vale para o ativo e para a sombra)
  def plan(conversation, view, stamp) # rubocop:disable Metrics/CyclomaticComplexity
    kase = W.stamp(conversation)
    if kase['msg'].to_i == view.last_in.id && %w[visto descartado].include?(kase['status'])
      return final('nada', "a equipe marcou este caso como #{kase['status']}")
    end

    detail = stamp['detalhe'] || {}
    case stamp['veredito']
    when 'encerrar' then step(:close, 'encerrou', detail['motivo'])
    when 'adiou' then step(:postpone, 'adiou', "chamar de volta em #{callback_at(view, detail).in_time_zone(R::TZ).strftime('%d/%m')}")
    when 'equipe' then team_plan(detail['motivo'])
    when 'agendar_agora', 'retomar' then resume_plan(conversation, view, stamp)
    else final('nada')
    end
  end

  def team_plan(nota)
    return wait('teto diário de tarefas do radar atingido') if used('tarefas') >= R::TASK_CAP

    step(:task, 'tarefa', nota)
  end

  def resume_plan(conversation, view, stamp) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    # (na sombra nada sai: a auditoria mostra o que faria numa passada de horário normal)
    return wait('fora do horário do radar (8h às 20h)') if active? && !R::HOURS.cover?(local.hour)

    return final('limite', 'retomadas desligadas na configuração (0 por dia)') if @cfg['resumes_per_day'].zero?

    resumes = Array(stamp['retomadas'])
    today = resumes.count { |r| parse(r['at'])&.in_time_zone(R::TZ)&.to_date == local.to_date }
    return wait('já retomou esta conversa hoje') if today >= @cfg['resumes_per_day']
    return template_plan(conversation, resumes) unless inside_window?(conversation, view) && conversation.open?

    # a IA retoma UMA vez por silêncio do paciente; se ele não responder, o
    # passo seguinte é a mensagem modelo, quando a janela de 24 h fechar
    by_ai = resumes.count { |r| r['msg'].to_i == view.last_in.id && r['tipo'] == 'ia' }
    if by_ai >= R::MAX_RESUMES_PER_SILENCE
      return wait('a IA já retomou depois da última fala do paciente e ele não respondeu: fora das 24 h vai a mensagem modelo')
    end

    ai_plan(conversation, stamp)
  end

  # dentro das 24 h: quem fala é o Atendente de Agendamento, no tom do Roteiro
  def ai_plan(conversation, stamp) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    detail = stamp['detalhe'] || {}
    return team_plan('A IA está pausada nesta conversa: alguém precisa retomar.') if Crm::ResponderPause.active?(conversation, @ai_config)
    return team_plan('A coluna do paciente não é do Atendente de Agendamento: alguém precisa retomar.') unless owned_by_scheduler?(conversation)
    return wait('o Atendente de Agendamento não está ao vivo agora') unless agent_live?
    return wait('o Atendente está respondendo esta conversa agora') if busy?(conversation)
    return wait('teto diário de mensagens do radar nesta caixa') if cap_full?('msgs', @cfg['messages_per_inbox'], conversation.inbox_id)
    return step(:resume, 'retomou', detail['retomar_de'], { aviso: resume_line(detail) }) unless stamp['veredito'] == 'agendar_agora'
    return team_plan(BOOKING_CAP_NOTE) if cap_full?('agendar', @cfg['bookings_per_day'])

    free = slot_free?(detail)
    step(:resume, 'agendar', "#{slot_text(detail)} (#{free ? 'horário livre' : 'horário já ocupado: oferecer os 2 mais próximos'})",
         { aviso: booking_line(detail, free), booking: true })
  end

  # fora das 24 h (ou conversa já resolvida): só mensagem modelo chega
  def template_plan(conversation, resumes) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity
    template, why = R.template_for(conversation.inbox, @cfg['template'])
    return wait("fora das 24 h do WhatsApp: #{why}", acao: 'precisa_modelo') if template.nil?

    last = resumes.select { |r| r['tipo'] == 'modelo' }.filter_map { |r| parse(r['at']) }.max
    if last && last > @now - @cfg['template_days'].days
      return final('limite',
                   "já recebeu a mensagem modelo em #{last.in_time_zone(R::TZ).strftime('%d/%m')}: uma a cada #{@cfg['template_days']} dias")
    end
    return wait('ritmo: mensagens modelo desta caixa nesta passada') if @templates[conversation.inbox_id] >= @cfg['templates_per_pass']
    return wait('teto diário de mensagens do radar nesta caixa') if cap_full?('msgs', @cfg['messages_per_inbox'], conversation.inbox_id)

    @templates[conversation.inbox_id] += 1
    step(:template, 'modelo', "modelo #{template['name']} (fora das 24 h do WhatsApp)", { template: template })
  end

  def inside_window?(conversation, view)
    view.last_in.at > @now - 24.hours + WINDOW_MARGIN && conversation.can_reply?
  end

  def agent_live?
    agent_cfg['enabled'] == true && Crm::ResponderAgentJob.live_mode?(agent_cfg)
  end

  def owned_by_scheduler?(conversation)
    CrmListener.instance.send(:responder_owner_for, conversation, { W::AGENT_KEY => agent_cfg }) == W::AGENT_KEY
  end

  def busy?(conversation)
    Redis::LockManager.new.locked?(format(Crm::ResponderAgentJob::LOCK_KEY, id: conversation.id))
  end

  def slot_free?(detail)
    Crm::AgendaSlots.slot_available?(@account, date: Date.iso8601(detail['dia']), time: detail['hora'], unit: detail['unidade'])
  rescue StandardError
    false
  end

  def slot_text(detail)
    unit = Crm::AgendaSlots::UNIT_LABELS[detail['unidade']] || detail['unidade']
    "#{Date.iso8601(detail['dia']).strftime('%d/%m')} às #{detail['hora']} · #{unit}"
  end

  # avisos internos que entram no contexto do Atendente na resposta da retomada
  def resume_line(detail)
    "o radar do agendamento leu a conversa inteira. De onde retomar: #{detail['retomar_de']}"
  end

  def booking_line(detail, free)
    base = "o radar do agendamento leu a conversa e viu que o paciente JÁ ESCOLHEU #{slot_text(detail)} " \
           "(fala dele: \"#{detail['evidencia']}\") e a consulta NÃO foi gravada. "
    unless free
      return "#{base}Esse horário NÃO está mais livre: diga a verdade em meia frase e ofereça os 2 horários livres mais próximos " \
             '(mesma unidade e mesmo período, se houver).'
    end

    "#{base}O horário está LIVRE agora. Confira na conversa se foi isso mesmo que ele escolheu. Se foi e você já tem o que o Roteiro " \
      'exige para agendar, AGENDE AGORA nesta resposta, sem perguntar de novo o que ele já respondeu. Se falta um dado, peça só esse ' \
      'dado. Se ele não escolheu de fato, não agende: ofereça 2 horários.'
  end

  # quando chamar de volta quem adiou: a data que ele deu (9h de São Paulo) ou o
  # prazo padrão da reativação contado da última fala dele; nunca antes de amanhã
  def callback_at(view, detail)
    given = detail['voltar_em'].presence && R::TZ.parse("#{detail['voltar_em']} 09:00")
    days = (@settings.agenda_config || {}).dig('followup_smart', 'reativacao', 'dias').to_i
    days = 7 unless days.between?(1, 60)
    [given || (view.last_in.at + days.days), @now + 1.day].max
  end

  # ── executar (só no modo ativo) ─────────────────────────────────────────
  # devolve o desfecho que ficou valendo, ou nil se outra passada agiu primeiro
  def execute(conversation, view, stamp, outcome)
    case outcome.exec
    when :resume then resume!(conversation, view, stamp, outcome)
    when :template then template!(conversation, view, outcome)
    when :task then task!(conversation, view, stamp, outcome)
    when :close then close!(conversation, view, stamp, outcome)
    when :postpone then postpone!(conversation, view, stamp, outcome)
    end
  end

  # carimba a ação SOB TRAVA para esta situação: só passa quem ainda não tratou
  def claim!(conversation, view, outcome, resume: nil)
    won = false
    R.write_stamp!(conversation) do |st|
      won = st['fp'] == view.fingerprint && st['feito_fp'] != view.fingerprint
      next nil unless won

      st['retomadas'] = (Array(st['retomadas']) + [{ 'at' => @now.utc.iso8601, 'msg' => view.last_in.id, 'tipo' => resume }]).last(10) if resume
      st.merge('feito_fp' => view.fingerprint, 'tratada_fp' => view.fingerprint, 'tratada_modo' => 'ativo', 'acao' => outcome.acao, 'feito' => true,
               'acao_at' => @now.utc.iso8601, 'nota' => outcome.nota.to_s.truncate(240).presence)
    end
    won
  end

  # a ação não saiu: devolve o carimbo para a próxima passada tentar
  def unclaim!(conversation, view, resume: false)
    R.write_stamp!(conversation) do |st|
      next nil unless st['feito_fp'] == view.fingerprint

      st['retomadas'] = Array(st['retomadas'])[0...-1] if resume
      st.except('feito_fp', 'tratada_fp', 'tratada_modo').merge('feito' => false)
    end
  end

  # devolve a conversa ao Atendente de Agendamento (retomar ou agendar)
  def resume!(conversation, view, stamp, outcome) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity, Metrics/MethodLength
    booking = outcome.data[:booking] == true
    return wait('teto diário de mensagens do radar nesta caixa') unless take!('msgs', @cfg['messages_per_inbox'], conversation.inbox_id)

    if booking && !take!('agendar', @cfg['bookings_per_day'])
      give_back!('msgs', conversation.inbox_id)
      return team_fallback(conversation, view, stamp, BOOKING_CAP_NOTE)
    end
    unless claim!(conversation, view, outcome, resume: 'ia')
      give_back!('msgs', conversation.inbox_id)
      give_back!('agendar') if booking
      return nil
    end

    floor = conversation.messages.maximum(:id).to_i
    W.write_stamp!(conversation) do |kase|
      next nil unless W.open?(kase) && kase['fonte'] == 'radar'

      kase.merge('acao' => 'retomou', 'acao_at' => @now.utc.iso8601, 'retomada_at' => @now.utc.iso8601, 'floor' => floor,
                 'msg' => view.last_in.id, 'aviso' => outcome.data[:aviso], 'acao_nota' => outcome.nota.to_s.truncate(200).presence)
    end
    # a leitura do radar vale para os robôs: esta conversa está ABERTA (ninguém a trata como adiada/encerrada)
    Crm::FollowupClosure.record!(conversation, reading(conversation, 'aberta', stamp['leitura']))
    what = booking ? "agendar #{slot_text(stamp['detalhe'])}" : 'retomar de onde parou'
    note!(conversation, "📡 #{R::NAME}: #{stamp['leitura']} Devolvi a conversa ao Atendente de Agendamento para #{what} (uma vez).")
    Crm::ResponderAgentJob.perform_later(conversation.id, view.last_in.id, W::AGENT_KEY)
    R.log_event!(@settings, conversation, booking ? 'radar_agendar' : 'radar_retomada', "#{stamp['leitura']} → #{what}")
    outcome
  rescue StandardError => e
    unclaim!(conversation, view, resume: true)
    raise e
  end

  # a IA não pode agir (teto): vira tarefa para a equipe na mesma passada
  def team_fallback(conversation, view, stamp, nota)
    plan = team_plan(nota)
    plan.exec ? task!(conversation, view, stamp, plan) : plan
  end

  def template!(conversation, view, outcome) # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
    return wait('teto diário de mensagens do radar nesta caixa') unless take!('msgs', @cfg['messages_per_inbox'], conversation.inbox_id)

    unless claim!(conversation, view, outcome, resume: 'modelo')
      give_back!('msgs', conversation.inbox_id)
      return nil
    end

    template = outcome.data[:template]
    name = first_name(conversation.contact)
    values = template['vars'].include?('1') ? { '1' => name } : {}
    params = template.slice('name', 'language', 'category').merge('processed_params' => { 'body' => values })
    message = conversation.messages.create!(
      account_id: conversation.account_id, inbox_id: conversation.inbox_id, message_type: :outgoing,
      content: template['body'].gsub(/\{\{\s*1\s*\}\}/, name),
      additional_attributes: { R::MESSAGE_MARK => true, 'cevico_auto' => R::AGENT_KEY, 'template_params' => params }
    )
    W.write_stamp!(conversation) do |kase|
      if W.open?(kase) && kase['fonte'] == 'radar'
        kase.merge('acao' => 'modelo_enviado', 'acao_at' => @now.utc.iso8601,
                   'acao_nota' => outcome.nota)
      end
    end
    R.log_event!(@settings, conversation, 'radar_modelo', "#{outcome.nota} (mensagem #{message.id})")
    outcome
  rescue StandardError => e
    unclaim!(conversation, view, resume: true)
    give_back!('msgs', conversation.inbox_id)
    raise e
  end

  # o nome que vai no {{1}} (a mesma limpeza das mensagens modelo do follow-up)
  def first_name(contact)
    @labels ||= Crm::FollowupBotJob.new
    @labels.send(:sanitized_first_name, contact).presence || Crm::FollowupBotJob::TEMPLATE_NAME_FALLBACK
  end

  def task!(conversation, view, stamp, outcome) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity, Metrics/MethodLength
    return wait('teto diário de tarefas do radar atingido') unless take!('tarefas', R::TASK_CAP)

    unless claim!(conversation, view, outcome)
      give_back!('tarefas')
      return nil
    end

    window = inside_window?(conversation, view) ? nil : 'Fora das 24 h do WhatsApp: para falar com ele, só com mensagem modelo.'
    result = Crm::HandoffTask.open!(
      account: @account, contact: conversation.contact, conversation: conversation, agent_key: R::NAME,
      motivo: "Radar: #{outcome.nota.presence || stamp['leitura']}".truncate(120), urgencia: 'normal',
      detalhes: [stamp['leitura'], window, 'O paciente quis marcar a avaliação e ficou sem consulta. Ver a conversa e conduzir.'].compact.join("\n")
    )
    W.write_stamp!(conversation) do |kase|
      next nil unless W.open?(kase) && kase['fonte'] == 'radar'

      kase.merge('acao' => 'tarefa', 'tipo' => 'equipe', 'acao_at' => @now.utc.iso8601, 'task_id' => result[:task].id,
                 'acao_nota' => [outcome.nota, window].compact.join(' ').truncate(200).presence)
    end
    R.log_event!(@settings, conversation, 'radar_tarefa',
                 "tarefa ##{result[:task].id} #{result[:created] ? 'aberta' : 'complementada'}: #{outcome.nota}")
    outcome
  rescue StandardError => e
    unclaim!(conversation, view)
    give_back!('tarefas')
    raise e
  end

  # "realmente finaliza": os robôs de follow-up param; sem mensagem ao paciente
  def close!(conversation, view, stamp, outcome)
    return nil unless claim!(conversation, view, outcome)

    refused = stamp.dig('detalhe', 'recusa_clara') == true
    reason = outcome.nota.presence || stamp['leitura']
    Crm::FollowupClosure.record!(conversation, reading(conversation, refused ? 'recusou' : 'encerrada', reason))
    if refused
      Crm::FollowupClosure.apply_refusal!(conversation, reason) # etiqueta perda_sem_interesse + nota para a equipe
    else
      note!(conversation, "📡 #{R::NAME}: conversa encerrada (#{reason.to_s.truncate(100)}). Os lembretes automáticos desta conversa param.")
    end
    R.log_event!(@settings, conversation, 'radar_encerrou', reason)
    outcome
  rescue StandardError => e
    unclaim!(conversation, view)
    raise e
  end

  # anota a chamada de volta (quem envia, no dia, é a reativação do follow-up)
  def postpone!(conversation, view, stamp, outcome) # rubocop:disable Metrics/AbcSize,Metrics/CyclomaticComplexity
    return nil unless claim!(conversation, view, outcome)

    stored = Crm::FollowupClosure.stored(conversation)
    if same_postponement?(conversation, stored)
      # o follow-up já tinha anotado este mesmo adiamento: a data dele continua valendo (nada de segunda chamada)
      kept = "já estava anotado: chamar de volta em #{parse(stored['reativar_em'])&.in_time_zone(R::TZ)&.strftime('%d/%m')}"
      R.write_stamp!(conversation) { |st| st.merge('nota' => kept) }
      return Outcome.new(acao: 'adiou', nota: kept, exec: :postpone, final: true)
    end

    detail = stamp['detalhe'] || {}
    at = callback_at(view, detail)
    # 🔁 item 437: com data dita, a chamada de volta usa a mensagem "você me pediu para te chamar em <mês>"
    asked = detail['voltar_em'].presence
    extra = asked ? { 'tipo' => 'data', 'voltar_em' => asked } : { 'tipo' => 'pensar' }
    Crm::FollowupClosure.record!(conversation, reading(conversation, 'adiada', stamp['leitura']).merge('reativar_em' => at.iso8601).merge(extra))
    note!(conversation, "📡 #{R::NAME}: o paciente pediu um tempo. Chamada de volta anotada para #{at.in_time_zone(R::TZ).strftime('%d/%m')} " \
                        '(mensagem modelo da reativação). Até lá nenhum robô cutuca.')
    R.log_event!(@settings, conversation, 'radar_adiou', outcome.nota)
    outcome
  rescue StandardError => e
    unclaim!(conversation, view)
    raise e
  end

  # adiamento já anotado e o paciente não falou depois dele
  def same_postponement?(conversation, stored)
    return false unless stored['situacao'] == 'adiada' && stored['reativar_em'].present?

    at = parse(stored['at'])
    at.present? && !conversation.messages.where(message_type: :incoming, private: false).exists?(['created_at > ?', at])
  end

  # o registro que os robôs de follow-up leem (Crm::FollowupClosure)
  def reading(conversation, situacao, motivo)
    { 'key' => Crm::FollowupClosure.last_clinic(conversation)&.first, 'situacao' => situacao,
      'motivo' => motivo.to_s.truncate(140), 'fonte' => 'radar', 'at' => @now.utc.iso8601 }
  end

  # ── o caso na lista "Quase agendou" (o carimbo do vigia, fonte = radar) ──
  def sync_case!(conversation, view, stamp) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    meta = R::VEREDITOS[stamp['veredito']] || {}
    kase = W.stamp(conversation)
    return close_case!(conversation, kase, "o radar leu: #{meta[:rotulo] || 'nada a fazer'}") if meta[:caso].nil?

    same_talk = kase['msg'].to_i == view.last_in.id
    return if same_talk && kase['status'] == 'descartado' # decisão de gente: não volta
    return if same_talk && kase['fonte'] == 'radar' && kase['motivo'] == stamp['veredito'] && W.open?(kase)

    now_iso = @now.utc.iso8601
    W.write_stamp!(conversation) do |old|
      old.slice('retomada_at').merge(
        'fonte' => 'radar', 'motivo' => stamp['veredito'], 'tipo' => meta[:caso], 'resumo' => stamp['leitura'], 'fase' => W::FASE_DO_VIGIA,
        'desde' => view.last_in.at.utc.iso8601, 'msg' => view.last_in.id, 'status' => 'aberto', 'acao' => 'aguardando',
        'detectado_at' => now_iso, 'passada' => @slot
      )
    end
    R.log_event!(@settings, conversation, 'radar_caso', "#{meta[:rotulo]}: #{stamp['leitura']}")
  end

  def close_case!(conversation, kase, reason)
    return unless W.open?(kase)

    W.write_stamp!(conversation) do |old|
      W.open?(old) ? old.merge('status' => 'resolvido', 'fechado_at' => @now.utc.iso8601, 'fechado_motivo' => reason) : nil
    end
  end

  # ── registrar o desfecho (auditoria + placar) ───────────────────────────
  def record!(conversation, view, outcome)
    @score[SCORE_OF[outcome.acao] || 'sem_acao'] += 1
    done = active? && outcome.exec.present?
    unless done
      # sombra (o que FARIA), espera ou "nada": fica anotado; só o que é definitivo marca a situação como tratada
      R.write_stamp!(conversation) do |st|
        next nil unless st['fp'] == view.fingerprint

        marks = outcome.final ? { 'tratada_fp' => view.fingerprint, 'tratada_modo' => @cfg['mode'] } : {}
        st.merge(marks).merge('acao' => outcome.acao, 'feito' => false, 'acao_at' => @now.utc.iso8601,
                              'nota' => outcome.nota.to_s.truncate(240).presence)
      end
    end
    annotate_case!(conversation, outcome, done)
  end

  # a lista mostra o que o radar faria (sombra) ou por que está esperando
  def annotate_case!(conversation, outcome, done)
    return if done

    text = [R::ACOES[outcome.acao], outcome.nota].compact.join(': ').truncate(220)
    W.write_stamp!(conversation) do |kase|
      next nil unless W.open?(kase) && kase['fonte'] == 'radar' && kase['acao'] == 'aguardando'

      extra = outcome.acao == 'precisa_modelo' ? { 'acao' => 'modelo', 'acao_at' => @now.utc.iso8601, 'acao_nota' => outcome.nota } : {}
      # espera = ainda não é uma ação (teto, horário, sem modelo): a tela não diz "faria"
      kase.merge(extra).merge('faria' => text, 'espera' => !outcome.final || outcome.exec.nil?)
    end
  end

  def note!(conversation, content)
    conversation.messages.create!(account_id: conversation.account_id, inbox_id: conversation.inbox_id,
                                  message_type: :activity, private: true, content: content.to_s.truncate(600))
  rescue StandardError => e
    Rails.logger.warn "[#{R::NAME}] nota (conversa #{conversation.id}): #{e.message}"
  end

  # ── tetos do dia (contadores no estado, sob a trava do crm_settings) ─────
  def today
    local.to_date.to_s
  end

  def day
    @day ||= (R.state(@settings.reload.ai_config).dig('days', today) || {}).deep_dup
  end

  def used(kind, inbox_id = nil)
    inbox_id ? (day[kind] || {})[inbox_id.to_s].to_i : day[kind].to_i
  end

  def cap_full?(kind, cap, inbox_id = nil)
    used(kind, inbox_id) >= cap.to_i
  end

  def bump(counters, kind, inbox_id, by)
    counters[kind] = if inbox_id
                       (counters[kind] || {}).merge(inbox_id.to_s => [(counters[kind] || {})[inbox_id.to_s].to_i + by, 0].max)
                     else
                       [counters[kind].to_i + by, 0].max
                     end
  end

  # pega uma vaga do teto (só no modo ativo). false = teto atingido.
  def take!(kind, cap, inbox_id = nil)
    return false unless cap.to_i.positive?

    taken = false
    update_day do |counters|
      current = inbox_id ? (counters[kind] || {})[inbox_id.to_s].to_i : counters[kind].to_i
      taken = current < cap.to_i
      bump(counters, kind, inbox_id, 1) if taken
    end
    taken
  end

  def give_back!(kind, inbox_id = nil)
    update_day { |counters| bump(counters, kind, inbox_id, -1) }
    nil
  end

  def update_day
    Cevico::SettingMerge.merge_key!(@settings, :ai_config, R::STATE_KEY) do |state|
      days = state['days'].is_a?(Hash) ? state['days'] : {}
      counters = (days[today] || {}).deep_dup
      yield(counters)
      @day = counters.deep_dup
      state.merge('days' => days.merge(today => counters).sort.last(14).to_h)
    end
  end

  def parse(value)
    value.present? ? Time.zone.parse(value.to_s) : nil
  rescue ArgumentError, TypeError
    nil
  end
end
