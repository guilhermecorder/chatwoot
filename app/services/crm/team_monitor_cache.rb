# ⚡ ITEM 456 (02/12/2026) — o Dashboard dos Agentes 2.0 (item 455) abre NA HORA. No ar, o 1º pedido de "Mês passado"
# (mês inteiro calculado do zero, servidor recém-ligado) passou do tempo limite e a tela disse "Não consegui carregar".
# Agora:
#   · o resultado fica guardado: período FECHADO (terminou antes de hoje) por 24 h; período aberto por 30 min;
#   · um trabalho de fundo (Crm::TeamMonitorWarmJob, de 20 em 20 min) deixa prontos "Mês passado", "Este mês" e
#     "Últimos 7 dias" (só a equipe, sem administradores), então a tela quase sempre já acha pronto;
#   · período que não está pronto e é longo (mais de 8 dias) é calculado em segundo plano (Crm::TeamMonitorJob) e a
#     tela recebe `calculando: true` e pergunta de novo; período curto calcula na hora, como antes.
# 🔧 10/12/2026 — o guardado mora no REDIS. Antes ia para o Rails.cache, que na produção é uma pasta no disco de cada
# contêiner: o SIDEKIQ calculava e guardava no disco dele, o WEB nunca achava e a tela ficava em "calculando" até
# desistir ("Não consegui carregar"). Quebrou de vez em 09/12, quando "Este mês" passou de 8 dias e deixou de ser
# calculado na hora pelo WEB. O Redis é o mesmo para os dois, então o que um guarda o outro acha.
module Crm::TeamMonitorCache
  module_function

  TZ = ActiveSupport::TimeZone['America/Sao_Paulo']
  VERSION = 'cevico_team_monitor_v3'.freeze
  OPEN_TTL = 30.minutes
  CLOSED_TTL = 24.hours
  LOCK_TTL = 3.minutes
  INLINE_MAX = 8.days
  MAX_DAYS = 400 # "Este ano" cabe; mais que isso é pesado demais para a tela
  WARM_PRESETS = %w[last_month month last7].freeze

  # onde fica guardado: o Redis que WEB e SIDEKIQ dividem ($alfred já é um ConnectionPool, por isso `pool: false`,
  # como no rack_attack). Nos testes, o Rails.cache (que cada teste troca por uma memória).
  def store
    return Rails.cache if Rails.env.test?

    @store ||= redis_store
  end

  def redis_store
    ActiveSupport::Cache::RedisCacheStore.new(redis: $alfred, pool: false, namespace: 'team_monitor') # rubocop:disable Style/GlobalVars
  end

  # o período pedido, cortado em 400 dias
  def clamp(since, until_at)
    [[since, until_at - MAX_DAYS.days].max, until_at]
  end

  def key(account, since, until_at, admins)
    [VERSION, account.id, since.to_i, until_at.to_i, admins ? 1 : 0]
  end

  def read(account, since, until_at, admins)
    store.read(key(account, since, until_at, admins))
  end

  def closed?(until_at)
    until_at < Time.current.in_time_zone(TZ).beginning_of_day
  end

  def inline?(since, until_at)
    until_at - since <= INLINE_MAX
  end

  # calcula e guarda
  def build!(account, since, until_at, admins)
    payload = compute(account, since, until_at, admins)
    store.write(key(account, since, until_at, admins), payload,
                expires_in: closed?(until_at) ? CLOSED_TTL : OPEN_TTL)
    payload
  end

  # pede o cálculo em segundo plano (uma vez só por período, mesmo com várias telas abertas)
  def enqueue(account, since, until_at, admins)
    lock = [*key(account, since, until_at, admins), 'calculando']
    return false unless store.write(lock, true, unless_exist: true, expires_in: LOCK_TTL)

    Crm::TeamMonitorJob.perform_later(account.id, since.to_i, until_at.to_i, admins)
    true
  end

  def release(account, since, until_at, admins)
    store.delete([*key(account, since, until_at, admins), 'calculando'])
  end

  # os mesmos períodos da régua padrão (Crm::ResolvesPeriod), para a chave bater com a da tela
  def preset_range(preset, now = TZ.now)
    case preset
    when 'month' then [now.beginning_of_month, now.end_of_day]
    when 'last_month' then [now.last_month.beginning_of_month, now.last_month.end_of_month]
    when 'last7' then [(now - 6.days).beginning_of_day, now.end_of_day]
    end
  end

  def compute(account, since, until_at, admins)
    report = Crm::TeamResponse.new(account, since: since, until_at: until_at, admins: admins).call
    ids = report[:people].pluck(:id).grep(Integer)
    extras = ids.any? ? extras_by_user(account, since, until_at, ids) : {}
    report[:people].each { |p| p[:extras] = extras[p[:id]] }
    report.merge(since: since.in_time_zone(TZ).to_date.iso8601, until: until_at.in_time_zone(TZ).to_date.iso8601,
                 calculado_em: Time.current.iso8601)
  end

  # o que o Dashboard dos Agentes já media (Crm::AgentPerformance), só das pessoas da tela
  def extras_by_user(account, since, until_at, ids)
    perf = Performance.new(account)
    radar = perf.radar_stats(since, until_at)
    perf.agents_rows(since, until_at, radar[:by_responder], user_ids: ids).to_h do |row|
      [row[:id], row.slice(:appointments_created, :surgeries_created, :calls_answered, :calls_talk_minutes,
                           :radar_responded, :radar_avg_response_min, :conversations_assigned,
                           :conversations_resolved)]
    end
  rescue StandardError => e
    Rails.logger.warn "[TeamMonitor] extras: #{e.class}: #{e.message}"
    {}
  end

  # Crm::AgentPerformance é um módulo de controller (pede `account`); aqui ele roda fora da tela
  class Performance
    include Crm::AgentPerformance
    attr_reader :account

    def initialize(account)
      @account = account
    end
  end
end
