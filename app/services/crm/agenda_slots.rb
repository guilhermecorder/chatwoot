# Vagas LIVRES da agenda de consultas, calculadas no servidor — mesma conta
# da Agenda/Meu Painel (janelas dos médicos × consultas marcadas × cadeados).
# Usado pelo Atendente Instagram para oferecer só horários que existem.
module Crm::AgendaSlots # rubocop:disable Metrics/ModuleLength
  TZ = ActiveSupport::TimeZone['America/Sao_Paulo']

  # espelho do DEFAULT_WINDOWS do frontend (cevicoAgenda.js) — vale enquanto
  # as janelas não forem editadas na tela (agenda_config['windows'] vazio)
  DEFAULT_WINDOWS = [
    { 'dow' => 1, 'unit' => 'paulista', 'doctor' => 'Dr. Gustavo Bittar',   'start' => '08:30', 'end' => '10:00', 'block' => 15 },
    { 'dow' => 2, 'unit' => 'paulista', 'doctor' => 'Dr. Henrique Gemelli', 'start' => '08:00', 'end' => '11:30', 'block' => 15 },
    { 'dow' => 2, 'unit' => 'paulista', 'doctor' => 'Dra. Roberta Negri',   'start' => '14:30', 'end' => '16:30', 'block' => 15 },
    # item 307 (01/10): quarta 13h–14h do Dr. Henrique = só retorno de pós-operatório; consulta a partir das 14h
    { 'dow' => 3, 'unit' => 'paulista', 'doctor' => 'Dr. Henrique Gemelli', 'start' => '13:00', 'end' => '14:00', 'block' => 15,
      'only' => ['pos_op'] },
    { 'dow' => 3, 'unit' => 'paulista', 'doctor' => 'Dr. Henrique Gemelli', 'start' => '14:00', 'end' => '17:00', 'block' => 15 },
    { 'dow' => 3, 'unit' => 'tatuape',  'doctor' => 'Dr. Gustavo Bittar',   'start' => '08:30', 'end' => '11:00', 'block' => 10 },
    { 'dow' => 4, 'unit' => 'paulista', 'doctor' => 'Dr. Gustavo Bittar',   'start' => '08:30', 'end' => '11:00', 'block' => 15 },
    { 'dow' => 5, 'unit' => 'tatuape',  'doctor' => 'Dra. Roberta Negri',   'start' => '10:30', 'end' => '13:00', 'block' => 10 }
  ].freeze

  # 'online' = teleconsulta (item 210): não é unidade física, não ocupa bloco
  UNIT_LABELS = { 'tatuape' => 'Tatuapé', 'paulista' => 'Av. Paulista', 'online' => 'Online' }.freeze
  WEEKDAYS = %w[domingo segunda terça quarta quinta sexta sábado].freeze

  # 🗂️ item 307 (01/10): FAIXA RESERVADA. Cada janela pode aceitar só alguns
  # tipos de atendimento (`only`); sem `only` aceita tudo. A IA marca CONSULTA
  # NOVA (avaliação) — então ela só enxerga as faixas que aceitam avaliação.
  RESERVABLE = %w[avaliacao retorno pos_op].freeze
  AI_MODALITY = 'avaliacao'.freeze
  MODALITY_LABELS = { 'avaliacao' => 'avaliação (consulta nova)', 'retorno' => 'retorno',
                      'pos_op' => 'retorno de pós-operatório' }.freeze

  module_function

  # janelas em vigor: as salvas na tela (ou o padrão), SEM os médicos com a
  # agenda fechada — antes do item 307 o "Fechar agenda" só valia na tela e a
  # IA continuava oferecendo os horários do médico fechado
  def windows(account)
    cfg = agenda_config(account)
    saved = Array(cfg['windows'])
    closed = Array(cfg['closed_doctors']).map(&:to_s)
    (saved.presence || DEFAULT_WINDOWS).reject { |w| closed.include?(w['doctor'].to_s) }.map do |w|
      w.merge('dow' => w['dow'].to_i, 'block' => w['block'].to_i.positive? ? w['block'].to_i : 15)
    end
  end

  # 📅 ABERTURA PONTUAL (item 375, 28/10 — Vaneide: "a Dra. Roberta pediu para
  # abrir a agenda em alguns dias específicos: 30/10 das 13h às 17h30 e 06/11
  # das 9h às 13h30"): um dia (ou um turno a mais) numa DATA só, sem mexer na
  # rotina da semana. Mesmo formato das faixas, com 'date' no lugar do 'dow'.
  # Entra na mesma régua das faixas: grade da Agenda, lista de vagas do prompt,
  # horarios_do_dia, conferência do horário e médico da faixa — para TODO robô
  # de uma vez. Cadeados (dia, unidade, médico, horário) valem em cima dela.
  def open_days(account)
    cfg = agenda_config(account)
    closed = Array(cfg['closed_doctors']).map(&:to_s)
    Array(cfg['open_days']).select { |win| open_day?(win) && closed.exclude?(win['doctor'].to_s) }.map { |win| normalize_open_day(win) }
  end

  # tem médico, das/até e uma data de verdade?
  def open_day?(win)
    win.is_a?(Hash) && win['doctor'].present? && win['start'].present? && win['end'].present? && iso_date(win['date']).present?
  end

  def normalize_open_day(win)
    date = iso_date(win['date'])
    win.merge('date' => date.to_s, 'dow' => date.wday, 'block' => win['block'].to_i.positive? ? win['block'].to_i : 15)
  end

  # "2026-10-30" → Date; qualquer outra coisa (inclusive 2026-13-45) → nil
  def iso_date(value)
    Date.iso8601(value.to_s)
  rescue ArgumentError, TypeError
    nil
  end

  # aberturas pontuais de hoje em diante (as passadas não interessam a ninguém)
  def future_open_days(account)
    today = TZ.now.to_date.to_s
    open_days(account).select { |w| w['date'] >= today }.sort_by { |w| [w['date'], w['start'].to_s] }
  end

  # 🗓️ item 415 (24/11, ele: "aumentar o espaçamento das consultas da Roberta…
  # a primeira hora para os particulares dela, das 14 às 16 para a CEVICO"):
  # VIGÊNCIA da faixa. `from`/`until` (AAAA-MM-DD, os dois inclusivos e
  # opcionais) dizem a partir de quando e até quando a faixa vale — assim a
  # grade nova entra numa data certa sem mexer nas semanas já marcadas.
  # Sem `from`/`until` a faixa vale sempre, como antes.
  def in_force?(win, day)
    day = day.to_s
    from = iso_date(win['from'])&.to_s
    till = iso_date(win['until'])&.to_s
    (from.nil? || day >= from) && (till.nil? || day <= till)
  end

  # faixa que já acabou (o `until` ficou para trás) — some do prompt
  def expired?(win)
    till = iso_date(win['until'])
    till.present? && till < TZ.now.to_date
  end

  # 🚫 item 415: faixa SEM ENCAIXE (`solo`) — um paciente por horário, de
  # qualquer tipo. Retorno e pós-op também travam o horário (o item 330b deixava
  # a IA pôr uma avaliação em cima deles, e o atraso do médico vinha daí).
  # 🗂️ 28/11: é a única faixa que NÃO se divide nas agendas independentes.
  def solo?(win)
    ActiveModel::Type::Boolean.new.cast(win['solo']) == true
  end

  # ⏱️ item 431 (29/11, ele: "tem médicos que são muito ágeis, eu poderia fazer consulta de
  # 10 minutos… quero organizar o tempo e o bloco por aqui, e o prompt acompanhe este
  # comando"): RITMO PRÓPRIO. O bloco escolhido no DIA ABERTO (e na faixa da semana
  # marcada com "os robôs seguem este bloco") passa a ser o ritmo da AVALIAÇÃO naquele
  # período, para a grade e para todo robô: uma avaliação por bloco e até 60 ÷ bloco
  # por hora (10 min = 6 por hora). Sem ritmo próprio vale o ritmo geral da clínica
  # (15 min, 4 por hora). Retorno e pós-op seguem a grade deles; a faixa sem encaixe
  # (item 415) já era agenda única e continua igual.
  def paced?(win)
    !solo?(win) && (win['date'].present? || truthy?(win['own_pace']))
  end

  # teto de avaliações por hora de um período com ritmo próprio
  def pace_cap(win)
    block = win['block'].to_i
    block.positive? ? (60.0 / block).ceil : HOURLY_DEFAULT
  end

  def reserved_for(win)
    Array(win['only']).map(&:to_s) & RESERVABLE
  end

  def accepts?(win, modality)
    only = reserved_for(win)
    only.empty? || only.include?(modality.to_s)
  end

  # tipo do atendimento que a IA está REMARCANDO: retorno e pós-operatório
  # seguem as faixas deles; todo o resto é tratado como consulta nova
  def slot_modality(task)
    modality = task&.modality.to_s
    RESERVABLE.include?(modality) ? modality : AI_MODALITY
  end

  # faixas onde a IA pode pôr um atendimento deste tipo. Consulta nova: toda
  # faixa que aceita avaliação. Retorno / pós-operatório: havendo faixa
  # DEDICADA ao tipo (ex.: quarta 13h–14h = só pós-operatório), a IA usa só as
  # dedicadas — é o que mantém o pós-operatório fora do período das consultas.
  # Sem faixa dedicada, vale qualquer faixa que aceite o tipo.
  def windows_for(account, modality)
    by_modality(windows(account), modality)
  end

  # item 375: as aberturas pontuais seguem a mesma regra de tipo das faixas
  def open_windows_for(account, modality)
    by_modality(open_days(account), modality)
  end

  def by_modality(wins, modality)
    if modality.to_s != AI_MODALITY
      dedicated = wins.select { |w| reserved_for(w).include?(modality.to_s) }
      return dedicated if dedicated.any?
    end
    wins.select { |w| accepts?(w, modality) }
  end

  # horizonte máximo de "agendamento futuro" (item 200: qualquer data futura
  # dentro das janelas vale; a lista do prompt mostra os primeiros dias e a
  # ferramenta horarios_do_dia busca um dia específico até este limite)
  MAX_FUTURE_DAYS = 120

  # vagas livres dos próximos N dias, no máximo `per_window` por janela/dia.
  # Devolve [{date:, time:, unit:, doctor:}]
  def free_slots(account, days: 10, per_window: 3, modality: AI_MODALITY)
    now = TZ.now
    ctx = slot_context(account, now.to_date, now.to_date + days, modality: modality)
    slots = (0..days).flat_map { |offset| day_slots(ctx, now.to_date + offset, per_window: per_window) }
    balance(ctx, slots, now.to_date).map { |s| s.except(:load) }
  end

  # vagas livres de UM dia (qualquer data futura até MAX_FUTURE_DAYS), opcionalmente
  # só de uma unidade. Devolve [] para dia sem janela, fechado ou no passado.
  def free_slots_on(account, date, unit: nil, per_window: 100, modality: AI_MODALITY)
    date = date.to_date
    today = TZ.now.to_date
    return [] if date < today || date > today + MAX_FUTURE_DAYS

    ctx = slot_context(account, date, date, modality: modality)
    day_slots(ctx, date, per_window: per_window).select { |s| unit.blank? || s[:unit] == unit }
  end

  # item 255 (26/09): agendamento do Oftalmofácil OCUPA o horário da unidade
  # dele por sobreposição de tempo (mesma duração padrão da tela da Agenda) —
  # a IA nunca oferece nem grava em cima de um paciente do hub
  HUB_DURATION = { 'cirurgia' => 60, 'exames' => 30 }.freeze

  def hub_busy(account, from_date, to_date)
    account.tasks.where(source: 'oftalmofacil', canceled_at: nil, archived_at: nil)
           .where.not(unit: [nil, ''])
           .where(due_at: TZ.parse(from_date.to_s).beginning_of_day..TZ.parse(to_date.to_s).end_of_day)
           .pluck(:due_at, :unit, :task_type, :modality)
           .map do |due, unit, type, modality|
             at = due.in_time_zone(TZ)
             start = (at.hour * 60) + at.min
             mins = HUB_DURATION[type] || HUB_DURATION[modality] || 15
             { date: at.to_date, unit: unit, from: start, to: start + mins, kind: hub_kind(type, modality) }
           end
  end

  # 🪑 item 330b (06/10, regra dele: "deixar a IA agendar consulta de avaliação
  # encaixada no mesmo horário de retorno, pós-op ou exame — 1 a mais por horário"):
  # retorno e pós-op são consultas "flexíveis": não travam o horário para a IA.
  # O horário só fecha quando já tem uma avaliação (ou consulta sem tipo) nele.
  SOFT_MODALITIES = %w[retorno pos_op].freeze

  # cirurgia × exame × flexível × consulta (de qual agenda o item do hub é e se trava o horário)
  def hub_kind(type, modality)
    return 'cirurgia' if type == 'cirurgia'
    return 'exames' if modality == 'exames'

    SOFT_MODALITIES.include?(modality) ? 'flexivel' : 'consulta'
  end

  # 🗂️ AGENDAS INDEPENDENTES (28/11, ele: "a agenda de avaliações é uma página em
  # branco… 4 horários por hora, a cada 15 minutos… pós-operatório e retorno têm
  # a própria agenda, de 10 em 10 minutos… não deve haver choque de agenda"):
  # cada faixa do médico vira DUAS grades que se sobrepõem na tela mas não
  # disputam horário — 'avaliacao' (consulta nova, e consulta sem tipo) a cada
  # 15 min e 'retorno' (retorno + pós-operatório) a cada 10 min. Exame e
  # cirurgia já tinham agenda própria (itens 219 e 330). O `block` da faixa
  # deixa de valer para o médico; os minutos de cada grade são da conta
  # (Agenda → Configurações → Faixas de horário). Faixa reservada (`only`)
  # continua valendo: "só pós-operatório" = só a grade de retorno/pós-op.
  # Faixa SEM ENCAIXE (item 415, Dra. Roberta) segue AGENDA ÚNICA, como antes:
  # bloco da faixa e um paciente por horário, de qualquer tipo — ela existe
  # justamente para o retorno/pós-op ocupar o horário de quem atrasa.
  EVALUATION_LANE = 'avaliacao'.freeze
  FOLLOWUP_LANE = 'retorno'.freeze
  LANES = [EVALUATION_LANE, FOLLOWUP_LANE].freeze
  LANE_STEP_DEFAULTS = { EVALUATION_LANE => 15, FOLLOWUP_LANE => 10 }.freeze
  LANE_STEP_KEYS = { EVALUATION_LANE => 'evaluation_block', FOLLOWUP_LANE => 'followup_block' }.freeze
  STEP_RANGE = (5..60)

  # de qual grade do médico é este tipo de atendimento
  def lane_of(modality)
    SOFT_MODALITIES.include?(modality.to_s) ? FOLLOWUP_LANE : EVALUATION_LANE
  end

  # { 'avaliacao' => 15, 'retorno' => 10 } — o que está salvo ou o padrão
  def lane_steps_from(cfg)
    LANES.index_with do |lane|
      n = cfg.to_h[LANE_STEP_KEYS[lane]].to_i
      STEP_RANGE.cover?(n) ? n : LANE_STEP_DEFAULTS[lane]
    end
  end

  # minutos de chegada de quem OCUPA a grade, por "AAAA-MM-DD|unidade" (consulta
  # sem unidade fica em "AAAA-MM-DD|" e ocupa todas). Avaliação: consulta nova,
  # consulta sem tipo, OftalmoFácil e consulta externa (item 420). Retorno:
  # retorno e pós-operatório. Exame e teleconsulta não entram em nenhuma.
  # 🧩 item 441: cada chegada vai como [minuto, médico gravado] (ver `counts_for?`)
  def lane_busy(account, from_date, to_date, lane)
    scope = account.tasks.where(task_type: Task::AGENDA_CONSULT_TYPES, canceled_at: nil)
                   .where(due_at: TZ.parse(from_date.to_s).beginning_of_day..TZ.parse(to_date.to_s).end_of_day)
    scope = if lane == FOLLOWUP_LANE
              scope.where(modality: SOFT_MODALITIES)
            else
              scope.where('tasks.modality IS NULL OR tasks.modality NOT IN (?)', NOT_EVALUATION)
            end
    scope.where.not(unit: 'online').pluck(:due_at, :unit, :doctor).each_with_object({}) do |(due, unit, doctor), out|
      at = due.in_time_zone(TZ)
      (out["#{at.to_date}|#{unit}"] ||= []) << [(at.hour * 60) + at.min, doctor]
    end
  end

  # quantos da grade chegam neste horário (do início do bloco até o próximo);
  # na faixa sem encaixe (agenda única) contam as duas grades
  # 🧩 item 441: com dois médicos no mesmo horário da unidade, cada um conta só os dele
  # (consulta sem unidade continua ocupando todas)
  def lane_count(ctx, day, win, hhmm)
    start = hm_to_min(hhmm)
    finish = start + win['block'].to_i
    maps = solo?(win) ? [ctx[:lane_busy], ctx[:other_busy]] : [ctx[:lane_busy]]
    maps.compact.sum do |map|
      [win['unit'], ''].uniq.sum do |unit|
        list = Array(map["#{day}|#{unit}"])
        list = owned(ctx, day, win, list) if unit.present?
        list.count { |m, _doc| m >= start && m < finish }
      end
    end
  end

  # 🧩 item 441 (30/11, ele, sobre 07/12 na Paulista — Dr. Gustavo 13:00–15:00 e Dr. Henrique
  # 13:15–16:30: "são agendas independentes, não é para isso acontecer"): DONO DO HORÁRIO.
  # A ocupação era contada por unidade e os pacientes de um médico tiravam vaga do outro.
  # Regra conservadora — só muda quando DOIS médicos cobrem o mesmo minuto na unidade:
  # a consulta pesa só na faixa do médico gravado nela; sem médico (ou com o nome de quem
  # não atende ali naquele minuto), na do primeiro. Um médico só cobrindo: conta para
  # qualquer faixa da unidade, como sempre (o médico gravado nem é olhado).
  def counts_for?(ctx, day, win, minute, doctor)
    docs = owners_at(ctx, day, win['unit'], minute)
    return true if docs.empty? # fora de qualquer faixa: pesa na unidade inteira, como sempre
    # um médico só naquele minuto: é dele, seja qual for o nome gravado — e NÃO entra na conta
    # da hora de outro médico da unidade que ainda não começou (ou já terminou) de atender
    return win['doctor'] == docs.first if docs.size == 1

    win['doctor'] == (docs.include?(doctor) ? doctor : docs.first)
  end

  # as chegadas [minuto, médico] da unidade que pesam NESTA faixa
  def owned(ctx, day, win, list)
    list.select { |m, doc| counts_for?(ctx, day, win, m, doc) }
  end

  # médicos (distintos, na ordem das faixas) com faixa neste minuto da unidade
  # 🔒 item 442: o médico FECHADO no dia continua dono dos pacientes dele (fechar é
  # parar de agendar, não passar os pacientes para o outro médico da unidade); a oferta
  # de horário livre continua saindo só das faixas abertas (`window_blocked?` em day_slots)
  def owners_at(ctx, day, unit, minute)
    all_windows_of_day(ctx, day)
      .select { |w| w['unit'] == unit && minute >= hm_to_min(w['start']) && minute < hm_to_min(w['end']) }
      .pluck('doctor').uniq
  end

  # faixas efetivas do dia COM as fechadas (só para saber de quem é cada paciente)
  def all_windows_of_day(ctx, day)
    day = day.to_date
    (ctx[:all_day_windows] ||= {})[day.to_s] ||= windows_on(ctx, day)
  end

  # a faixa na grade deste tipo: sem encaixe = agenda única (bloco da própria faixa)
  # ⏱️ item 431: período com RITMO PRÓPRIO mantém o bloco dele na grade de avaliação
  def lane_window(win, step, lane = nil)
    return win if solo?(win) || (lane == EVALUATION_LANE && paced?(win))

    win.merge('block' => step)
  end

  # cadeados de horário: [{date:, min:, unit:, lane:}] (lane nil = os antigos, fecham as duas grades)
  def lock_list(cfg)
    Array(cfg['blocked']).filter_map do |b|
      next unless b.is_a?(Hash) && b['date'].present? && b['time'].to_s.include?(':')

      { date: b['date'].to_s, min: hm_to_min(b['time'].to_s), unit: b['unit'].to_s, lane: b['lane'].presence }
    end
  end

  # o cadeado cai dentro deste horário da grade? (um cadeado antigo das 08:10 fecha
  # a avaliação das 08:00 — 08:00 a 08:14 — e o retorno das 08:10)
  def slot_locked?(ctx, day, hhmm, win)
    start = hm_to_min(hhmm)
    finish = start + win['block'].to_i
    Array(ctx[:locks]).any? do |l|
      l[:date] == day.to_s && l[:unit] == win['unit'].to_s && lock_lane_ok?(ctx, win, l) && l[:min] >= start && l[:min] < finish
    end
  end

  # cadeado antigo (sem agenda) ou faixa sem encaixe = vale para tudo; senão só na agenda dele
  def lock_lane_ok?(ctx, win, lock)
    lock[:lane].nil? || solo?(win) || lock[:lane] == ctx[:lane]
  end

  # ⏱️ item 367 (23/10, ele: "o comparecimento aumentou… muitos agendamentos
  # acumulados nas primeiras horas e sobrando horários no desenrolar do dia —
  # limitar em 4 avaliações por hora, em todos os horários, e ir distribuindo"):
  # cada unidade recebe no máximo N avaliações por hora (padrão 4; editável em
  # Agenda → Configurações → Faixas de horário). Contam as avaliações e as
  # consultas sem tipo — inclusive as do OftalmoFácil (decisão dele). NÃO contam
  # exame (agenda das meninas), retorno e pós-op (marcados à mão) e teleconsulta.
  # Vale para todo robô que oferece ou grava horário (todos passam por aqui).
  HOURLY_DEFAULT = 4
  HOURLY_RANGE = (1..20)
  NOT_EVALUATION = %w[exames retorno pos_op teleconsulta].freeze

  def hourly_cap(account)
    cap_from(agenda_config(account))
  end

  def cap_from(cfg)
    n = cfg.to_h['hourly_evaluations'].to_i
    HOURLY_RANGE.cover?(n) ? n : HOURLY_DEFAULT
  end

  # "2026-10-27|08|tatuape" — a hora cheia de uma unidade
  def hour_key(day, hhmm, unit)
    "#{day}|#{hhmm.to_s[0, 2]}|#{unit}"
  end

  # avaliações já marcadas em cada unidade × hora do intervalo
  def evaluations_per_hour(account, from_date, to_date)
    evaluation_times(account, from_date, to_date).each_with_object(Hash.new(0)) do |(at, unit, _doctor), out|
      out[hour_key(at.to_date, at.strftime('%H'), unit)] += 1
    end
  end

  # [horário local, unidade, médico] de cada avaliação marcada no intervalo
  def evaluation_times(account, from_date, to_date)
    account.tasks.where(task_type: 'consulta', canceled_at: nil, archived_at: nil)
           .where.not(unit: [nil, ''])
           .where('tasks.modality IS NULL OR tasks.modality NOT IN (?)', NOT_EVALUATION)
           .where(due_at: TZ.parse(from_date.to_s).beginning_of_day..TZ.parse(to_date.to_s).end_of_day)
           .pluck(:due_at, :unit, :doctor)
           .map { |due, unit, doctor| [due.in_time_zone(TZ), unit, doctor] }
  end

  # 🩺 AGENDAMENTO EFICIENTE 1.0 (27/11, combinado do Guilherme com o Dr. Henrique):
  # a avaliação é a consulta demorada (≈ 3× um retorno ou um pós-op tranquilo).
  # Além do teto por hora, as avaliações vão UMA A CADA 15 MINUTOS: cada quarto
  # de hora do relógio (08:00–08:14, 08:15–08:29…) recebe no máximo N avaliações
  # por unidade (padrão 1; o Dr. Henrique tolera até 2 "no mesmo horário").
  # Retorno, pós-op e exame continuam livres — misturar é bom (enquanto um
  # dilata, o médico vê outro). Com a faixa de 10 em 10 minutos, isso impede
  # 08:00 + 08:10 de avaliação, mas mantém as 4 por hora.
  QUARTER_DEFAULT = 1
  QUARTER_RANGE = (1..3)
  # o que a TELA faz quando a equipe passa do limite: 'block' = atendente não marca
  # (administrador encaixa, confirmando); 'warn' = só avisa e deixa (como no item 367)
  # 🙋 item 430 (29/11, ele: "uma coisa é o parâmetro que a IA agenda; a outra é a
  # flexibilidade que a equipe tem de remanejar as agendas… se quiserem colocar os dois
  # no mesmo horário, tudo bem"): 'free' = a equipe encaixa à vontade, o formulário só
  # mostra o aviso (sem travar nem perguntar). É o padrão; os robôs seguem a regra sempre.
  SCREEN_MODES = %w[free warn block].freeze
  SCREEN_MODE_DEFAULT = 'free'.freeze

  def quarter_cap(account)
    quarter_cap_from(agenda_config(account))
  end

  def quarter_cap_from(cfg)
    n = cfg.to_h['quarter_evaluations'].to_i
    QUARTER_RANGE.cover?(n) ? n : QUARTER_DEFAULT
  end

  def screen_mode_from(cfg)
    mode = cfg.to_h['evaluation_screen_mode'].to_s
    SCREEN_MODES.include?(mode) ? mode : SCREEN_MODE_DEFAULT
  end

  # "2026-10-27|32|tatuape" — o quarto de hora (minuto do dia ÷ 15) de uma unidade
  def quarter_key(day, hhmm, unit)
    "#{day}|#{hm_to_min(hhmm.to_s) / 15}|#{unit}"
  end

  def evaluations_per_quarter(account, from_date, to_date)
    evaluation_times(account, from_date, to_date).each_with_object(Hash.new(0)) do |(at, unit, _doctor), out|
      out[quarter_key(at.to_date, at.strftime('%H:%M'), unit)] += 1
    end
  end

  # o que passa do combinado com a avaliação já gravada neste horário — usado na
  # nota do Secretário. [] = tudo dentro da regra.
  # 🧩 item 441: `doctor:` (opcional) = o médico da consulta; com dois médicos no mesmo
  # horário da unidade, a conta é a da faixa dele (sem ele, a da primeira faixa)
  def evaluation_excess(account, starts_at, unit, doctor: nil)
    at = starts_at.in_time_zone(TZ)
    hhmm = at.strftime('%H:%M')
    ctx = slot_context(account, at.to_date, at.to_date)
    win = covering_window(ctx, at, unit, doctor: doctor)
    hour, quarter = excess_counts(ctx, at, unit, win)
    # ⏱️ item 431: período com ritmo próprio só responde pelo teto da hora dele
    return [pace_excess(win, at, hour)].compact if win && paced?(win)

    [hour_excess(account, at, hour), quarter_excess(account, hhmm, quarter)].compact
  end

  # [avaliações na hora cheia, no quarto de hora] — na faixa do médico (item 441) ou,
  # fora de qualquer faixa, na unidade inteira, como antes
  def excess_counts(ctx, at, unit, win)
    day = at.to_date
    hhmm = at.strftime('%H:%M')
    return [hour_count(ctx, day, win, hhmm), quarter_count(ctx, day, win, hhmm)] if win

    minute = hm_to_min(hhmm)
    list = Array(ctx[:evals]["#{day}|#{unit}"]).map(&:first)
    [list.count { |m| m / 60 == minute / 60 }, list.count { |m| m / 15 == minute / 15 }]
  end

  def paced_window_at(account, at, unit, doctor: nil)
    win = covering_window(slot_context(account, at.to_date, at.to_date), at, unit, doctor: doctor)
    win if win && paced?(win)
  end

  def pace_excess(win, at, count)
    cap = pace_cap(win)
    "às #{at.strftime('%H')}h ficaram #{count} avaliações (o ritmo deste período é de até #{cap} por hora)" if count > cap
  end

  # nota do Secretário quando as avaliações ficam acumuladas (nil = nada a avisar)
  def evaluation_note(account, starts_at, unit, doctor: nil)
    return nil if unit.blank? || starts_at.blank?

    issues = evaluation_excess(account, starts_at, unit, doctor: doctor)
    "⚠️ Avaliações acumuladas: #{issues.join('; ')}. Se o paciente puder, ofereça um horário mais espaçado." if issues.any?
  end

  def hour_excess(account, at, count)
    cap = hourly_cap(account)
    "às #{at.strftime('%H')}h ficaram #{count} avaliações (o limite é #{cap} por hora)" if count > cap
  end

  def quarter_excess(account, hhmm, count)
    cap = quarter_cap(account)
    return if count <= cap

    first = (hm_to_min(hhmm) / 15) * 15
    "entre #{min_to_hm(first)} e #{min_to_hm(first + 14)} ficaram #{count} avaliações " \
      "(o combinado é #{cap == 1 ? 'uma' : cap} a cada 15 minutos)"
  end

  # item 297 (30/09): na janela do MÉDICO o agendamento ocupa SÓ o bloco em que
  # começa — a mesma regra da tela. Antes a duração presumida (cirurgia 60,
  # exame 30, consulta 15) tomava 2 ou 3 blocos de 10 min e a IA deixava de
  # oferecer horário que estava livre.
  # 🔪 item 330 (06/10): cirurgia e exame do hub NÃO ocupam a janela do médico —
  # cirurgia é agenda independente (sala cirúrgica) e exame tem a agenda própria;
  # a janela do médico é só de consultas (a tela da Agenda segue a mesma regra).
  def hub_overlap?(ctx, day, hhmm, win) # rubocop:disable Metrics/CyclomaticComplexity
    start = hm_to_min(hhmm)
    finish = start + win['block'].to_i
    ctx[:hub_busy].any? do |b|
      next false unless b[:date] == day && b[:unit] == win['unit']
      # 🗂️ agendas independentes: o paciente do hub só ocupa a grade do tipo dele
      # (na faixa sem encaixe, agenda única, avaliação e retorno/pós-op ocupam)
      next hub_kinds(ctx, win).include?(b[:kind]) && b[:from] >= start && b[:from] < finish if win['doctor'].present?

      b[:from] < finish && b[:to] > start
    end
  end

  def hub_kinds(ctx, win)
    return %w[consulta flexivel] if solo?(win)

    [ctx[:lane] == FOLLOWUP_LANE ? 'flexivel' : 'consulta']
  end

  def hm_to_min(hhmm)
    hours, mins = hhmm.split(':').map(&:to_i)
    (hours * 60) + mins
  end

  # tudo o que a conta de vagas precisa, calculado UMA vez para o intervalo
  # rubocop:disable Metrics/AbcSize, Metrics/MethodLength, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
  def slot_context(account, from_date, to_date, modality: AI_MODALITY)
    cfg = agenda_config(account)
    evaluation = modality.to_s == AI_MODALITY
    # 🗂️ agendas independentes: a grade deste tipo (avaliação 15 min · retorno/pós-op 10 min)
    lane = lane_of(modality)
    step = lane_steps_from(cfg)[lane]
    {
      hub_busy: hub_busy(account, from_date, to_date),
      now: TZ.now,
      lane: lane,
      # item 307: só as faixas deste tipo de atendimento — já na grade dele
      wins: windows_for(account, modality).map { |w| lane_window(w, step, lane) },
      # item 375: aberturas pontuais (com 'date') — somam às faixas da semana
      open: open_windows_for(account, modality).map { |w| lane_window(w, step, lane) },
      # 🧩 item 441: médico+unidade+data com o horário do dia ajustado (`replace`)
      replaced: replaced_keys(account),
      locks: lock_list(cfg),
      blocked_days: Array(cfg['blocked_days']).select { |b| b.is_a?(String) }.to_set,
      # item 267: fechamentos de PARTE do dia (uma unidade ou um médico)
      blocked_parts: Array(cfg['blocked_days']).select { |b| b.is_a?(Hash) },
      # item 367: só a CONSULTA NOVA respeita o teto por hora (retorno e pós-op seguem as faixas deles)
      # 🧩 item 441: a contagem por hora e por quarto de hora sai de `evals` (por médico)
      cap: evaluation ? hourly_cap(account) : nil,
      # 🩺 Agendamento Eficiente 1.0: avaliação uma a cada 15 min (só para CONSULTA NOVA)
      quarter_cap: evaluation ? quarter_cap(account) : nil,
      # ⚖️ item 422: régua de carga (alvo/teto por médico e período) e espaçamento.
      # O equilíbrio entre dias vale só para CONSULTA NOVA; o espaçamento, para todo robô.
      balance: evaluation ? balance_config(account) : nil,
      # 🩺 Agendamento Eficiente 1.0: o espaçamento olha só as AVALIAÇÕES (retorno,
      # pós-op e exame podem dividir o horário — "enquanto um dilata, o médico vê outro")
      spacing: evaluation && (balance_config(account)&.fetch('spacing', false) || false),
      evals: evaluation_minutes_by_day(account, from_date, to_date),
      # 🗂️ quem ocupa a grade deste tipo — e só ela (exame tem agenda própria desde o
      # item 330; desde 28/11 retorno/pós-op também: não travam nem são travados
      # pela avaliação). 🚪 item 420: consulta externa ocupa a grade de avaliação.
      lane_busy: lane_busy(account, from_date, to_date, lane),
      other_busy: lane_busy(account, from_date, to_date, (LANES - [lane]).first)
    }
  end
  # rubocop:enable Metrics/AbcSize, Metrics/MethodLength, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity

  # faixas em vigor NESTE dia: as da semana (nunca no fim de semana) + as
  # aberturas pontuais com esta data (item 375 — um sábado aberto de propósito vale)
  # 🧹 item 432: quando o dia aberto cobre um trecho da faixa da semana do MESMO
  # médico e unidade, naquele dia vale só o dia aberto nesse trecho (ver `uncovered`)
  # 🧩 item 441: hoje a regra é "um bloco por médico no dia" (ver `effective_windows`)
  def windows_on(ctx, day)
    open = Array(ctx[:open]).select { |w| w['date'] == day.to_s }
    effective_windows(weekly_on(ctx[:wins], day), open, day, ctx[:replaced])
  end

  # faixas da SEMANA em vigor neste dia (nunca no fim de semana)
  def weekly_on(wins, day)
    return [] if day.saturday? || day.sunday?

    wins.select { |w| w['dow'] == day.wday && in_force?(w, day) }
  end

  # 🧩 item 441 (30/11, ele: a equipe abriu horário a mais num dia em que o médico já atende
  # — quinta 08:30–11:00 do Dr. Gustavo + abertura 10/12 09:00–15:00 — "é para estender o
  # bloco dele naquele dia, não fazer duas agendas"): FAIXAS EFETIVAS DO DIA, a régua única
  # de vagas, carga, médico do horário e prompt.
  # (1) SUBSTITUIÇÃO: abertura com `replace` ("ajustar horário deste dia") = os turnos dessa
  #     data SÃO a agenda do médico na unidade — a faixa da semana dele sai (estende E encurta).
  # (2) UNIÃO: abertura que sobrepõe ou encosta numa faixa da semana (ou noutra abertura) do
  #     mesmo médico, unidade, `solo` e `only` vira UM bloco só, no ritmo da abertura. Duas
  #     faixas da semana entre si nunca se juntam (são separadas de propósito); turnos com
  #     intervalo vazio entre eles continuam dois blocos. Sem união possível vale o recorte
  #     do item 432 (`uncovered`). Dia sem abertura: as faixas da semana, os mesmos objetos.
  def effective_windows(weekly, open, day, replaced)
    weekly = without_replaced(weekly, day, replaced)
    return weekly if open.empty?

    items = weekly + open
    groups = merge_groups(items, weekly.size)
    done = Set.new
    items.each_index.flat_map do |i|
      if groups[i].size > 1
        done.add?(groups[i].first) ? [merged_window(groups[i], items, weekly.size, day)] : []
      else
        i < weekly.size ? uncovered(items[i], open) : [items[i]]
      end
    end
  end

  # a faixa da semana sai do dia em que o médico teve o horário ajustado (`replace`)
  def without_replaced(weekly, day, replaced)
    return weekly if replaced.blank?

    weekly.reject { |w| replaced.include?(replace_key(day, w)) }
  end

  # "AAAA-MM-DD|médico|unidade" das aberturas com `replace` (item 441)
  def replaced_keys(account)
    open_days(account).select { |w| truthy?(w['replace']) }.to_set { |w| replace_key(w['date'], w) }
  end

  def replace_key(day, win)
    "#{day}|#{win['doctor']}|#{win['unit']}"
  end

  # para cada faixa, os índices (em ordem) de quem fica no mesmo bloco que ela
  def merge_groups(items, weekly_count) # rubocop:disable Metrics/AbcSize
    root = (0...items.size).to_a
    find = ->(i) { root[i] == i ? i : (root[i] = find.call(root[i])) }
    (0...items.size).to_a.combination(2).each do |i, j|
      # j < weekly_count = as duas são da semana: nunca se juntam sozinhas
      root[find.call(j)] = find.call(i) if j >= weekly_count && joinable?(items[i], items[j])
    end
    (0...items.size).map { |i| (0...items.size).select { |k| find.call(k) == find.call(i) } }
  end

  # mesmo médico, unidade, sem encaixe e reserva, e um pedaço sobrepõe ou encosta no outro
  def joinable?(one, two)
    one['doctor'] == two['doctor'] && one['unit'] == two['unit'] && solo?(one) == solo?(two) &&
      reserved_for(one).sort == reserved_for(two).sort &&
      hm_to_min(one['start']) <= hm_to_min(two['end']) && hm_to_min(two['start']) <= hm_to_min(one['end'])
  end

  # o bloco unido: do menor início ao maior fim, no ritmo (e demais campos) da abertura que
  # cobre mais minutos (empate = a que começa antes); leva a data, então tem ritmo próprio
  def merged_window(group, items, weekly_count, day) # rubocop:disable Metrics/AbcSize
    members = group.map { |k| items[k] }
    opens = group.select { |k| k >= weekly_count }.map { |k| items[k] }
    base = opens.min_by { |w| [hm_to_min(w['start']) - hm_to_min(w['end']), hm_to_min(w['start'])] }
    base.merge('start' => min_to_hm(members.map { |w| hm_to_min(w['start']) }.min),
               'end' => min_to_hm(members.map { |w| hm_to_min(w['end']) }.max),
               'date' => day.to_s, 'extends_week' => members.size > opens.size)
  end

  # 🧹 item 432 (30/11, visto em produção: "quinta 10/12 · Dr. Gustavo Bittar: 09:30,
  # 10:00, 10:15, 10:00, 11:15, 12:15" — o mesmo horário duas vezes e duas grades
  # misturadas, porque o dia aberto caía em cima da faixa da semana do mesmo médico):
  # a faixa da semana SAI do trecho que o dia aberto do mesmo médico e unidade cobre;
  # sobram só os pedaços de antes e de depois. O dia aberto é a ordem mais específica
  # (tem data e ritmo próprio, item 431), então é ele que manda no trecho. O pedaço de
  # depois recomeça no próximo horário da grade da própria faixa. Sem sobreposição a
  # faixa volta intacta (o mesmo objeto): nada muda nos outros dias.
  def uncovered(win, open)
    covers = covering_spans(win, open)
    return [win] if covers.empty?

    cursor = hm_to_min(win['start'])
    last = hm_to_min(win['end'])
    pieces = []
    covers.each do |from, to|
      pieces << [cursor, from] if from > cursor
      cursor = [cursor, grid_ceil(win, to)].max
    end
    pieces << [cursor, last] if cursor < last
    pieces.map { |from, to| win.merge('start' => min_to_hm(from), 'end' => min_to_hm(to)) }
  end

  # trechos [início, fim), em minutos, em que um dia aberto do mesmo médico e unidade cai dentro da faixa
  def covering_spans(win, open)
    first = hm_to_min(win['start'])
    last = hm_to_min(win['end'])
    open.select { |o| o['doctor'] == win['doctor'] && o['unit'] == win['unit'] }
        .map { |o| [hm_to_min(o['start']), hm_to_min(o['end'])] }
        .select { |from, to| from < last && to > first }.sort
  end

  # o primeiro horário da grade da faixa que começa neste minuto ou depois dele
  def grid_ceil(win, minute)
    first = hm_to_min(win['start'])
    block = win['block'].to_i
    return minute if block <= 0 || minute <= first

    first + (((minute - first).to_f / block).ceil * block)
  end

  def day_slots(ctx, day, per_window:) # rubocop:disable Metrics/CyclomaticComplexity
    return [] if ctx[:blocked_days].include?(day.to_s)

    slots = windows_on(ctx, day).reject { |w| window_blocked?(ctx, day, w) }.flat_map do |win|
      load = window_load(ctx, day, win)
      # item 422: período do médico no limite de encaixe → nenhum robô marca mais nele
      next [] if ctx[:balance] && load >= ctx[:balance]['insist']

      free = []
      each_slot(win) { |hm| free << hm if slot_free?(ctx, day, win, hm) }
      spread(ctx, day, win, free, per_window).map { |hm| { date: day, time: hm, unit: win['unit'], doctor: win['doctor'], load: load } }
    end
    tidy_slots(slots)
  end

  # 🧹 item 432: rede de segurança da lista — o mesmo horário do mesmo médico e unidade
  # nunca sai duas vezes (duas aberturas, ou duas faixas, uma em cima da outra) e os
  # horários de cada médico saem juntos, na ordem do relógio. A ordem dos médicos é a de
  # sempre (a das faixas); dia sem sobreposição sai igual a antes.
  def tidy_slots(slots)
    slots.uniq { |s| [s[:unit], s[:doctor], s[:time]] }
         .group_by { |s| [s[:unit], s[:doctor]] }.values
         .flat_map { |list| list.sort_by { |s| s[:time] } }
  end

  def slot_free?(ctx, day, win, hhmm) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    return false if TZ.parse("#{day} #{hhmm}") <= ctx[:now]
    return false if slot_locked?(ctx, day, hhmm, win)
    return false if taken?(ctx, day, hhmm, win) || hub_overlap?(ctx, day, hhmm, win)
    return false if ctx[:spacing] && !spaced?(ctx, day, win, hhmm)

    # ⏱️ item 431: no período com ritmo próprio vale "uma por bloco" (o taken? acima) e o
    # teto da hora é o do bloco (10 min = 6); no resto, o ritmo geral (1 a cada 15 min, 4/h)
    paced = paced?(win)
    # 🧩 item 441: teto por hora e por quarto de hora contados por médico (dono do horário)
    return false if ctx[:quarter_cap] && !paced && quarter_count(ctx, day, win, hhmm) >= ctx[:quarter_cap]

    cap = ctx[:cap] && paced ? pace_cap(win) : ctx[:cap]
    cap.nil? || hour_count(ctx, day, win, hhmm) < cap
  end

  # já tem alguém DESTA grade neste horário? (robô nunca encaixa: um por horário).
  # 🗂️ 28/11: o retorno/pós-op não trava a avaliação, nem o contrário — por isso a
  # faixa SEM ENCAIXE (item 415) passou a valer dentro de cada grade
  def taken?(ctx, day, hhmm, win)
    lane_count(ctx, day, win, hhmm).positive?
  end

  # item 367: em vez dos N primeiros horários do dia (que enchiam a manhã),
  # uma vaga por hora, começando pelas horas MAIS VAZIAS, até completar N;
  # a lista volta na ordem do relógio
  def spread(ctx, day, win, free, limit)
    return free if free.size <= limit

    by_hour = free.group_by { |hm| hm[0, 2] }
    hours = by_hour.keys.sort_by { |hh| [hour_count(ctx, day, win, "#{hh}:00"), hh] }
    # rodadas: a 1ª vaga de cada hora (da mais vazia para a mais cheia), depois a 2ª…
    rounds = by_hour.values.map(&:size).max
    picked = (0...rounds).flat_map { |i| hours.filter_map { |hh| by_hour[hh][i] } }
    picked.first(limit).sort
  end

  # ⚖️ item 422 (26/11, ele: "a quinta foi 97%… pacientes chateados com demora,
  # alguns chegaram juntos no mesmo horário… buscar 85% do dia… primeiro 80, depois
  # 85, depois 90… se num horário tem duas pessoas, o outro horário tem que estar
  # liberado"). Medido na produção (23–27/11): na quinta 26/11, 40 pacientes em 26
  # horários e 14 horários com 2 — retorno/pós-op com avaliação em cima (item 330b),
  # o Secretário gravando o horário combinado na conversa e a equipe na tela.
  #
  # CARGA = pacientes ÷ horários do período do médico (faixa), em %: o encaixe
  # conta (2 no mesmo horário = 2), por isso pode passar de 100. Entram consulta,
  # retorno, pós-op, OftalmoFácil e consulta externa; exame e teleconsulta não.
  # Desligado (padrão) = idêntico a antes.
  BALANCE_DEFAULTS = { 'enabled' => false, 'target' => 85, 'ceiling' => 90, 'insist' => 95,
                       'spacing' => true, 'balance_days' => 7 }.freeze

  def balance_config(account)
    cfg = balance_from(agenda_config(account))
    cfg['enabled'] ? cfg : nil
  end

  # configuração saneada (a tela e o prompt leem daqui): alvo 50–100, teto ≥ alvo,
  # encaixe ≥ teto (até 150), dias para equilibrar 1–28
  def balance_from(agenda_cfg)
    raw = agenda_cfg.to_h['load_balance'].to_h
    num = ->(key) { raw[key].presence&.to_i || BALANCE_DEFAULTS[key] }
    target = num['target'].between?(50, 100) ? num['target'] : BALANCE_DEFAULTS['target']
    ceiling = num['ceiling'].clamp(target, 150)
    days = num['balance_days']
    {
      'enabled' => truthy?(raw['enabled']), 'target' => target, 'ceiling' => ceiling,
      'insist' => num['insist'].clamp(ceiling, 150),
      'spacing' => raw.key?('spacing') ? truthy?(raw['spacing']) : true,
      'balance_days' => days.between?(1, 28) ? days : BALANCE_DEFAULTS['balance_days']
    }
  end

  def truthy?(value)
    ActiveModel::Type::Boolean.new.cast(value) == true
  end

  # carga do período do médico neste dia, em % (horários com cadeado ficam fora da conta).
  # 🗂️ 28/11: é a carga da GRADE deste tipo — a de avaliação conta avaliações ÷
  # horários de avaliação; retorno e pós-op pesam só na grade deles
  def window_load(ctx, day, win)
    slots = []
    each_slot(win) { |hm| slots << hm unless slot_locked?(ctx, day, hm, win) }
    return 0 if slots.empty?

    ((slots.sum { |hm| lane_count(ctx, day, win, hm) } * 100.0) / slots.size).round
  end

  # ESPAÇAMENTO (só da AVALIAÇÃO desde o Agendamento Eficiente 1.0): nunca 3
  # avaliações no mesmo horário; virar encaixe (2) só com os dois vizinhos sem
  # avaliação; e o vizinho de um encaixe de avaliações fica livre. Retorno,
  # pós-op e exame não entram (misturar é bom — combinado com o Dr. Henrique).
  def spaced?(ctx, day, win, hhmm)
    here = slot_evals(ctx, day, win, hhmm)
    return false if here >= 2

    around = neighbor_evals(ctx, day, win, hhmm)
    return around.all?(&:zero?) if here == 1

    [-1, 1].all? { |dir| pair_keeps_room?(ctx, day, win, hhmm, dir) }
  end

  # 🧩 item 431 (29/11, conversa #10557: a IA negou a segunda 30/11 com 4 horários de
  # avaliação vazios na tela — a equipe tinha feito 6 encaixes e CADA encaixe travava
  # os DOIS vizinhos). A regra dele é "se num horário tem duas pessoas, o OUTRO
  # horário tem que estar liberado": um vizinho livre por encaixe, não os dois. O
  # horário vazio ao lado de um encaixe só fica vetado quando ele é o ÚLTIMO respiro
  # daquele encaixe (o vizinho do outro lado já tem avaliação ou está fora do período).
  def pair_keeps_room?(ctx, day, win, hhmm, dir)
    block = win['block'].to_i
    side = hm_to_min(hhmm) + (dir * block)
    return true if slot_evals(ctx, day, win, min_to_hm(side)) < 2

    far = side + (dir * block)
    far >= hm_to_min(win['start']) && far < hm_to_min(win['end']) && slot_evals(ctx, day, win, min_to_hm(far)).zero?
  end

  def neighbor_evals(ctx, day, win, hhmm)
    [-1, 1].map { |dir| slot_evals(ctx, day, win, min_to_hm(hm_to_min(hhmm) + (dir * win['block'].to_i))) }
  end

  # avaliações que chegam neste horário (do início do bloco até o próximo)
  def slot_evals(ctx, day, win, hhmm)
    start = hm_to_min(hhmm)
    finish = start + win['block'].to_i
    evals_for(ctx, day, win).count { |m, _doc| m >= start && m < finish }
  end

  # [minuto de chegada, médico] de cada avaliação por "AAAA-MM-DD|unidade"
  def evaluation_minutes_by_day(account, from_date, to_date)
    evaluation_times(account, from_date, to_date).each_with_object({}) do |(at, unit, doctor), out|
      (out["#{at.to_date}|#{unit}"] ||= []) << [(at.hour * 60) + at.min, doctor]
    end
  end

  # 🧩 item 441: avaliações do dia/unidade que pesam NESTA faixa (regra do dono do horário)
  def evals_for(ctx, day, win)
    owned(ctx, day, win, Array(ctx[:evals]&.fetch("#{day}|#{win['unit']}", nil)))
  end

  # avaliações da faixa na hora cheia deste horário (teto por hora, item 367)
  def hour_count(ctx, day, win, hhmm)
    hour = hm_to_min(hhmm) / 60
    evals_for(ctx, day, win).count { |m, _doc| m / 60 == hour }
  end

  # avaliações da faixa no quarto de hora deste horário (Agendamento Eficiente 1.0)
  def quarter_count(ctx, day, win, hhmm)
    quarter = hm_to_min(hhmm) / 15
    evals_for(ctx, day, win).count { |m, _doc| m / 15 == quarter }
  end

  def min_to_hm(minutes)
    format('%<h>02d:%<m>02d', h: minutes / 60, m: minutes % 60)
  end

  # EQUILÍBRIO ENTRE DIAS (só na lista HORÁRIOS DISPONÍVEIS): sai o período no
  # teto; depois enche em níveis — primeiro tudo até alvo−5, depois até o alvo,
  # depois até o teto. O nível é decidido pelos próximos `balance_days` dias
  # (não empurra o paciente para longe só para equilibrar); sem vaga neles,
  # vale o resto do horizonte.
  def balance(ctx, slots, today) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    cfg = ctx[:balance]
    return slots unless cfg

    open = slots.reject { |s| s[:load] >= cfg['ceiling'] }
    near = open.select { |s| s[:date] < today + cfg['balance_days'] }
    pool = near.presence || open
    level = [cfg['target'] - 5, cfg['target'], cfg['ceiling']].find { |l| pool.any? { |s| s[:load] < l } }
    level ? open.select { |s| s[:load] < level } : open
  end

  # ⚖️ item 422: o Secretário grava o horário que a EQUIPE combinou na conversa (o
  # paciente já ouviu o horário — não dá para recusar). Quando o horário fica
  # acumulado ou o período passa do teto, a nota da conversa avisa quem combinou
  # e sugere horários mais folgados do mesmo dia. nil = nada a avisar.
  def crowding_note(account, starts_at, unit, doctor: nil)
    return nil unless balance_config(account) && unit.present?

    at = starts_at.in_time_zone(TZ)
    ctx = slot_context(account, at.to_date, at.to_date)
    win = covering_window(ctx, at, unit, doctor: doctor)
    issues = win ? crowding_issues(ctx, at, win) : []
    return nil if issues.empty?

    better = free_slots_on(account, at.to_date, unit: unit, per_window: 3).pluck(:time).first(3)
    tip = better.any? ? " Se o paciente puder, horários mais folgados nesse dia: #{better.join(', ')}." : ' Se o paciente puder, ofereça outro dia.'
    "⚠️ Agenda apertada: #{issues.join('; ')}.#{tip}"
  end

  # a faixa que cobre o horário; 🧩 item 441: com dois médicos cobrindo, a do `doctor`
  # (sem ele, ou com outro nome, a primeira — a mesma regra do dono do horário)
  def covering_window(ctx, at, unit, doctor: nil)
    minute = (at.hour * 60) + at.min
    wins = windows_on(ctx, at.to_date).select { |w| w['unit'] == unit && minute >= hm_to_min(w['start']) && minute < hm_to_min(w['end']) }
    (doctor.present? && wins.find { |w| w['doctor'] == doctor }) || wins.first
  end

  def crowding_issues(ctx, at, win)
    day = at.to_date
    first = hm_to_min(win['start'])
    block = win['block'].to_i
    hhmm = min_to_hm(first + (((at.hour * 60) + at.min - first) / block * block))
    here = slot_evals(ctx, day, win, hhmm)
    load = window_load(ctx, day, win)
    ceiling = ctx[:balance]['ceiling']
    issues = []
    # 🩺 Agendamento Eficiente 1.0: o acúmulo que importa é o de AVALIAÇÕES
    if crowded?(here, neighbor_evals(ctx, day, win, hhmm))
      issues << if here >= 2
                  "o horário das #{hhmm} ficou com #{here} avaliações e o vizinho também tem avaliação"
                else
                  "o horário das #{hhmm} ficou colado num horário com 2 avaliações"
                end
    end
    issues << "o período de #{win['doctor']} nesse dia está com #{load}% (o teto combinado é #{ceiling}%)" if load > ceiling
    issues
  end

  def crowded?(here, around)
    here >= 3 || (here == 2 && around.any?(&:positive?)) || around.any? { |n| n >= 2 }
  end

  # carga de cada período do médico num dia (para avisos: ferramenta e Secretário)
  def day_loads(account, date, unit: nil)
    ctx = slot_context(account, date, date)
    windows_on(ctx, date.to_date).reject { |w| window_blocked?(ctx, date.to_date, w) }
                                 .select { |w| unit.blank? || w['unit'] == unit }
                                 .map do |w|
                                   { unit: w['unit'], doctor: w['doctor'], start: w['start'], end: w['end'], load: window_load(ctx, date.to_date, w) }
                                 end
  end

  # 🔒 20/10 (ele: "quando alguém fechar o dia na agenda, o agente não agende"):
  # o dia está FECHADO para este atendimento? Cadeado do dia inteiro (string),
  # de uma unidade ou de um médico (hash, item 267), ou médico com a agenda
  # fechada (item 76). Unidade/médico desconhecidos só caem no cadeado do dia
  # inteiro. É a régua ÚNICA do Crm::AppointmentRecorder — vale para todo robô
  # que grava consulta (Secretário, Instagram, WhatsApp, ligação), mesmo quando
  # o horário não passou pela lista de vagas.
  def closed_on?(account, date, unit: nil, doctor: nil)
    cfg = agenda_config(account)
    return true if doctor.present? && Array(cfg['closed_doctors']).map(&:to_s).include?(doctor.to_s)

    Array(cfg['blocked_days']).any? { |b| block_closes?(b, date.to_date.to_s, unit, doctor) }
  end

  # um item de blocked_days fecha este dia/unidade/médico? (string = dia inteiro)
  def block_closes?(block, day, unit, doctor)
    return block == day if block.is_a?(String)
    return false unless block.is_a?(Hash) && block['date'] == day

    (block['unit'].blank? || block['unit'] == unit.to_s) && (block['doctor'].blank? || block['doctor'] == doctor.to_s)
  end

  # item 267: a janela deste médico/unidade está fechada neste dia?
  def window_blocked?(ctx, day, win)
    Array(ctx[:blocked_parts]).any? do |b|
      b['date'] == day.to_s &&
        (b['unit'].blank? || b['unit'] == win['unit']) &&
        (b['doctor'].blank? || b['doctor'] == win['doctor'])
    end
  end

  # 🧩 item 431: por que o dia veio SEM vaga para o robô? :fechado (cadeado do dia, da
  # unidade ou do médico), :sem_atendimento (ninguém atende ali nesse dia) ou :lotado
  # (tem médico atendendo, mas a régua dos robôs encheu). No :lotado a equipe ainda
  # pode encaixar à mão (item 430) — o robô não deve dizer que é impossível.
  def day_state(account, date, unit: nil, modality: AI_MODALITY)
    day = date.to_date
    ctx = slot_context(account, day, day, modality: modality)
    return :fechado if ctx[:blocked_days].include?(day.to_s)

    wins = windows_on(ctx, day).select { |w| unit.blank? || w['unit'] == unit }
    return :sem_atendimento if wins.empty?

    wins.all? { |w| window_blocked?(ctx, day, w) } ? :fechado : :lotado
  end

  # texto compacto p/ entrar no prompt do agente:
  # "quarta 22/07 · Tatuapé · Dr. Gustavo Bittar: 08:30, 08:40, 08:50"
  def free_slots_text(account, days: 10, per_window: 3, modality: AI_MODALITY)
    grouped = free_slots(account, days: days, per_window: per_window, modality: modality)
              .group_by { |s| [s[:date], s[:unit], s[:doctor]] }
    return 'NENHUM horário livre nos próximos dias — diga que vai verificar com a equipe.' if grouped.empty?

    grouped.map do |(date, unit, doctor), list|
      "#{WEEKDAYS[date.wday]} #{date.strftime('%d/%m')} · #{UNIT_LABELS[unit] || unit} · #{doctor}: " +
        list.map { |s| s[:time] }.join(', ')
    end.join("\n")
  end

  # o horário existe numa janela e está livre? (qualquer data futura até MAX_FUTURE_DAYS)
  def slot_available?(account, date:, time:, unit:, modality: AI_MODALITY)
    free_slots_on(account, date, unit: unit.presence, modality: modality).any? { |s| s[:time] == time }
  end

  # 🙋 item 453: ENCAIXE AUTORIZADO PELA EQUIPE (Crm::TeamOffer). A equipe ofereceu
  # este dia e horário ao paciente na conversa: vale MESMO com a régua dos robôs cheia
  # (teto por hora, 1 a cada 15 min, espaçamento, carga). Continua valendo tudo o que
  # é "não" de verdade: horário passado ou além do horizonte, dia fechado, médico ou
  # unidade fechados, cadeado do horário, faixa reservada a outro tipo (já fora das
  # faixas deste tipo), fora do horário do médico. Margem: até 2 no mesmo horário da
  # grade (o 3º só a equipe pela tela); faixa SEM ENCAIXE (item 415) segue 1 por horário.
  # Devolve o médico da faixa (nil = não dá).
  TEAM_MAX_SAME_SLOT = 2

  def team_slot(account, date:, time:, unit:, modality: AI_MODALITY) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    day = date.to_date
    time = time.to_s.strip
    return nil unless time.match?(/\A\d{2}:\d{2}\z/) && %w[tatuape paulista].include?(unit.to_s)
    return nil if day > TZ.now.to_date + MAX_FUTURE_DAYS

    ctx = slot_context(account, day, day, modality: modality)
    return nil if TZ.parse("#{day} #{time}") <= ctx[:now] || ctx[:blocked_days].include?(day.to_s)

    minute = hm_to_min(time)
    win = windows_on(ctx, day).find do |w|
      w['unit'] == unit.to_s && minute >= hm_to_min(w['start']) && minute < hm_to_min(w['end']) &&
        !window_blocked?(ctx, day, w) && !slot_locked?(ctx, day, time, w) && team_room?(ctx, day, w, time)
    end
    return nil if win.nil? || closed_on?(account, day, unit: unit, doctor: win['doctor'])

    win['doctor']
  end

  # cabe mais um neste horário? (os da grade + o paciente do OftalmoFácil, se houver)
  def team_room?(ctx, day, win, hhmm)
    taken = lane_count(ctx, day, win, hhmm) + (hub_overlap?(ctx, day, hhmm, win) ? 1 : 0)
    taken < (solo?(win) ? 1 : TEAM_MAX_SAME_SLOT)
  end

  # 🩺 item 311 (02/10, "a IA está agendando terça o dia todo com o Dr. Henrique;
  # à tarde a agenda é da Dra. Roberta"): o médico da consulta é o da FAIXA que
  # cobre o horário. Antes cada agente pegava a 1ª faixa do dia naquela unidade —
  # na terça (Av. Paulista: manhã Henrique, tarde Roberta) dava sempre Henrique.
  # Horário fora de qualquer faixa: a 1ª do dia, como era.
  # 🧩 item 441: dois médicos cobrindo o horário = o da primeira faixa em que ele está LIVRE
  # (dono do horário); nenhum livre = a primeira faixa, como antes
  def doctor_at(account, date, time, unit, modality: AI_MODALITY)
    minutes = hm_to_min(time.to_s)
    wins = unit_windows_on(account, date.to_date, unit, modality)
    covering = wins.select { |w| minutes >= hm_to_min(w['start']) && minutes < hm_to_min(w['end']) }
    return (covering.first || wins.first)&.[]('doctor') if covering.pluck('doctor').uniq.size < 2

    first_free_doctor(covering, free_slots_on(account, date, unit: unit, modality: modality), time)
  end

  # o médico da primeira faixa que tem este horário livre na lista de vagas (ou o da primeira)
  def first_free_doctor(covering, slots, time)
    free = slots.select { |s| s[:time] == time.to_s }.pluck(:doctor)
    (covering.find { |w| free.include?(w['doctor']) } || covering.first)['doctor']
  end

  # faixas desta unidade neste dia: as da semana + a abertura pontual com a data (item 375),
  # 🧩 item 441: já como faixas efetivas (abertura que estende ou substitui a da semana)
  def unit_windows_on(account, date, unit, modality)
    weekly = windows_for(account, modality).select { |w| w['dow'] == date.wday && w['unit'] == unit && in_force?(w, date) }
    open = open_windows_for(account, modality).select { |w| w['date'] == date.to_s && w['unit'] == unit }
    effective_windows(weekly, open, date, replaced_keys(account))
  end

  # 🗂️ item 307: REGRAS DA AGENDA para o prompt dos agentes — as faixas
  # reservadas (geradas das janelas) + o texto livre que a clínica escreve em
  # Agenda → Configurações → Regras para a IA. Vazio = nada entra no prompt.
  def rules_text(account)
    custom = agenda_config(account)['ai_rules'].to_s.strip
    (reserved_rules(account) + open_day_rules(account) + pace_rules(account) +
      [hourly_rule(account), balance_rule(account), custom.presence]).compact.join("\n")
  end

  # 📅 item 375: a abertura pontual já entra na lista HORÁRIOS DISPONÍVEIS por
  # conta própria; a regra escrita é para o robô SABER que aquele dia é uma
  # exceção combinada — e não "estranhar" (nem negar) um dia fora da rotina
  # 🧹 item 432 (30/11, provado em produção em 28–29/11): a IA oferecia horário tirado
  # DESTA linha ("Pode oferecer e marcar esses horários normalmente") em dia lotado para
  # os robôs, e ofereceu 21/12 e 28/12 — FECHADOS pelo recesso — porque a abertura
  # continuava listada. Na hora de gravar o sistema recusava. Agora: (1) abertura de dia
  # fechado (dia inteiro, unidade ou médico: a mesma régua do `closed_on?`) ou que já
  # acabou não entra; (2) a frase não garante vaga — quem diz o horário livre é a lista
  # e a ferramenta.
  OPEN_DAY_NOTE = 'É dia de atendimento normal: os horários livres deste período são SÓ os que aparecem na lista ' \
                  'HORÁRIOS DISPONÍVEIS ou que a ferramenta horarios_do_dia devolver; nunca ofereça horário tirado desta linha.'.freeze

  def open_day_rules(account)
    offerable_open_days(account).map do |w|
      date = Date.iso8601(w['date'])
      "- ABERTURA EXTRA em #{WEEKDAYS[date.wday]} #{date.strftime('%d/%m')} · #{UNIT_LABELS[w['unit']] || w['unit']} · #{w['doctor']}: " \
        "#{open_day_span_text(w)} #{OPEN_DAY_NOTE}#{pace_text(account, w)}"
    end
  end

  # 🧩 item 441: o bloco estendido e o dia ajustado não são "fora da rotina"
  def open_day_span_text(win)
    span = "das #{win['start']} às #{win['end']}"
    return "neste dia o horário é #{span} (ajustado só nesta data)." if truthy?(win['replace'])
    return "atende #{span} neste dia (a rotina da semana foi estendida só nesta data)." if win['extends_week']

    "atende #{span} SÓ neste dia (fora da rotina da semana)."
  end

  # aberturas que ainda podem receber paciente: de hoje em diante, não fechadas e,
  # sendo de hoje, que ainda não terminaram
  # 🧩 item 441: já como a agenda enxerga o dia — unidas à faixa da semana (ou entre si)
  # do mesmo médico, para o prompt nunca anunciar dois períodos sobrepostos dele
  def offerable_open_days(account)
    now = TZ.now
    effective_open_days(account).reject do |w|
      closed_on?(account, w['date'], unit: w['unit'], doctor: w['doctor']) ||
        (w['date'] == now.to_date.to_s && hm_to_min(w['end'].to_s) <= (now.hour * 60) + now.min)
    end
  end

  # as aberturas de hoje em diante depois da régua das faixas efetivas do dia (item 441);
  # sobram só os blocos que vêm de abertura (os da semana intactos não entram)
  def effective_open_days(account)
    weekly = windows(account)
    replaced = replaced_keys(account)
    future_open_days(account).group_by { |w| w['date'] }.flat_map do |date, opens|
      day = Date.iso8601(date)
      effective_windows(weekly_on(weekly, day), opens, day, replaced).select { |w| w['date'].present? }
    end
  end

  # ⏱️ item 431: o robô fica sabendo que aquele período tem ritmo próprio — e não
  # "estranha" horários de 10 em 10 nem recusa a 5ª avaliação da hora
  def pace_text(account, win)
    return '' unless paced?(win) && accepts?(win, AI_MODALITY)

    block = win['block'].to_i
    return '' if block == lane_steps_from(agenda_config(account))[EVALUATION_LANE]

    " Neste período a avaliação é a cada #{block} minutos (até #{pace_cap(win)} por hora) — " \
      'vale o que a lista e a ferramenta horarios_do_dia mostrarem.'
  end

  # faixas da SEMANA com ritmo próprio (as aberturas já dizem na linha delas)
  def pace_rules(account)
    windows(account).select { |w| paced?(w) && !expired?(w) }.filter_map do |w|
      text = pace_text(account, w)
      next if text.blank?

      "- RITMO PRÓPRIO · #{WEEKDAYS[w['dow']]} #{w['start']}–#{w['end']}#{validity_text(w)} · " \
        "#{UNIT_LABELS[w['unit']] || w['unit']} · #{w['doctor']}:#{text}"
    end
  end

  def reserved_rules(account)
    windows(account).reject { |w| accepts?(w, AI_MODALITY) || expired?(w) }.map do |w|
      kinds = reserved_for(w).map { |k| MODALITY_LABELS[k] }.join(' e ')
      "- #{WEEKDAYS[w['dow']]} #{w['start']}–#{w['end']}#{validity_text(w)} · #{UNIT_LABELS[w['unit']] || w['unit']} · #{w['doctor']}: " \
        "faixa reservada para #{kinds}. NÃO ofereça nem marque consulta nova nesta faixa " \
        "(ela só serve para remarcar #{kinds})."
    end
  end

  # item 415: " (a partir de 22/12)" / " (até 21/12)" — só quando a faixa tem vigência
  def validity_text(win)
    from = iso_date(win['from'])
    till = iso_date(win['until'])
    parts = []
    parts << "a partir de #{from.strftime('%d/%m')}" if from
    parts << "até #{till.strftime('%d/%m')}" if till
    parts.any? ? " (#{parts.join(', ')})" : ''
  end

  # ⏱️ item 367 (23/10, ele pediu também no prompt): a lista de vagas e a conferência
  # do horário já seguram o teto; a regra escrita é para o robô EXPLICAR a hora cheia
  # ao paciente e oferecer outra, em vez de só dizer que não está livre
  def hourly_rule(account)
    cap = hourly_cap(account)
    q_cap = quarter_cap(account)
    spacing = q_cap == 1 ? 'uma a cada 15 minutos' : "no máximo #{q_cap} a cada 15 minutos"
    "- Cada unidade recebe no máximo #{cap} avaliações (consultas novas) por hora, #{spacing} — a avaliação é a " \
      'consulta mais demorada e precisa chegar espaçada para o atendimento fluir sem fila. Retorno e ' \
      'pós-operatório têm agenda própria do médico e exame também: eles não ocupam horário de avaliação, nem o ' \
      'contrário. Período marcado acima com ritmo próprio segue o ritmo dele. ' \
      'Se a hora que o paciente pedir estiver completa, diga com naturalidade que ' \
      'esse horário já está completo e ofereça os mais próximos da lista HORÁRIOS DISPONÍVEIS — de preferência ' \
      'espalhando ao longo do dia.'
  end

  # ⚖️ item 422: o robô EXPLICA o dia cheio e oferece o mais tranquilo; a lista
  # e a conferência do horário já seguram o teto e o espaçamento
  def balance_rule(account)
    cfg = balance_config(account)
    return nil unless cfg

    '- AGENDA EQUILIBRADA: a lista HORÁRIOS DISPONÍVEIS já vem com os dias mais tranquilos de cada médico — ' \
      'ofereça a partir dela, sempre dois horários. Se o paciente pedir um dia fora da lista, consulte horarios_do_dia: ' \
      'quando vier "dia_cheio", diga com naturalidade que esse dia está bem cheio e pode haver espera e ofereça também o dia ' \
      'mais tranquilo da lista; se ele PEDIU aquele dia (quer antecipar, tem urgência, só pode nele), marque num horário ' \
      'que a ferramenta devolveu — não negue um dia que tem horário devolvido. Sem horário devolvido, siga o "aviso" da ferramenta.'
  end

  # bloco pronto para colar no contexto do agente ('' quando não há regra)
  def rules_block(account)
    text = rules_text(account)
    return '' if text.blank?

    "REGRAS DA AGENDA (definidas pela clínica — valem acima de qualquer horário que o paciente peça):\n#{text}\n"
  end

  def each_slot(win)
    sh, sm = win['start'].split(':').map(&:to_i)
    eh, em = win['end'].split(':').map(&:to_i)
    t = (sh * 60) + sm
    limit = (eh * 60) + em
    while t < limit
      yield format('%02d:%02d', t / 60, t % 60)
      t += win['block']
    end
  end

  def agenda_config(account)
    CrmSetting.find_by(account: account)&.agenda_config || {}
  end
end
