# 🌡️ TEMPERATURA DO CASO (item 438, Meu Painel 3). Pedido do Guilherme: a
# atendente responde primeiro quem está mais QUENTE na lista "Quase agendou",
# e quem decide a temperatura é o robô que analisa a conversa (o radar).
#
#   Crm::SchedulingWatch::Temperature.of(stamp:, radar:, now:)
#     → { temperatura: 'quente'|'morno'|'frio', motivo: 'frase curta', fonte: 'ia'|'regra' }
#
# fonte 'ia'    = a última leitura do radar (detalhe.temperatura) tem menos de 24 h;
# fonte 'regra' = sem leitura recente: vale o motivo do caso e há quanto tempo parou.
# Função pura: não lê banco, só os dois carimbos que recebe.
module Crm::SchedulingWatch::Temperature
  module_function

  TEMPERATURAS = %w[quente morno frio].freeze
  # motivos em que o paciente já estava quase marcando (escolheu, pediu, faltou um passo)
  HOT_MOTIVOS = %w[reservou_sem_gravar a_um_passo agendar_agora horario_recusado pediu_humano].freeze
  # motivo quente: quente até 24 h parado, morno até 72 h, depois frio
  HOT_LIMITS = { quente: 24, morno: 72 }.freeze
  # sem resposta: quente até 6 h, morno até 48 h, depois frio
  NO_REPLY_LIMITS = { quente: 6, morno: 48 }.freeze
  # os demais (retomar, negado, não atende, equipe…): morno até 48 h, depois frio
  OTHER_LIMITS = { quente: 0, morno: 48 }.freeze
  # leitura da IA vale por 24 h; depois volta a regra
  AI_FRESH_HOURS = 24
  # caso parado há 72 h ou mais nunca é quente, nem pela IA
  AI_HOT_CAP_HOURS = 72
  # motivo da IA reaproveitado só quando é curto (até 8 palavras e 60 letras)
  AI_MOTIVO_MAX_WORDS = 8
  AI_MOTIVO_MAX_CHARS = 60
  AI_MOTIVO_DEFAULT = 'Leitura da IA'.freeze

  # o começo da frase do motivo, por motivo do caso
  PHRASES = {
    'reservou_sem_gravar' => 'Reserva prometida há',
    'a_um_passo' => 'Escolheu horário há',
    'agendar_agora' => 'Escolheu horário há',
    'horario_recusado' => 'Horário recusado há',
    'pediu_humano' => 'Pediu uma pessoa há',
    'sem_resposta' => 'Esperando resposta há'
  }.freeze
  DEFAULT_PHRASE = 'Parado há'.freeze

  def of(stamp:, radar: nil, now: Time.current)
    stamp = stamp.is_a?(Hash) ? stamp : {}
    hours = hours_since(stamp, now)
    from_ai(radar, hours, now) || from_rule(stamp['motivo'].to_s, hours)
  end

  # ── regra ───────────────────────────────────────────────────────────────
  def from_rule(motivo, hours)
    limits = OTHER_LIMITS
    limits = NO_REPLY_LIMITS if motivo == 'sem_resposta'
    limits = HOT_LIMITS if HOT_MOTIVOS.include?(motivo)
    temperatura = 'frio'
    temperatura = 'morno' if hours < limits[:morno]
    temperatura = 'quente' if hours < limits[:quente]
    { temperatura: temperatura, motivo: "#{PHRASES[motivo] || DEFAULT_PHRASE} #{humanize(hours)}", fonte: 'regra' }
  end

  # ── leitura da IA (radar) ───────────────────────────────────────────────
  def from_ai(radar, hours, now) # rubocop:disable Metrics/CyclomaticComplexity
    return nil unless radar.is_a?(Hash)

    detail = radar['detalhe'].is_a?(Hash) ? radar['detalhe'] : {}
    value = detail['temperatura'].to_s
    return nil unless TEMPERATURAS.include?(value)

    read_at = parse_time(radar['lido_at'])
    return nil if read_at.nil? || (now - read_at) >= AI_FRESH_HOURS * 3600

    value = 'morno' if value == 'quente' && hours >= AI_HOT_CAP_HOURS
    { temperatura: value, motivo: ai_motivo(detail['motivo']), fonte: 'ia' }
  end

  def ai_motivo(text)
    text = text.to_s.squish
    return AI_MOTIVO_DEFAULT if text.blank? || text.length > AI_MOTIVO_MAX_CHARS || text.split.size > AI_MOTIVO_MAX_WORDS

    text
  end

  # ── tempo ───────────────────────────────────────────────────────────────
  # horas desde que o caso parou ('desde'; sem ele, 'detectado_at'; sem nenhum, 0)
  def hours_since(stamp, now)
    at = parse_time(stamp['desde']) || parse_time(stamp['detectado_at'])
    return 0.0 if at.nil?

    [(now - at) / 3600.0, 0.0].max
  end

  def parse_time(value)
    return value.in_time_zone if value.respond_to?(:in_time_zone) && !value.is_a?(String)
    return nil if value.blank?

    Time.zone.parse(value.to_s)
  rescue ArgumentError, TypeError
    nil
  end

  # 35 → "35 min"; 5,4 h → "5 h"; 100 h → "4 dias"
  def humanize(hours)
    minutes = (hours * 60).floor
    return "#{minutes} min" if minutes < 60
    return "#{hours.floor} h" if hours < 48

    "#{(hours / 24).floor} dias" # a partir de 48 h: sempre 2 dias ou mais
  end
end
