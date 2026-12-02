# 🎧 ITEM 455 — DASHBOARD DOS AGENTES 2.0 (02/12/2026 · CEVICO). Pedido do Guilherme, vendo a "Equipe comercial" da
# LIFE: "algumas funcionárias… são um pouco indisciplinadas… eu gostaria de ter um monitoramento mais completo, mais a
# fundo delas… leva então a tecnologia da Life para Civico aprimorada". A régua é a mesma da LIFE
# (life: app/services/crm/team_response.rb, 27/11), com o que muda na clínica:
#
# Só conta mensagem ESCRITA POR GENTE: saída, não privada, enviada por um usuário e SEM carimbo de automação (todo envio
# automático grava uma chave `cevico_*` em additional_attributes: IA, robôs de follow-up, campanha, jornada,
# lembrete…). Exceção: `cevico_wa_billing`, a cobrança da Meta gravada em TODA mensagem que sai pelo WhatsApp oficial,
# inclusive as escritas pela equipe. O login que a IA usa (Configurações → Painéis, `ai_user_id`) nunca conta como
# gente: mensagens antigas da IA saíam sem carimbo. Quem é TERCEIRO (item 420) fica de fora.
# O que sai do CELULAR (app do WhatsApp no mesmo número) chega como "eco" (external_echo), sem usuário; aparece à parte,
# como "Celular (app do WhatsApp)".
#
# Horário comercial da CEVICO: seg–sex, 8h às 17h, fora feriados nacionais (Crm::BusinessHours, a mesma régua da meta
# de atendimento). Por pessoa:
#   · mensagens dela no período (e quantas no horário comercial)
#   · resposta ao cliente: o paciente escreve e quem responde é ela → quanto tempo de horário comercial passou (e a
#     mesma conta separada pela hora em que o paciente escreveu)
#   · intervalos: em cada dia útil, o maior buraco sem nenhuma mensagem dela (da abertura até a 1ª mensagem e da última
#     até o fechamento); dias úteis inteiros sem nenhuma mensagem contam à parte
#   · entrada no sistema (Crm::UserDay, gravado pelo Crm::PresenceTracker a partir do item 455)
#   · mapa da semana (dia × hora), cada dia do período (mensagens por hora, 1ª e última, blocos de trabalho)
#   · com quem conversou, em que coluna o paciente estava e quem andou no funil até 48 h depois (ConversationMap)
class Crm::TeamResponse # rubocop:disable Metrics/ClassLength
  TZ = ActiveSupport::TimeZone['America/Sao_Paulo']
  NOT_AUTOMATION = %w[cevico_wa_billing].freeze
  AUTOMATED_SQL = "EXISTS (SELECT 1 FROM jsonb_object_keys(COALESCE(messages.additional_attributes, '{}'::jsonb)) k " \
                  "WHERE k LIKE 'cevico%' AND k NOT IN (#{NOT_AUTOMATION.map { |k| "'#{k}'" }.join(', ')}))".freeze
  # content_attributes é `store … coder: JSON`: no banco pode estar como texto JSON (string) ou como objeto
  ECHO_SQL = 'COALESCE((CASE json_typeof(messages.content_attributes) ' \
             "WHEN 'string' THEN (messages.content_attributes #>> '{}')::jsonb " \
             "WHEN 'object' THEN messages.content_attributes::jsonb END) ->> 'external_echo', '') = 'true'".freeze
  PHONE = 'celular'.freeze
  PHONE_NAME = 'Celular (app do WhatsApp)'.freeze
  TOP_GAPS = 8
  SESSION_GAP = 30.minutes
  SESSION_PAD = 5 # minutos que uma mensagem sozinha "vale"

  # admins: false = só a equipe (perfil agente). Na cópia de setembro, a IA escrevia com o login do Guilherme
  # (administrador) sem nenhuma marca; o Dr. Henrique também é administrador. A tela tem a chavinha para incluir.
  def initialize(account, since:, until_at:, admins: false)
    @account = account
    @since = since
    @until = [until_at, Time.current].min
    @admins = admins
  end

  def call
    people = user_ids.filter_map { |uid| person_json(uid) }.sort_by { |p| -p[:messages] }
    { hours: "seg a sex, #{open_hour}h às #{close_hour}h", open_hour: open_hour, close_hour: close_hour,
      days: all_days.map(&:iso8601), business_days: business_days.size, people: people,
      team: team_json(people), admins: @admins, admins_hidden: @admins ? 0 : admin_ids.size }
  end

  # ── janela comercial de um dia: [abre, fecha] ou nil ──────────────────────
  def self.window(date)
    return nil unless (1..5).cover?(date.wday)
    return nil if Crm::BusinessHours.national_holidays(date.year).include?(date)

    [TZ.local(date.year, date.month, date.day, Crm::BusinessHours::OPEN_HOUR),
     TZ.local(date.year, date.month, date.day, Crm::BusinessHours::CLOSE_HOUR)]
  end

  # minutos de horário comercial entre dois instantes
  def self.business_minutes(from, to)
    return 0 if to <= from

    (from.in_time_zone(TZ).to_date..to.in_time_zone(TZ).to_date).sum do |day|
      open, close = window(day)
      next 0 unless open

      lo = [from, open].max
      hi = [to, close].min
      hi > lo ? ((hi - lo) / 60.0) : 0
    end.round
  end

  private

  def open_hour = Crm::BusinessHours::OPEN_HOUR
  def close_hour = Crm::BusinessHours::CLOSE_HOUR

  def messages
    Message.where(account_id: @account.id, created_at: @since..@until)
  end

  # o login que a IA usa para responder (Configurações → Painéis)
  def ai_user_id
    return @ai_user_id if defined?(@ai_user_id)

    @ai_user_id = CrmSetting.find_by(account_id: @account.id)&.agenda_config&.dig('ai_user_id').presence&.to_i
  rescue StandardError
    @ai_user_id = nil
  end

  # a equipe: quem é da conta, menos terceiros (item 420), menos o login da IA e (padrão) menos os administradores
  def team_ids
    @team_ids ||= Cevico::ThirdParty.team(@account).pluck(:id) - [ai_user_id].compact - (@admins ? [] : admin_ids)
  end

  def admin_ids
    @admin_ids ||= AccountUser.where(account_id: @account.id, role: :administrator).pluck(:user_id)
  end

  def human_sql
    ai = ai_user_id ? " AND messages.sender_id <> #{ai_user_id.to_i}" : ''
    "((messages.sender_type = 'User' AND NOT #{AUTOMATED_SQL}#{ai}) OR #{ECHO_SQL})"
  end

  # [conversation_id, created_at, quem] das mensagens escritas por gente (quem = id do usuário ou PHONE)
  def human_rows
    @human_rows ||= messages.where(message_type: :outgoing, private: false).where(human_sql).reorder(:created_at)
                            .pluck(:conversation_id, :created_at,
                                   Arel.sql("CASE WHEN messages.sender_type = 'User' AND NOT #{ECHO_SQL} " \
                                            'THEN messages.sender_id END'))
                            .map { |cid, at, uid| [cid, at, uid || PHONE] }
                            .select { |_cid, _at, who| who == PHONE || team_ids.include?(who) }
  end

  def user_ids
    human_rows.map(&:last).uniq
  end

  def users
    @users ||= User.where(id: user_ids.grep(Integer)).index_by(&:id)
  end

  # 1º e último acesso ao sistema por dia (só existe a partir do item 455)
  def logins(uid)
    return {} unless uid.is_a?(Integer)

    Crm::UserDay.where(account_id: @account.id, user_id: uid, day: all_days.first..all_days.last)
                .pluck(:day, :first_seen_at, :last_seen_at)
                .to_h { |day, first, last| [day, [first.in_time_zone(TZ), last.in_time_zone(TZ)]] }
  rescue ActiveRecord::StatementInvalid
    {} # tabela ainda não criada (antes da migration)
  end

  def person_json(uid) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    name = uid == PHONE ? PHONE_NAME : users[uid]&.available_name
    return nil unless name

    times = human_rows.select { |r| r[2] == uid }.pluck(1)
    in_hours = times.select { |t| business?(t) }
    gaps = day_gaps(in_hours)
    seen = logins(uid)
    convs = conversation_map.for(uid, TZ)
    detail = days_detail(times, gaps[:max_by_day], seen, convs[:by_day])
    {
      id: uid, name: name, phone: uid == PHONE, messages: times.size, in_hours: in_hours.size,
      reply: reply_stats(uid), gaps: gaps[:top], avg_max_gap: gaps[:avg_max], days: gaps[:days],
      days_absent: gaps[:absent], absent_days: gaps[:absent_days], heat: heat(times), days_detail: detail,
      login_median: median_clock(seen.select { |day, _| self.class.window(day) }.values.map(&:first)),
      first_reply_median: median_clock(detail.select { |d| d[:business] && d[:first] }.pluck(:first_at)),
      avg_max_gap_24h: avg(detail.filter_map { |d| d[:max_gap_24h]&.dig(:minutes) }), login_days: seen.size,
      stage_mix: convs[:mix], firsts: convs[:firsts], moves: convs[:moves], moved_count: convs[:moved_count],
      booked_count: convs[:booked_count], surgery_count: convs[:surgery_count], conversations: convs[:conversations]
    }
  end

  # a equipe somada (cabeçalho da tela)
  def team_json(people) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    waits = people.sum { |p| p[:reply][:n] }
    {
      messages: people.sum { |p| p[:messages] }, in_hours: people.sum { |p| p[:in_hours] },
      conversations: people.sum { |p| p[:conversations] }, moved: people.sum { |p| p[:moved_count] },
      booked: people.sum { |p| p[:booked_count] }, surgery: people.sum { |p| p[:surgery_count].to_i },
      reply_n: waits, ate_30_min: people.sum { |p| p[:reply][:ate_30_min] },
      acima_4h: people.sum { |p| p[:reply][:acima_4h] }, mediana_min: median(all_waits),
      days_absent: people.sum { |p| p[:days_absent].to_i }
    }
  end

  def business?(time)
    open, close = self.class.window(time.in_time_zone(TZ).to_date)
    open && time >= open && time < close
  end

  def all_days
    @all_days ||= (@since.in_time_zone(TZ).to_date..@until.in_time_zone(TZ).to_date).to_a
  end

  # dias úteis do período, até agora
  def business_days
    @business_days ||= all_days.select { |d| self.class.window(d) }
  end

  def day_gaps(times) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/MethodLength, Metrics/PerceivedComplexity
    by_day = times.group_by { |t| t.in_time_zone(TZ).to_date }
    all = []
    maxes = []
    max_by_day = {}
    absent = []
    business_days.each do |day|
      open, close = self.class.window(day)
      close = [close, @until].min
      next if close <= open

      # dia útil inteiro sem nenhuma mensagem: conta à parte (folga, falta, outro trabalho), não vira "intervalo"
      if by_day.fetch(day, []).empty?
        absent << day.iso8601 if close == self.class.window(day).last
        next
      end

      points = [open, *by_day.fetch(day, []).sort, close]
      day_gaps = points.each_cons(2).map do |a, b|
        { day: day.iso8601, from: a.in_time_zone(TZ).strftime('%H:%M'),
          to: b.in_time_zone(TZ).strftime('%H:%M'), minutes: ((b - a) / 60).round }
      end
      biggest = day_gaps.max_by { |g| g[:minutes] }
      if biggest
        maxes << biggest[:minutes]
        max_by_day[day] = biggest
      end
      all.concat(day_gaps)
    end
    { top: all.sort_by { |g| -g[:minutes] }.first(TOP_GAPS), max_by_day: max_by_day,
      avg_max: maxes.any? ? (maxes.sum / maxes.size.to_f).round : nil, days: business_days.size,
      absent: absent.size, absent_days: absent }
  end

  # mapa da semana: mensagens por dia da semana (0 = domingo) × hora (0…23), a qualquer hora
  def heat(times)
    grid = Array.new(7) { Array.new(24, 0) }
    times.each do |t|
      local = t.in_time_zone(TZ)
      grid[local.wday][local.hour] += 1
    end
    grid
  end

  def conversation_map
    @conversation_map ||= ConversationMap.new(@account, human_rows)
  end

  # cada dia do período (corridos), do mais antigo ao mais novo
  def days_detail(times, max_by_day, seen = {}, convs_by_day = {}) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    by_day = times.map { |t| t.in_time_zone(TZ) }.group_by(&:to_date)
    all_days.map do |day|
      list = by_day.fetch(day, []).sort
      blocks = sessions(list)
      login = seen[day]
      {
        day: day.iso8601, business: !self.class.window(day).nil?, today: day == Time.current.in_time_zone(TZ).to_date,
        entrou: login&.first&.strftime('%H:%M'), saiu: login&.last&.strftime('%H:%M'), first_at: list.first,
        msgs: list.size, in_hours: list.count { |t| business?(t) },
        first: list.first&.strftime('%H:%M'), last: list.last&.strftime('%H:%M'),
        by_hour: (0..23).map { |h| list.count { |t| t.hour == h } }, sessions: blocks,
        active_min: blocks.sum { |b| b[:minutes] }, max_gap: max_by_day[day], max_gap_24h: gap_24h(list),
        conversas: convs_by_day[day] || []
      }
    end
  end

  # maior intervalo entre duas mensagens seguidas do dia, a qualquer hora (as 24 h, não só o comercial)
  def gap_24h(list)
    gap = list.each_cons(2).max_by { |a, b| b - a }
    return nil unless gap

    { from: gap[0].strftime('%H:%M'), to: gap[1].strftime('%H:%M'), minutes: ((gap[1] - gap[0]) / 60).round }
  end

  # hora típica (mediana do relógio) de uma lista de instantes: "08:42"
  def median_clock(list)
    mins = list.compact.map { |t| (t.in_time_zone(TZ).hour * 60) + t.in_time_zone(TZ).min }.sort
    return nil if mins.empty?

    m = mins[mins.size / 2]
    format('%<h>02d:%<m>02d', h: m / 60, m: m % 60)
  end

  def avg(list)
    list.any? ? (list.sum / list.size.to_f).round : nil
  end

  # blocos de trabalho: mensagens com até SESSION_GAP entre uma e outra
  def sessions(list)
    list.slice_when { |a, b| b - a > SESSION_GAP }.map do |block|
      { from: block.first.strftime('%H:%M'), to: block.last.strftime('%H:%M'), n: block.size,
        minutes: ((block.last - block.first) / 60).round + SESSION_PAD }
    end
  end

  # paciente escreveu → a próxima mensagem nossa (de gente ou de robô) foi desta pessoa: quanto tempo comercial passou
  def reply_stats(uid) # rubocop:disable Metrics/CyclomaticComplexity
    waits = reply_waits[uid] || []
    minutes = waits.map(&:last)
    by_hour = waits.group_by(&:first).sort.map { |hour, list| { hour: hour, n: list.size, mediana_min: median(list.map(&:last)) } }
    { n: minutes.size, mediana_min: median(minutes), ate_30_min: minutes.count { |w| w <= 30 },
      acima_4h: minutes.count { |w| w > 240 }, by_hour: by_hour }
  end

  def all_waits
    reply_waits.values.flatten(1).map(&:last)
  end

  # { quem => [[hora em que o paciente escreveu, minutos comerciais até a resposta], …] }
  def reply_waits
    @reply_waits ||= conversation_streams.each_with_object(Hash.new { |h, k| h[k] = [] }) do |stream, acc|
      stream.each_cons(2) do |a, b|
        next unless a[:who] == :client && b[:who] != :client && b[:who] != :auto

        acc[b[:who]] << [a[:at].in_time_zone(TZ).hour, self.class.business_minutes(a[:at], b[:at])]
      end
    end
  end

  # por conversa (só as que alguém da equipe tocou no período), a sequência de "turnos": a 1ª mensagem do paciente
  # depois de uma nossa e a 1ª nossa depois dele
  def conversation_streams # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    @conversation_streams ||= begin
      cids = human_rows.map(&:first).uniq
      rows = cids.each_slice(2000).flat_map do |slice|
        messages.where(conversation_id: slice, message_type: %i[incoming outgoing], private: false)
                .reorder(:conversation_id, :created_at)
                .pluck(:conversation_id, :created_at, :message_type, :sender_type, :sender_id,
                       Arel.sql("CASE WHEN #{AUTOMATED_SQL} THEN 1 ELSE 0 END"),
                       Arel.sql("CASE WHEN #{ECHO_SQL} THEN 1 ELSE 0 END"))
      end
      rows.group_by(&:first).values.map do |list|
        turns = list.map do |_c, at, type, s_type, s_id, auto, echo| # rubocop:disable Metrics/ParameterLists
          { at: at, who: turn_owner(type, s_type, s_id, auto, echo) }
        end
        turns.chunk_while { |a, b| a[:who] == :client && b[:who] == :client }.map(&:first)
      end
    end
  end

  def turn_owner(type, s_type, s_id, auto, echo)
    return :client if type.to_s == 'incoming'
    return PHONE if echo.to_i == 1
    return s_id if s_type == 'User' && auto.to_i.zero? && s_id != ai_user_id && team_ids.include?(s_id)

    :auto
  end

  def median(values)
    list = values.compact.sort
    return nil if list.empty?

    mid = list.size / 2
    (list.size.odd? ? list[mid] : (list[mid - 1] + list[mid]) / 2.0).round
  end
end
