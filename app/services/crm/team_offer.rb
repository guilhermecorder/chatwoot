# 🙋 item 453 (02/12, ele: "o humano disse que dá, a IA continua como se desse"):
# ENCAIXE AUTORIZADO PELA EQUIPE. Caso real: a Cris pediu encaixe no Tatuapé, a
# equipe respondeu "acredito que sexta à tarde seja possível encontrar um encaixe"
# e, quando a IA voltou, ela olhou a lista dos robôs (sexta cheia) e disse "não dá".
#
# Quem decide se a equipe ofereceu é o SISTEMA, não a IA: lê a ÚLTIMA mensagem
# escrita por uma pessoa da equipe (remetente User, sem marca de robô nem modelo
# da Meta) com dia, das últimas 48 h, e tira dela os dias, os horários e a unidade.
# - EXATA (dia + horário: "sexta às 15h15", "04/12 15:15", "amanhã 9h"): a IA
#   confirma com o paciente e marca nesse horário mesmo que a régua dos robôs
#   esteja cheia (teto por hora, 1 a cada 15 min, espaçamento, carga). Nunca por
#   cima de dia fechado, médico/unidade fechados, cadeado do horário, faixa
#   reservada a outro tipo, fora do horário do médico, horário passado, nem com
#   2 avaliações já no horário (`Crm::AgendaSlots.team_slot`).
# - VAGA ("sexta à tarde"): a IA nunca diz que não dá; diz que a equipe vai
#   confirmar o horário certinho e abre/complementa a tarefa com o dia oferecido.
# A autorização vale só naquela conversa, por 48 h, e para UMA marcação (depois
# de usada fica gravada em `additional_attributes`, sem migration).
module Crm::TeamOffer # rubocop:disable Metrics/ModuleLength
  TZ = Crm::AgendaSlots::TZ
  VALID_FOR = 48.hours
  USED_KEY = 'cevico_encaixe_equipe_usado'.freeze
  # mensagens da equipe olhadas para trás (a última com dia é a que vale)
  LOOKBACK = 30
  WEEKDAY_INDEX = { 'domingo' => 0, 'segunda' => 1, 'terca' => 2, 'quarta' => 3, 'quinta' => 4, 'sexta' => 5,
                    'sabado' => 6 }.freeze
  # horário de atendimento plausível (fora disso "2h", "48h" são prazo, não horário)
  HOURS = (6..21)
  UNIT_WORDS = { 'tatuape' => /tatuape/, 'paulista' => /paulista/ }.freeze

  Offer = Struct.new(:message_id, :author, :sent_at, :text, :dates, :times, :units, keyword_init: true) do
    def exact?
      dates.any? && times.any?
    end

    def expires_at
      sent_at + VALID_FOR
    end

    def stamp
      sent_at.in_time_zone(TZ).strftime('%d/%m %H:%M')
    end
  end

  module_function

  # ── a oferta que vale agora (ou nil) ──────────────────────────────────────
  def latest(conversation, now: Time.current) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    return nil if conversation.blank?

    msgs = conversation.messages.where(message_type: :outgoing, private: false, sender_type: 'User')
                       .where('created_at > ?', now - VALID_FOR)
                       .reorder(created_at: :desc).limit(LOOKBACK).includes(:sender).to_a
    msgs.select! { |m| human?(m) }
    msgs.each_with_index do |msg, idx|
      parsed = parse(msg.content, msg.created_at.in_time_zone(TZ).to_date)
      next if parsed[:dates].empty? && parsed[:times].empty?

      # "às 15h15, pode ser?" logo depois de "sexta tenho encaixe": o dia vem da mensagem anterior
      parsed[:dates] = inherited_dates(msgs[(idx + 1)..]) if parsed[:dates].empty?
      next if parsed[:dates].empty?

      return Offer.new(message_id: msg.id, author: msg.sender&.name.presence || 'equipe', sent_at: msg.created_at,
                       text: msg.content.to_s.strip, **parsed)
    end
    nil
  end

  def inherited_dates(older)
    found = older.lazy.map { |msg| parse(msg.content, msg.created_at.in_time_zone(TZ).to_date)[:dates] }.find(&:any?)
    found || []
  end

  # mensagem escrita por uma PESSOA da equipe (mesma régua do "humano assumiu", item 212)
  def human?(message)
    return false unless message.message_type.to_s == 'outgoing' && message.sender_type == 'User'

    attrs = message.additional_attributes || {}
    return false if attrs['template_params'].present?

    CrmListener::AUTOMATED_MARKS.none? { |k| attrs[k].present? }
  end

  # ── leitura do texto ──────────────────────────────────────────────────────
  # { dates: [Date], times: ['HH:MM'], units: ['tatuape'] } — base = dia em que a equipe escreveu
  def parse(text, base)
    plain = I18n.transliterate(text.to_s).downcase
    { dates: parse_dates(plain, base), times: parse_times(plain), units: UNIT_WORDS.select { |_, re| plain.match?(re) }.keys }
  end

  TIME_RE = %r{\b(\d{1,2})\s*(?:(?:hs|hrs?|horas?)\b|h(?=\d|\b)|:(?=\d{2}))\s*(\d{2})?(?![\d/])}
  AT_HOUR_RE = %r{\b(?:as|a partir das)\s+(\d{1,2})(?![\d/:h])(?!\s*(?:h|hs|hrs?|horas?)\b)}
  # "15h15 não vai dar, só 16h" / "não tenho às 15h15": o horário negado não é oferta
  NEGATED_AFTER = /\A[^.,;!?\n]{0,20}\bnao\b/
  NEGATED_BEFORE = /\bnao\s+(?:da|dara|tem|tenho|temos|consigo|conseguimos|vai dar|rola|posso)\b[^.,;!?\n]{0,15}\z/

  def parse_times(plain)
    times = plain.to_enum(:scan, TIME_RE).map { offered_time(plain, Regexp.last_match, 1, 2) }
    times += plain.to_enum(:scan, AT_HOUR_RE).map { offered_time(plain, Regexp.last_match, 1, nil) }
    times << '12:00' if plain.match?(/\bmeio[\s-]dia\b/)
    times.compact.uniq
  end

  def offered_time(plain, match, hour_group, min_group)
    before = plain[[match.begin(0) - 30, 0].max...match.begin(0)]
    return nil if plain[match.end(0), 25].to_s.match?(NEGATED_AFTER) || before.match?(NEGATED_BEFORE)

    time_of(match[hour_group], min_group && match[min_group])
  end

  def time_of(hour, min)
    h = hour.to_i
    m = min.to_i
    return nil unless HOURS.cover?(h) && m < 60

    format('%<h>02d:%<m>02d', h: h, m: m)
  end

  WEEKDAY_RE = /\b(proxima\s+|proximo\s+)?(segunda|terca|quarta|quinta|sexta|sabado|domingo)(?:[\s-]feira)?(\s+que\s+vem)?\b/

  def parse_dates(plain, base) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    dates = []
    plain.scan(%r{\b(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?\b}) { |d, m, y| dates << dated(base, d, m, y) }
    plain.scan(%r{\bdia\s+(\d{1,2})\b(?!\s*/)}) { |(d)| dates << next_month_day(base, d.to_i) }
    plain.scan(WEEKDAY_RE) do |next_word, day, that_comes|
      wday = WEEKDAY_INDEX[day]
      ahead = (wday - base.wday) % 7
      dates << (base + (ahead.zero? ? 7 : ahead))
      dates << base if ahead.zero? && next_word.nil? && that_comes.nil?
    end
    dates << base if plain.match?(/\bhoje\b/)
    if plain.match?(/\bdepois de amanha\b/)
      dates << (base + 2)
    elsif plain.match?(/\bamanha\b/)
      dates << (base + 1)
    end
    dates.compact.uniq.select { |d| d >= base }
  end

  def dated(base, day, month, year)
    y = year.present? ? year.to_i : base.year
    y += 2000 if y < 100
    date = Date.new(y, month.to_i, day.to_i)
    date = date.next_year if year.blank? && date < base
    date
  rescue ArgumentError
    nil
  end

  def next_month_day(base, mday)
    return nil unless (1..31).cover?(mday)

    [base, base.next_month.beginning_of_month].each do |month|
      date = Date.new(month.year, month.month, mday)
      return date if date >= base
    rescue ArgumentError
      next
    end
    nil
  end

  # ── autorização ───────────────────────────────────────────────────────────
  # { offer:, doctor:, date:, time:, unit: } quando a equipe ofereceu ESTE dia e
  # horário (exatos), ainda não usou a oferta e a Agenda aceita encaixe ali.
  # rubocop:disable Metrics/ParameterLists, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
  def authorization(conversation, date:, time:, unit:, modality: Crm::AgendaSlots::AI_MODALITY, now: Time.current)
    offer = latest(conversation, now: now)
    return nil unless offer&.exact? && !used?(conversation, offer)

    date = date.to_date
    time = time.to_s.strip
    return nil unless offer.dates.include?(date) && offer.times.include?(time)
    return nil if offer.units.any? && offer.units.exclude?(unit.to_s)

    doctor = Crm::AgendaSlots.team_slot(conversation.account, date: date, time: time, unit: unit, modality: modality)
    doctor && { offer: offer, doctor: doctor, date: date, time: time, unit: unit.to_s }
  rescue ArgumentError, TypeError
    nil
  end
  # rubocop:enable Metrics/ParameterLists, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity

  # o horário serve para a IA? lista dos robôs OU encaixe autorizado pela equipe
  def slot_ok?(conversation, date:, time:, unit:, modality: Crm::AgendaSlots::AI_MODALITY, account: nil) # rubocop:disable Metrics/ParameterLists
    account ||= conversation&.account
    return true if Crm::AgendaSlots.slot_available?(account, date: date, time: time, unit: unit, modality: modality)

    conversation.present? && authorization(conversation, date: date, time: time, unit: unit, modality: modality).present?
  end

  # horários exatos da oferta que a Agenda aceita: [{date:, time:, unit:, doctor:}]
  def open_slots(conversation, offer, modality: Crm::AgendaSlots::AI_MODALITY)
    units = offer.units.presence || %w[tatuape paulista]
    offer.dates.product(offer.times, units).filter_map do |date, time, unit|
      doctor = Crm::AgendaSlots.team_slot(conversation.account, date: date, time: time, unit: unit, modality: modality)
      doctor && { date: date, time: time, unit: unit, doctor: doctor }
    end
  end

  def used?(conversation, offer)
    attrs = Conversation.where(id: conversation.id).pick(:additional_attributes) || {}
    Array(attrs[USED_KEY]).any? { |u| u['msg'].to_i == offer.message_id }
  end

  def consume!(conversation, auth)
    Cevico::AttributeMerge.merge!(conversation) do |attrs|
      list = Array(attrs[USED_KEY]).last(9)
      attrs.merge(USED_KEY => list + [{ 'msg' => auth[:offer].message_id, 'slot' => "#{auth[:date]} #{auth[:time]} #{auth[:unit]}",
                                        'at' => Time.current.iso8601 }])
    end
  rescue StandardError => e
    Rails.logger.warn "[Crm::TeamOffer] consume!: #{e.message}"
  end

  # "Encaixe autorizado pela equipe: Fulana ofereceu sex 04/12 15:15 (mensagem de 02/12 14:31)"
  def note_text(auth)
    "🙋 Encaixe autorizado pela equipe: #{auth[:offer].author} ofereceu #{slot_label(auth[:date], auth[:time], auth[:unit])} " \
      "(mensagem de #{auth[:offer].stamp})"
  end

  def slot_label(date, time, unit)
    "#{Crm::AgendaSlots::WEEKDAYS[date.wday]} #{date.strftime('%d/%m')} às #{time} · " \
      "#{Crm::AgendaSlots::UNIT_LABELS[unit.to_s] || unit}"
  end

  def days_label(dates)
    dates.map { |d| "#{Crm::AgendaSlots::WEEKDAYS[d.wday]} #{d.strftime('%d/%m')}" }.join(' ou ')
  end

  # ── texto para a IA (contexto da resposta e ferramenta horarios_do_dia) ────
  def context_line(conversation, task_tool: true, now: Time.current)
    offer = latest(conversation, now: now)
    return nil if offer.nil? || used?(conversation, offer)

    head = "- OFERTA DA EQUIPE (lida pelo sistema): #{offer.author}, uma PESSOA da equipe, escreveu ao paciente em " \
           "#{offer.stamp}: \"#{offer.text.truncate(220)}\"."
    "#{head} #{guidance(conversation, offer, task_tool: task_tool)}"
  end

  def guidance(conversation, offer, task_tool: true)
    slots = offer.exact? ? open_slots(conversation, offer) : []
    return exact_guidance(offer, slots) if slots.any?

    vague_guidance(offer, task_tool: task_tool, exact_blocked: offer.exact?)
  end

  def exact_guidance(offer, slots)
    list = slots.map { |s| "#{slot_label(s[:date], s[:time], s[:unit])} (#{s[:doctor]})" }.join('; ')
    "Horário EXATO oferecido pela equipe: #{list}. É ENCAIXE AUTORIZADO PELA EQUIPE, válido até " \
      "#{offer.expires_at.in_time_zone(TZ).strftime('%d/%m %H:%M')}: se o paciente aceitar (ou já aceitou), confirme e " \
      'marque nesse dia e horário (agendar=true; quem já tem consulta, remarcar_consulta), mesmo que ele NÃO esteja em ' \
      'HORÁRIOS DISPONÍVEIS e mesmo que horarios_do_dia diga que o dia está no limite. NUNCA diga que esse horário não dá ' \
      'nem desminta a equipe. Outro dia ou outro horário seguem a lista normal.'
  end

  def vague_guidance(offer, task_tool:, exact_blocked:)
    days = days_label(offer.dates)
    why = exact_blocked ? 'O sistema não consegue marcar esse horário sozinho (a Agenda está fechada ou travada nele)' : 'Não tem horário exato'
    tail = if task_tool
             "abra (ou complemente) a tarefa da equipe com abrir_tarefa (urgencia normal), com o dia oferecido (#{days}) " \
               'e a preferência do paciente.'
           else
             'avise a equipe (chamar_humano).'
           end
    "A equipe ofereceu #{days}. #{why}: NUNCA diga que esse dia não tem vaga nem desminta a equipe, e não marque sozinho. " \
      "Diga que a equipe vai confirmar o horário certinho com ele e #{tail}"
  end
end
