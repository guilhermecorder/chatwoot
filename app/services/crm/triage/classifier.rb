# 🗂️ TRIAGEM (item 439): a regra que põe cada conversa em UMA fila.
# Função pura: recebe os fatos (Crm::Triage::Facts::Fact) e o contexto da conta
# (Crm::Triage::Context) e devolve um Item. Não lê banco.
#
# Ordem (a primeira que casa vence):
#   0. outra_fase       o card já passou da coluna de agendamento (fica só no "fora")
#   1. agendou          consulta futura, caso do vigia 'agendou' ou a IA agendou no período
#   2. encerrada        etiqueta de parada/perda, leitura do follow-up recusou/encerrada,
#                       ou o radar leu "encerrar" e nada mudou desde então
#   3. para_voce        precisa de gente: caso do vigia que a automação não resolve sozinha,
#                       ou a IA parada (chamou/equipe assumiu/desligada) com o paciente esperando
#   4. follow_up        estacionada: pediu um tempo, "salvar meu número", ou a clínica falou
#                       por último e o paciente está calado há 3 h ou mais
#   5. ia_cuidando      a IA (ou uma pessoa) está no meio da conversa
#   6. sem_atendimento  o resto: o paciente falou por último e ninguém é dono da conversa
class Crm::Triage::Classifier # rubocop:disable Metrics/ClassLength
  # a clínica falou por último há menos que isto: a conversa está andando
  CLINIC_TALKING = 3.hours
  # o paciente falou por último há menos que isto e a IA está ligada: ela ainda vai responder
  PATIENT_GRACE = 15.minutes
  # temperatura pela regra (sem caso do vigia): horas desde a última fala do paciente
  HOT_HOURS = 6
  WARM_HOURS = 48

  PAUSE_TEAM_REASONS = [Crm::ResponderPause::HANDOFF, Crm::ResponderPause::INDICATION, Crm::ResponderPause::HUMAN, 'botao'].freeze
  TEMP_RANK = { 'quente' => 0, 'morno' => 1, 'frio' => 2 }.freeze

  # rótulo curto (até três palavras) de cada motivo
  ROTULOS = {
    'horario_recusado' => 'Horário recusado', 'reservou_sem_gravar' => 'Reserva não gravada', 'a_um_passo' => 'A um passo',
    'sem_resposta' => 'Sem resposta', 'negado' => 'Horário negado', 'nao_atende' => 'Fora do atendimento',
    'pediu_humano' => 'Pediu uma pessoa', 'agendar_agora' => 'Escolheu o horário', 'retomar' => 'Parou no meio',
    'equipe' => 'Precisa da equipe',
    'ninguem_respondeu' => 'Ninguém respondeu', 'ia_chamou' => 'A IA chamou você', 'com_a_equipe' => 'Com a equipe',
    'ia_desligada' => 'IA desligada',
    'ia_conversando' => 'IA conversando', 'equipe_conversando' => 'Equipe conversando',
    'adiou' => 'Pediu um tempo', 'salvou_contato' => 'Salvou o contato',
    'recusou' => 'Não quis', 'encerrada' => 'Conversa encerrada',
    'so_ia' => 'Só com a IA', 'com_pessoa' => 'Com uma pessoa'
  }.freeze

  RESUMOS = {
    'ia_chamou' => 'A IA chamou uma pessoa da equipe e o paciente está esperando resposta.',
    'com_a_equipe' => 'Uma pessoa da equipe assumiu a conversa e o paciente está esperando resposta.',
    'ia_desligada' => 'A IA está desligada para este paciente e ele está esperando resposta.',
    'ia_conversando' => 'A IA está conversando com o paciente.',
    'equipe_conversando' => 'Uma pessoa da equipe está conversando com o paciente.',
    'adiou' => 'O paciente pediu um tempo; a clínica chama de volta.',
    'salvou_contato' => 'A clínica pediu para o paciente salvar o contato e ele ainda não respondeu.',
    'sem_resposta' => 'A clínica falou por último e o paciente ainda não respondeu.',
    'recusou' => 'O paciente disse que não quer.',
    'encerrada' => 'A conversa foi encerrada.',
    'so_ia' => 'Agendou só com a IA, sem nenhuma pessoa.',
    'com_pessoa' => 'Agendou com a ajuda de uma pessoa da equipe.'
  }.freeze

  Item = Struct.new(
    :fact, :fila, :sub, :etapa, :status, :motivo, :rotulo, :tipo, :precisa_gente, :resumo, :desde,
    :temperatura, :temperatura_motivo, :temperatura_fonte, :quem_falou, :ia_ativa, :caso_vigia,
    :proximo_toque, :visto_por, :visto_at,
    keyword_init: true
  ) do
    def working?
      %w[sem_atendimento para_voce].include?(fila)
    end

    def seen?
      status == 'visto'
    end

    def teve_pessoa
      fact.teve_pessoa == true
    end
  end

  def initialize(context)
    @ctx = context
  end

  # nil = fora da triagem (excluída); Item com fila 'outra_fase' = já passou do agendamento
  def call(fact)
    return nil if excluded?(fact)

    item = Item.new(fact: fact, ia_ativa: ai_active?(fact), caso_vigia: watch_open?(fact), quem_falou: who_spoke(fact))
    return item.tap { |i| i.fila = 'outra_fase' } if other_phase?(fact)

    place(item, fact)
    item.etapa = etapa(item, fact)
    finish(item, fact)
  end

  def excluded?(fact)
    fact.simulated || fact.test_contact || @ctx.partner_contact_ids.include?(fact.contact_id)
  end

  private

  # ── a fila ──────────────────────────────────────────────────────────────
  def place(item, fact)
    booked(item, fact) || closed(item, fact) || for_you(item, fact) || parked(item, fact) || caring(item, fact) || nobody(item, fact)
  end

  def set(item, fila, sub: nil, motivo: nil, desde: nil, proximo: nil) # rubocop:disable Metrics/ParameterLists
    item.fila = fila
    item.sub = sub
    item.motivo = motivo || sub
    item.desde = desde
    item.proximo_toque = proximo
    item
  end

  # 1. agendou
  def booked(item, fact)
    return nil unless @ctx.booked?(fact) || fact.watch['status'] == 'agendou' || in_period?(fact.ia_agendou_at)

    set(item, 'agendou', sub: fact.teve_pessoa ? 'com_pessoa' : 'so_ia', desde: fact.ia_agendou_at || last_public_at(fact))
  end

  # 2. encerrada pela IA
  def closed(item, fact) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    labels = fact.labels
    refused_label = labels.include?(Crm::FollowupClosure::REFUSAL_LABEL)
    stop_label = labels.include?('nao_perturbe') ||
                 labels.any? { |l| l.start_with?('perda_') && l != Crm::FollowupClosure::LATER_LABEL }
    reading = valid_reading(fact)
    radar_close = radar_current?(fact) && fact.radar['veredito'] == 'encerrar'
    return nil unless stop_label || %w[recusou encerrada].include?(reading['situacao']) || radar_close

    sub = refused_label || reading['situacao'] == 'recusou' ? 'recusou' : 'encerrada'
    set(item, 'encerrada', sub: sub, desde: parse_time(reading['at']) || last_public_at(fact))
  end

  # 3. para você (precisa de gente)
  def for_you(item, fact)
    if fact.watch.present? && watch_open?(fact) && watch_needs_person?(fact.watch)
      item.tipo = fact.watch['tipo']
      return set(item, 'para_voce', motivo: fact.watch['motivo'], desde: parse_time(fact.watch['desde']) || fact.last_in_at)
    end
    return nil unless patient_last?(fact)

    motivo = stopped_ai_motivo(fact)
    motivo && set(item, 'para_voce', motivo: motivo, desde: fact.last_in_at)
  end

  # caso aberto que a automação NÃO vai resolver sozinha: o de equipe sempre; o
  # de sistema quando nem o vigia nem o radar estão em modo ativo (em "só lista"
  # e na sombra ninguém age, então ele é da atendente)
  def watch_needs_person?(stamp)
    Crm::SchedulingWatch.needs_team?(stamp) || (stamp['tipo'] == 'sistema' && !@ctx.automation_active)
  end

  # a IA está parada nesta conversa por um motivo que chama gente?
  def stopped_ai_motivo(fact)
    return 'ia_desligada' if fact.blocked

    wa = fact.wa_state
    ig = fact.ig_state
    return 'ia_chamou' if Crm::Triage::Pause.handoff_pending?(wa, @ctx.now)
    return 'ia_chamou' if pause_reason(fact) == Crm::ResponderPause::HANDOFF

    reason = pause_reason(fact) || (ig['paused'] ? ig['reason'].to_s : nil)
    PAUSE_TEAM_REASONS.include?(reason) ? 'com_a_equipe' : nil
  end

  # 4. em follow-up (estacionada, ninguém precisa agir agora)
  def parked(item, fact) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    reading = valid_reading(fact)
    radar_later = radar_current?(fact) && fact.radar['veredito'] == 'adiou'
    if reading['situacao'] == 'adiada' || fact.labels.include?(Crm::FollowupClosure::LATER_LABEL) || radar_later
      proximo = parse_time(reading['reativar_em']) || parse_date(fact.radar.dig('detalhe', 'voltar_em'))
      return set(item, 'follow_up', sub: 'adiou', desde: parse_time(reading['at']) || last_public_at(fact), proximo: proximo)
    end
    return set(item, 'follow_up', sub: 'salvou_contato', desde: fact.last_out_at) if fact.last_kind == 'rotina'
    return nil unless clinic_last?(fact) && fact.last_out_at && fact.last_out_at <= @ctx.now - CLINIC_TALKING

    set(item, 'follow_up', sub: 'sem_resposta', desde: fact.last_out_at)
  end

  # 5. IA (ou uma pessoa) cuidando.
  # Escolha (item 439): a clínica falou há menos de 3 h e a IA NÃO está ativa =
  # uma pessoa está conduzindo. O paciente não está esperando (quem falou por
  # último foi a clínica), então NÃO é "Para você": conta como atendida, aqui,
  # com sub 'equipe_conversando' (a tela diz que tem gente nela). Se quem falou
  # por último foi a própria IA (pausada depois), continua 'ia_conversando'.
  def caring(item, fact) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    clinic_recent = clinic_last?(fact) && fact.last_out_at && fact.last_out_at > @ctx.now - CLINIC_TALKING
    patient_recent = patient_last?(fact) && fact.last_in_at && fact.last_in_at > @ctx.now - PATIENT_GRACE
    return set(item, 'ia_cuidando', sub: 'ia_conversando', desde: last_public_at(fact)) if item.ia_ativa && (clinic_recent || patient_recent)
    if watch_open?(fact) && fact.watch['tipo'] == 'sistema' && @ctx.automation_active
      return set(item, 'ia_cuidando', sub: 'ia_conversando', desde: parse_time(fact.watch['desde']) || last_public_at(fact))
    end
    return nil unless clinic_recent

    set(item, 'ia_cuidando', sub: fact.last_kind == 'ia' ? 'ia_conversando' : 'equipe_conversando', desde: fact.last_out_at)
  end

  # 6. sem atendimento
  def nobody(item, fact)
    set(item, 'sem_atendimento', motivo: 'ninguem_respondeu', desde: fact.last_in_at || fact.last_activity_at)
  end

  # ── etapa ───────────────────────────────────────────────────────────────
  def etapa(item, fact)
    return 'agendou' if item.fila == 'agendou'
    return 'orcamento' if @ctx.budget_stage_id && (fact.stage_id == @ctx.budget_stage_id || fact.budget_entered)

    'novo_contato'
  end

  # o card está DEPOIS da coluna de agendamento do funil do agendamento, ou num
  # funil/coluna que o Atendente de Agendamento não cobre (sem card = 1ª fase)
  def other_phase?(fact)
    return false if fact.stage_id.nil?

    pipeline_id, position = @ctx.stages[fact.stage_id]
    booking = @ctx.booking
    if booking && pipeline_id == booking[:pipeline_id]
      position.to_i > booking[:position].to_i
    else
      @ctx.agent_stage_ids.exclude?(fact.stage_id)
    end
  end

  # ── acabamento: estado, rótulo, resumo, temperatura, visto ──────────────
  def finish(item, fact)
    item.rotulo = ROTULOS[item.motivo] || Crm::SchedulingWatch::MOTIVOS.dig(item.motivo, :rotulo) || item.motivo
    item.tipo ||= item.working? ? 'equipe' : 'sistema'
    item.precisa_gente = item.working?
    item.resumo = resumo(item, fact)
    if item.working?
      temperature(item, fact)
      seen(item, fact)
    else
      item.status = item.fila
    end
    item
  end

  def resumo(item, fact)
    return fact.watch['resumo'].presence || item.rotulo if item.fila == 'para_voce' && item.caso_vigia && item.motivo == fact.watch['motivo']
    return no_answer_resumo(fact) if item.fila == 'sem_atendimento'

    RESUMOS[item.motivo] || item.rotulo
  end

  def no_answer_resumo(fact)
    return 'O paciente ainda não escreveu e a clínica não mandou nenhuma mensagem.' if fact.last_in_at.nil?

    hours = [(@ctx.now - fact.last_in_at) / 3600.0, 0.0].max
    who = fact.last_public_id == fact.last_in_id && fact.last_out_at.nil? ? 'e a clínica nunca respondeu' : 'e ninguém respondeu'
    "O paciente escreveu há #{Crm::SchedulingWatch::Temperature.humanize(hours)} #{who}."
  end

  def temperature(item, fact)
    temp =
      if item.caso_vigia && item.motivo == fact.watch['motivo']
        Crm::SchedulingWatch::Temperature.of(stamp: fact.watch, radar: fact.radar, now: @ctx.now)
      else
        rule_temperature(fact)
      end
    item.temperatura = temp[:temperatura]
    item.temperatura_motivo = temp[:motivo]
    item.temperatura_fonte = temp[:fonte]
  end

  def rule_temperature(fact)
    at = fact.last_in_at || fact.last_activity_at
    hours = at ? [(@ctx.now - at) / 3600.0, 0.0].max : 0.0
    temperatura = if hours < HOT_HOURS
                    'quente'
                  else
                    (hours < WARM_HOURS ? 'morno' : 'frio')
                  end
    { temperatura: temperatura, motivo: "Esperando resposta há #{Crm::SchedulingWatch::Temperature.humanize(hours)}", fonte: 'regra' }
  end

  # visto pela triagem (carimbo vale enquanto a última mensagem é a mesma) ou caso do vigia já visto
  def seen(item, fact)
    stamp = fact.triagem
    if stamp.present? && fact.last_public_id && stamp['msg'].to_i == fact.last_public_id
      item.status = 'visto'
      item.visto_por = stamp['visto_por']
      item.visto_at = stamp['visto_at']
    elsif item.caso_vigia && fact.watch['status'] == 'visto'
      item.status = 'visto'
      item.visto_por = fact.watch['visto_por']
      item.visto_at = fact.watch['visto_at']
    else
      item.status = 'aberto'
    end
  end

  # ── sinais ──────────────────────────────────────────────────────────────
  def watch_open?(fact)
    Crm::SchedulingWatch::OPEN_STATUSES.include?(fact.watch['status'])
  end

  # leitura do follow-up que vale para o silêncio ATUAL (Crm::FollowupClosure.current:
  # a 'key' é o id da última fala real da clínica)
  def valid_reading(fact)
    data = fact.leitura
    data.present? && data['key'].to_i == fact.last_clinic_id.to_i ? data : {}
  end

  # a leitura do radar ainda vale? A mesma conferência da passada (pass.rb:
  # stamp['fp'] == view.fingerprint, "última fala do paciente:última fala real da clínica").
  # Carimbo antigo sem 'fp': vale enquanto a última fala do paciente é a mesma.
  def radar_current?(fact)
    radar = fact.radar
    return false if radar['veredito'].blank?
    return radar['fp'] == "#{fact.last_in_id.to_i}:#{fact.last_real_out_id.to_i}" if radar['fp'].present?

    radar['msg'].to_i.positive? && radar['msg'].to_i == fact.last_in_id.to_i
  end

  # motivo da pausa do Atendente do WhatsApp que AINDA vale (nil = sem pausa)
  def pause_reason(fact)
    Crm::Triage::Pause.active?(fact.wa_state, @ctx.ai_config, now: @ctx.now, wrote_at: fact.handoff_wrote_at) ? fact.wa_state['reason'].to_s : nil
  end

  # 🤖 a IA de agendamento está ATIVA nesta conversa? Espelho do caminho do
  # Crm::ResponderAgentJob#perform + CrmListener#handle_responder_agents:
  # ligado + ao vivo agora + caixa coberta + coluna coberta (ou sem card) +
  # conversa aberta + sem pausa valendo + IA não desligada de vez para o paciente.
  # Na caixa do Instagram vale o Atendente Instagram (ligado, caixa dele, sem pausa).
  def ai_active?(fact)
    return false if fact.blocked || !fact.open

    whatsapp_ai_active?(fact) || instagram_ai_active?(fact)
  end

  def whatsapp_ai_active?(fact)
    cfg = @ctx.agent
    return false unless cfg['enabled'] == true && @ctx.live
    return false unless Array(cfg['inbox_ids']).map(&:to_i).include?(fact.inbox_id)

    covered = fact.stage_id ? @ctx.agent_stage_ids.include?(fact.stage_id) : cfg['no_card'] == true
    covered && pause_reason(fact).nil?
  end

  def instagram_ai_active?(fact)
    ig = @ctx.instagram_agent
    ig['enabled'] == true && Array(ig['inbox_ids']).map(&:to_i).include?(fact.inbox_id) && !fact.ig_state['paused']
  end

  def who_spoke(fact)
    case fact.last_kind
    when 'paciente', 'ia', 'equipe' then fact.last_kind
    when 'rotina' then 'equipe'
    when 'auto' then 'auto'
    end
  end

  def patient_last?(fact)
    fact.last_kind == 'paciente'
  end

  def clinic_last?(fact)
    fact.last_kind.present? && fact.last_kind != 'paciente'
  end

  def last_public_at(fact)
    [fact.last_in_at, fact.last_out_at].compact.max || fact.last_activity_at
  end

  def in_period?(time)
    time.present? && time >= @ctx.since && time <= @ctx.until_at
  end

  def parse_time(value)
    return nil if value.blank?
    return value.in_time_zone if value.respond_to?(:in_time_zone) && !value.is_a?(String)

    Time.zone.parse(value.to_s)
  rescue ArgumentError, TypeError
    nil
  end

  # "2026-12-10" → 9h de São Paulo (a mesma hora da chamada de volta do radar)
  def parse_date(value)
    return nil if value.blank?

    Crm::SchedulingRadar::TZ.parse("#{value} 09:00")
  rescue ArgumentError, TypeError
    nil
  end
end
