# 🧭 item 394 (11/11) — JORNADA DO PACIENTE de ponta a ponta, com LINHA e BASE
# DE COMPARAÇÃO em cada etapa. Pedido do Guilherme: "enriquecer todos os
# indicadores… para conseguir visualizar melhor a jornada do paciente… gosto
# daquelas linhas… sempre poder ter uma base de comparação".
#
#   chegou → conversou → orçamento → agendou → confirmou → compareceu →
#   indicação → fechou cirurgia → operou → pós-operatório
#
# Cada etapa devolve: o número do período, o número da base de comparação
# (Crm::PeriodComparison), a série por dia (ou por mês acima de 95 dias) dos
# dois períodos — alinhadas balde a balde, para a tela desenhar a linha de
# agora e a de antes juntas — e a fórmula (o que conta).
#
# As réguas são AS MESMAS do "Volume do período" da Visão geral
# (Crm::OverviewService#volumes) e do cesto do painel clássico
# (Crm::KpiBagService): os números batem entre as telas. O spec confere.
# Aqui tudo é ACONTECIMENTO do período (quem agendou hoje pode ter chegado
# semana passada) — a turma que chegou e o que virou dela fica no bloco
# "Chegaram" / "Agendaram" da Visão geral.
# 🩺 item 451 (02/12): + a TURMA da cirurgia (`etapas_turma`: das consultas realizadas
# do período, quem teve indicação, fechou e operou, mesmo depois) e o bloco `funil`
# (contato → agenda → cirurgia com as conversões e a atividade à parte), em
# Crm::Journey::FunnelJson e Crm::Journey::SurgeryCohort.
class Crm::JourneyService # rubocop:disable Metrics/ClassLength
  include Crm::Journey::FunnelJson

  TZ = ActiveSupport::TimeZone['America/Sao_Paulo']
  SURGERY_DONE_STAGE = /cirurgia\s+realizada/i
  MONTH_AFTER_DAYS = 95

  # key, rótulo, medida, ícone, etapa-base do rendimento, fórmula
  STEPS = [
    ['chegaram', 'Chegaram', 'contatos novos', 'i-lucide-door-open', nil,
     'Contatos novos que chegaram pelas portas de entrada no período (o mesmo número de "Contatos novos").'],
    ['conversaram', 'Conversaram', 'conversas novas', 'i-lucide-messages-square', nil,
     'Conversas abertas no período nas caixas de entrada desta fonte (o mesmo número de "Novas conversas").'],
    # 🧾 item 413: sem "% de Chegaram" (dava 121%: quem recebe orçamento hoje pode ter
    # chegado antes). A conta que vale aqui é a da TURMA: orçamento → consulta.
    ['orcamento', 'Receberam orçamento', 'pessoas', 'i-lucide-receipt', nil,
     'Pessoas (sem repetir) que entraram na coluna de orçamento no período, de qualquer turma. Carga em massa fica fora.'],
    ['agendaram', 'Agendaram consulta', 'pessoas', 'i-lucide-calendar-plus', 'chegaram',
     'Pessoas (sem repetir) que entraram na coluna de agendamento de consulta no período: leads novos + pacientes da base. ' \
     'Remarcação e carga em massa ficam fora.'],
    ['confirmaram', 'Confirmaram', 'consultas', 'i-lucide-check-check', 'agendaram',
     'Consultas em que o paciente respondeu SIM ao lembrete no período (pela data da resposta).'],
    ['compareceram', 'Compareceram', 'consultas', 'i-lucide-user-check', 'confirmaram',
     'Consultas com data no período marcadas como "Compareceu" na conferência do dia (canceladas fora).'],
    ['indicacoes', 'Indicação de cirurgia', 'consultas', 'i-lucide-stethoscope', 'compareceram',
     'Consultas com data no período, com presença, em que o médico marcou "indicada cirurgia".'],
    ['fecharam', 'Fecharam cirurgia', 'cirurgias', 'i-lucide-handshake', 'indicacoes',
     'Cirurgias MARCADAS no período de quem teve indicação numa consulta antes.'],
    ['operaram', 'Cirurgia realizada', 'pessoas', 'i-lucide-sparkles', 'fecharam',
     'Pessoas (sem repetir) que entraram numa coluna "Cirurgia Realizada" no período. Carga em massa fica fora.'],
    ['pos_op', 'Pós-operatório', 'retornos', 'i-lucide-heart-pulse', 'operaram',
     'Retornos de pós-operatório com data no período (cancelados fora).']
  ].freeze

  # DESVIOS do caminho (e o total marcado na Agenda): não são etapas, mas
  # explicam a perda entre uma etapa e outra. As chaves são as mesmas do
  # "Volume do período" da Visão geral. bom_quando_sobe: false = cair é bom.
  DETOURS = [
    ['marcadas', 'Consultas marcadas', 'consultas', 'i-lucide-calendar-check', true,
     'Primeiras consultas (avaliação) criadas na Agenda no período, pela data em que foram marcadas, não canceladas. ' \
     'Retorno, pós-op, exame, teleconsulta e consulta lançada ficam fora. Conta consultas, não pessoas.'],
    ['faltas', 'Faltaram', 'consultas', 'i-lucide-user-x', false,
     'Consultas com data no período marcadas como "Faltou" na conferência do dia (canceladas fora).'],
    ['reagendamentos', 'Remarcaram', 'consultas', 'i-lucide-refresh-cw', false,
     'Consultas que mudaram de dia ou hora no período. Uma consulta remarcada 2 vezes no período conta 1.'],
    ['cancelamentos', 'Cancelaram', 'consultas', 'i-lucide-calendar-x', false,
     'Consultas desmarcadas no período, pela data do cancelamento.']
  ].freeze
  RESCHEDULED_SQL = Api::V1::Accounts::Crm::AppointmentsController::RESCHEDULED_IN_PERIOD_SQL

  # 🩺 item 443 (30/11, ele: "consulta realizada é o que importa. Eu quero saber a
  # AVALIAÇÃO. Ponto"): a primeira consulta, contada pela DATA DA CONSULTA. Ficam num
  # campo à parte (`etapas_avaliacao`) para não mudar a Jornada do painel clássico.
  # 📅 item 449 (01/12, ele: "o dado útil é o volume de agendamentos do período da
  # agenda… o volume de avaliações que teriam no dia de hoje"): o 1º quadro do bloco
  # "Agendamento" do Meu Painel 3 é o volume de avaliações NA AGENDA no período.
  EVALUATION_STEPS = [
    ['avaliacoes_av', 'Avaliações', 'na agenda', 'i-lucide-stethoscope', nil,
     'Avaliações (primeira consulta) marcadas na Agenda com data no período, só da clínica CEVICO (o OftalmoFácil fica fora). Canceladas fora.'],
    ['confirmaram_av', 'Confirmaram', 'avaliações', 'i-lucide-check-check', nil,
     'Avaliações (primeira consulta) com data no período em que o paciente respondeu SIM ao lembrete. Canceladas fora.'],
    ['compareceram_av', 'Compareceram', 'avaliações', 'i-lucide-user-check', nil,
     'Avaliações (primeira consulta) com data no período marcadas como "Compareceu". Canceladas fora.'],
    ['faltaram_av', 'Faltaram', 'avaliações', 'i-lucide-user-x', nil,
     'Avaliações (primeira consulta) com data no período marcadas como "Faltou". Canceladas fora.']
  ].freeze
  # tempo entre a pessoa chegar (contato criado) e entrar na coluna de agendamento
  LAG_BANDS = [
    ['mesmo_dia', 'No mesmo dia', 0], ['ate_3', '1 a 3 dias', 3], ['ate_7', '4 a 7 dias', 7],
    ['ate_30', '8 a 30 dias', 30], ['ate_90', '31 a 90 dias', 90], ['mais_90', 'Mais de 90 dias', nil]
  ].freeze
  # quando chegou quem agendou no período
  ARRIVAL_SLOTS = [
    ['no_periodo', 'Chegou no período'], ['periodo_anterior', 'Chegou no período anterior'], ['antes', 'Chegou antes']
  ].freeze

  # 📅 item 421 (26/11, ele: "uma pré-seleção especial, tipo dias de semana e
  # finais de semana, para poder comparar"): QUAIS DIAS entram na conta.
  #   all      = todos (como sempre foi)
  #   weekdays = só segunda a sexta        weekends = só sábado e domingo
  #   versus   = dias úteis × fim de semana do MESMO período, em MÉDIA POR DIA
  #              (5 dias contra 2 não se comparam pelo total)
  DAY_MODES = %w[all weekdays weekends versus].freeze
  # 📈 item 421 (ele: "o Hoje aponta só um pontinho… um histórico de pelo menos
  # 7 dias, já carregado junto, para entender a progressão"): período curto
  # ganha os dias ANTERIORES como contexto, até a linha ter este tanto de dias.
  # O número grande continua sendo só do período.
  LEAD_TOTAL = 7
  LEAD_LOOKBACK = 21

  def initialize(account:, since:, until_at:, lens: nil, compare: nil, days: nil) # rubocop:disable Metrics/ParameterLists
    @account = account
    @since = since
    @until_at = until_at
    @lens = lens || Crm::SourceLens.for(account, nil)
    @compare = compare || Crm::PeriodComparison.new(since, until_at)
    @by_month = ((until_at - since) / 86_400).ceil > MONTH_AFTER_DAYS
    @days = DAY_MODES.include?(days.to_s) ? days.to_s : 'all'
  end

  def call # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    keys = bucket_keys(@since, @until_at)
    prev_keys = bucket_keys(@compare.since, @compare.until_at)
    {
      periodo: { de: @since.iso8601, ate: @until_at.iso8601, datas: range_label(@since, @until_at) },
      comparacao: versus? ? versus_comparison : @compare.to_h,
      balde: by_month? ? 'mes' : 'dia',
      dias: @days,
      # o último dia ainda não acabou (hoje): a tela desenha o trecho final pontilhado
      parcial: !by_month? && @until_at > Time.current && keys.last == bucket_of(Time.current),
      rotulos: keys.map { |k| bucket_label(k) },
      rotulos_anterior: aligned(prev_keys, keys.size).map { |k| k && bucket_label(k) },
      fins_de_semana: by_month? ? [] : keys.map { |k| weekend?(Date.iso8601(k)) },
      contexto: lead_json,
      etapas: STEPS.map { |step| step_json(step, keys, prev_keys) },
      orcamento_consulta: { agora: budget_to_booking(@since, @until_at),
                            antes: versus? ? nil : budget_to_booking(@compare.since, @compare.until_at) },
      desvios: DETOURS.map { |detour| detour_json(detour, keys, prev_keys) }
    }.merge(evaluation_json(keys, prev_keys)).merge(turma_json(keys, prev_keys))
  end

  # 🩺 item 443: a avaliação à parte e o tempo até agendar
  def evaluation_json(keys, prev_keys)
    {
      etapas_avaliacao: EVALUATION_STEPS.map { |step| step_json(step, keys, prev_keys) },
      avaliacoes: evaluation_totals(@since, @until_at).merge(anterior: versus? ? nil : evaluation_totals(@compare.since, @compare.until_at)),
      tempo_ate_agendar: booking_lag_json(keys)
    }
  end

  # 🧭 item 446: os MESMOS acontecimentos de uma etapa (ou desvio), com QUEM ao lado da
  # data — [[contact_id, data], …], uma linha por unidade contada (a origem em todos os indicadores)
  def events(key, since = @since, until_at = @until_at)
    events_for(key, since, until_at)
  end

  private

  attr_reader :account, :lens

  def step_json(step, keys, prev_keys) # rubocop:disable Metrics/AbcSize
    key, label, medida, icon, base, formula = step
    times = kept(times_for(key, @since, @until_at))
    cur = tally(times)
    json = { key: key, label: label, medida: medida, icon: icon, base: base, formula: formula, serie: keys.map { |k| cur[k].to_i } }
    json[:contexto] = lead_series(key) if lead
    return json.merge(versus_numbers(times, keys)) if versus?

    prev = tally(kept(times_for(key, @compare.since, @compare.until_at)))
    json.merge(
      valor: cur.values.sum, anterior: prev.values.sum,
      # alinhada balde a balde com o período de agora (1º dia com 1º dia);
      # balde que não existe na base de comparação vai vazio (nil)
      serie_anterior: aligned(prev_keys, keys.size).map { |k| k && prev[k].to_i }
    )
  end

  # ── 📅 item 421: quais dias entram ──────────────────────────────────────
  def versus? = @days == 'versus'

  def weekend?(date) = date.saturday? || date.sunday?

  def keep_day?(date)
    case @days
    when 'weekdays' then !weekend?(date)
    when 'weekends' then weekend?(date)
    else true
    end
  end

  def kept(times)
    return times.compact if %w[all versus].include?(@days)

    times.compact.select { |time| keep_day?(time.in_time_zone(TZ).to_date) }
  end

  # dias úteis × fim de semana do MESMO período: os dois em média por dia
  def versus_numbers(times, keys)
    weekend, weekday = times.partition { |time| weekend?(time.in_time_zone(TZ).to_date) }.map(&:size)
    days = versus_days
    {
      valor: per_day(weekday, days[:uteis]), anterior: per_day(weekend, days[:fds]),
      total: weekday + weekend, total_uteis: weekday, total_fds: weekend,
      serie_anterior: Array.new(keys.size)
    }
  end

  def per_day(total, days)
    days.positive? ? (total.to_f / days).round(1) : 0
  end

  # quantos dias úteis e quantos de fim de semana o período tem (até hoje)
  def versus_days
    @versus_days ||= begin
      last = [@until_at, Time.current].min.in_time_zone(TZ).to_date
      all = (@since.in_time_zone(TZ).to_date..last).to_a
      { uteis: all.count { |day| !weekend?(day) }, fds: all.count { |day| weekend?(day) } }
    end
  end

  def versus_comparison
    days = versus_days
    { modo: 'versus', rotulo: 'fim de semana', datas: nil, media_por_dia: true,
      dias_uteis: days[:uteis], dias_fds: days[:fds] }
  end

  # ── 📈 item 421: os dias ANTERIORES ao período, como contexto da linha ──
  # [de, até] ou nil. Só no balde por dia, com menos de LEAD_TOTAL dias na
  # tela, e fora do "úteis × fim de semana" (lá a linha é o próprio período).
  def lead # rubocop:disable Metrics/CyclomaticComplexity
    return @lead if defined?(@lead)

    @lead = nil
    return @lead if by_month? || versus?

    missing = LEAD_TOTAL - bucket_keys(@since, @until_at).size
    return @lead unless missing.positive?

    first = @since.in_time_zone(TZ).to_date
    days = (1..LEAD_LOOKBACK).map { |back| first - back }.select { |day| keep_day?(day) }.first(missing)
    return @lead if days.empty?

    @lead = [days.last.in_time_zone(TZ).beginning_of_day, @since - 1.second]
  end

  def lead_keys
    @lead_keys ||= lead ? bucket_keys(*lead) : []
  end

  def lead_series(key)
    counts = tally(kept(times_for(key, *lead)))
    lead_keys.map { |k| counts[k].to_i }
  end

  def lead_json
    return nil unless lead

    { de: lead.first.iso8601, ate: lead.last.iso8601, dias: lead_keys.size,
      rotulos: lead_keys.map { |k| bucket_label(k) },
      fins_de_semana: lead_keys.map { |k| weekend?(Date.iso8601(k)) } }
  end

  def detour_json(detour, keys, prev_keys)
    key, label, medida, icon, good_up, formula = detour
    step_json([key, label, medida, icon, nil, formula], keys, prev_keys).merge(bom_quando_sobe: good_up)
  end

  # ── os acontecimentos de cada etapa: uma data por unidade contada ─────────
  def times_for(key, since, until_at)
    events_for(key, since, until_at).map(&:last)
  end

  def events_for(key, since, until_at) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity
    case key
    when 'chegaram'
      Crm::LeadsUniverse.scope(account, since, until_at, lens: lens).pluck('contacts.id', 'contacts.created_at')
    when 'conversaram'
      lens.inboxes(account.conversations.where(created_at: since..until_at)).pluck('conversations.contact_id', 'conversations.created_at')
    when 'orcamento' then first_entry_per_person(budget_logs(since, until_at))
    when 'agendaram'
      first_entry_per_person(Crm::BookingRate.entries(account, since, until_at, lens: lens).joins(crm_contact: :contact))
    when 'confirmaram' then consultas_todas.where(confirmed_at: since..until_at).pluck(:contact_id, :confirmed_at)
    when 'compareceram' then consultas_do(since, until_at).where(attendance: 'attended').pluck(:contact_id, :due_at)
    when 'indicacoes'
      consultas_do(since, until_at).where(attendance: 'attended', surgery_indication: 'indicated').pluck(:contact_id, :due_at)
    when 'fecharam' then fecharam_scope(since, until_at).pluck(:contact_id, :created_at)
    when 'operaram' then first_entry_per_person(surgery_done_logs(since, until_at))
    when 'pos_op' then consultas_do(since, until_at).where(modality: 'pos_op').pluck(:contact_id, :due_at)
    when *EVALUATION_STEPS.map(&:first) then evaluation_events(key, since, until_at)
    else detour_events(key, since, until_at)
    end
  end

  def detour_events(key, since, until_at)
    case key
    when 'marcadas' then marcadas_na_agenda(since, until_at).pluck(:contact_id, :created_at)
    when 'faltas' then consultas_do(since, until_at).where(attendance: 'missed').pluck(:contact_id, :due_at)
    when 'reagendamentos' then rescheduled_events(since, until_at)
    when 'cancelamentos' then consultas_todas.where(canceled_at: since..until_at).pluck(:contact_id, :canceled_at)
    # 🩺 item 451: a turma da cirurgia e as cirurgias marcadas no período (Crm::Journey::FunnelJson)
    when *Crm::Journey::SurgeryCohort::KEYS then cohort_events(key, since, until_at)
    when 'cirurgias_marcadas' then scheduled_surgery_events(since, until_at)
    else []
    end
  end

  # consulta NOVA na Agenda (a régua de "Consultas marcadas", itens 217/233/385)
  def marcadas_na_agenda(since, until_at)
    lens.tasks(account.tasks).bookings.where(task_type: 'consulta', created_at: since..until_at, canceled_at: nil)
        .where('tasks.due_at IS NULL OR tasks.due_at >= tasks.created_at')
        .primeira_consulta
  end

  # a 1ª remarcação de cada consulta dentro do período (carimbo próprio, nunca o updated_at)
  def rescheduled_events(since, until_at)
    consultas_todas.where(RESCHEDULED_SQL, s: since, u: until_at).select(:id, :contact_id, :comments, :rescheduled_count).map do |task|
      [task.contact_id, task.rescheduled_times.select { |at| at.between?(since, until_at) }.min || since]
    end
  end

  # PESSOAS: a 1ª entrada de cada uma no período — a soma dos baldes bate com o total
  def first_entry_per_person(logs)
    logs.joins(:crm_contact).reorder('crm_contact_stage_logs.entered_at')
        .pluck('crm_contacts.contact_id', 'crm_contact_stage_logs.entered_at')
        .uniq(&:first)
  end

  def budget_logs(since, until_at)
    stage = (@budget_stage ||= [Crm::BudgetSideEffects.stage(account)]).first
    return Crm::StageLog.none unless stage

    lens.stage_logs(Crm::StageLog.where(stage_id: stage.id, event_type: Crm::StageLogBulk::ENTERED, entered_at: since..until_at))
  end

  # 🧾 item 413 (24/11, pedido do Guilherme: "quanto por cento de envio de orçamento
  # resultou em agendamento de consulta?"). É conta de TURMA: das pessoas que
  # receberam orçamento no período, quantas entraram na coluna de agendamento
  # DEPOIS do orçamento. A base de comparação ganha a mesma folga de tempo que o
  # período de agora já teve (senão o passado sempre pareceria melhor).
  def budget_to_booking(since, until_at)
    (@budget_to_booking ||= {})[[since, until_at]] ||= compute_budget_to_booking(since, until_at)
  end

  def compute_budget_to_booking(since, until_at) # rubocop:disable Metrics/AbcSize
    budget = budget_logs(since, until_at).joins(:crm_contact).reorder('crm_contact_stage_logs.entered_at')
                                         .pluck('crm_contacts.contact_id', 'crm_contact_stage_logs.entered_at')
                                         .uniq(&:first).to_h
    return { orcamentos: 0, agendaram: 0, taxa: nil } if budget.empty?

    horizon = [until_at + [Time.current - @until_at, 0].max, Time.current].min
    booked = Crm::BookingRate.entries(account, budget.values.min, horizon, lens: lens).joins(:crm_contact)
                             .where(crm_contacts: { contact_id: budget.keys })
                             .pluck('crm_contacts.contact_id', 'crm_contact_stage_logs.entered_at')
    hits = booked.select { |contact_id, at| at >= budget[contact_id] }.map(&:first).uniq.size
    { orcamentos: budget.size, agendaram: hits, taxa: ((hits.to_f / budget.size) * 100).round(1) }
  end

  def consultas_todas
    lens.tasks(account.tasks).where(task_type: 'consulta').where("tasks.title IS NULL OR tasks.title NOT LIKE '⚠️%'")
  end

  def consultas_do(since, until_at)
    lens.tasks(account.tasks).where(task_type: 'consulta', canceled_at: nil, due_at: since..until_at)
  end

  # 🩺 item 443: só a primeira consulta (avaliação) com data no período
  def avaliacoes_do(since, until_at)
    consultas_do(since, until_at).primeira_consulta.where("tasks.title IS NULL OR tasks.title NOT LIKE '⚠️%'")
  end

  def evaluation_events(key, since, until_at)
    scope = avaliacoes_do(since, until_at)
    scope = case key
            when 'confirmaram_av' then scope.where.not(confirmed_at: nil)
            when 'compareceram_av' then scope.where(attendance: 'attended')
            when 'faltaram_av' then scope.where(attendance: 'missed')
            else scope # avaliacoes_av: todas as avaliações do período
            end
    scope.pluck(:contact_id, :due_at)
  end

  # as MESMAS avaliações do período — as taxas nunca passam de 100%
  def evaluation_totals(since, until_at)
    rows = avaliacoes_do(since, until_at).pluck(:attendance, :confirmed_at)
    attended = rows.count { |att, _| att == 'attended' }
    missed = rows.count { |att, _| att == 'missed' }
    { total: rows.size, confirmaram: rows.count { |_, conf| conf.present? },
      compareceram: attended, faltaram: missed, sem_registro: rows.size - attended - missed }
  end

  # 🩺 item 443 (ele: "o período que a pessoa chegou, a curva média, o tempo médio que
  # leva para a pessoa agendar com a gente desde que ela chega a primeira vez"): para
  # quem AGENDOU no período, os dias entre o contato ser criado e a 1ª entrada na
  # coluna de agendamento no período
  def booking_lag_pairs(since, until_at)
    Crm::BookingRate.entries(account, since, until_at, lens: lens).joins(crm_contact: :contact)
                    .reorder('crm_contact_stage_logs.entered_at')
                    .pluck('crm_contacts.contact_id', 'crm_contact_stage_logs.entered_at', 'contacts.created_at')
                    .uniq(&:first).map { |_, booked_at, arrived_at| [booked_at, arrived_at] }
  end

  def lag_days(booked_at, arrived_at)
    [((booked_at - arrived_at) / 86_400.0), 0].max
  end

  def lag_stats(pairs)
    days = pairs.map { |booked_at, arrived_at| lag_days(booked_at, arrived_at) }.sort
    return { pessoas: 0, media_dias: nil, mediana_dias: nil } if days.empty?

    mid = days.size / 2
    median = days.size.odd? ? days[mid] : (days[mid - 1] + days[mid]) / 2.0
    { pessoas: days.size, media_dias: (days.sum / days.size).round(1), mediana_dias: median.round(1) }
  end

  def lag_band(booked_at, arrived_at)
    return 'mesmo_dia' if booked_at.in_time_zone(TZ).to_date == arrived_at.in_time_zone(TZ).to_date

    days = lag_days(booked_at, arrived_at)
    LAG_BANDS.find { |_, _, limit| limit.nil? || (limit.positive? && days <= limit) }.first
  end

  def arrival_slot(arrived_at)
    return 'no_periodo' if arrived_at >= @since
    return 'periodo_anterior' if !versus? && arrived_at >= @compare.since

    'antes'
  end

  def booking_lag_json(keys) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    pairs = booking_lag_pairs(@since, @until_at).select { |booked_at, _| keep_day?(booked_at.in_time_zone(TZ).to_date) }
    bands = pairs.map { |booked_at, arrived_at| lag_band(booked_at, arrived_at) }.tally
    slots = pairs.map { |_, arrived_at| arrival_slot(arrived_at) }.tally
    by_bucket = pairs.group_by { |booked_at, _| bucket_of(booked_at) }
    lag_stats(pairs).merge(
      anterior: versus? ? nil : lag_stats(booking_lag_pairs(@compare.since, @compare.until_at)),
      faixas: LAG_BANDS.map { |key, label, _| { key: key, label: label, valor: bands[key].to_i } },
      chegada: ARRIVAL_SLOTS.map { |key, label| { key: key, label: label, valor: slots[key].to_i } },
      serie_media: keys.map { |k| by_bucket[k] && lag_stats(by_bucket[k])[:media_dias] }
    )
  end

  def fecharam_scope(since, until_at)
    lens.tasks(account.tasks).where(task_type: 'cirurgia', canceled_at: nil, created_at: since..until_at)
        .where('EXISTS (SELECT 1 FROM tasks i WHERE i.account_id = tasks.account_id AND i.contact_id = tasks.contact_id ' \
               "AND i.task_type = 'consulta' AND i.surgery_indication = 'indicated' AND i.due_at <= tasks.created_at)")
  end

  def surgery_done_stage_ids
    @surgery_done_stage_ids ||= begin
      pipelines = account.crm_pipelines.includes(:stages).select { |pipeline| lens_sees_pipeline?(pipeline) }
      pipelines.flat_map { |pipeline| pipeline.stages.select { |st| st.name.to_s.match?(SURGERY_DONE_STAGE) } }.map(&:id)
    end
  end

  def lens_sees_pipeline?(pipeline)
    owner = Crm::Sources.map(account)['pipelines'][pipeline.id.to_s]
    owner.nil? ? (lens.all? || lens.own?) : lens.sees_source?(owner)
  end

  def surgery_done_logs(since, until_at)
    return Crm::StageLog.none if surgery_done_stage_ids.empty?

    lens.stage_logs(Crm::StageLog.where(stage_id: surgery_done_stage_ids, event_type: Crm::StageLogBulk::ENTERED, entered_at: since..until_at))
  end

  # ── baldes: dia até ~3 meses; depois, mês (a mesma régua da Visão geral) ──
  def by_month?
    @by_month
  end

  def bucket_of(time)
    time.in_time_zone(TZ).strftime(by_month? ? '%Y-%m' : '%Y-%m-%d')
  end

  def tally(times)
    times.compact.each_with_object(Hash.new(0)) { |time, acc| acc[bucket_of(time)] += 1 }
  end

  def bucket_keys(since, until_at)
    day = since.in_time_zone(TZ).to_date
    last = until_at.in_time_zone(TZ).to_date
    keys = []
    while day <= last
      # 📅 item 421: no balde por dia, só os dias que entram na conta (úteis ou fim de semana)
      keys << bucket_of(day.in_time_zone(TZ)) if by_month? || keep_day?(day)
      day = by_month? ? day.next_month.beginning_of_month : day + 1
    end
    keys.uniq
  end

  def bucket_label(key)
    by_month? ? "#{key[5, 2]}/#{key[2, 2]}" : "#{key[8, 2]}/#{key[5, 2]}"
  end

  def aligned(keys, size)
    keys.first(size) + Array.new([size - keys.size, 0].max)
  end

  def range_label(since, until_at)
    from = since.in_time_zone(TZ).strftime('%d/%m')
    to = until_at.in_time_zone(TZ).strftime('%d/%m')
    from == to ? from : "#{from}–#{to}"
  end
end
