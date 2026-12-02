# 🎧 ITEM 455 — DASHBOARD DOS AGENTES 2.0 (02/12/2026). O monitoramento a fundo de cada atendente, com a tecnologia
# da "Equipe comercial" da LIFE (Crm::TeamResponse): rotina no horário comercial, tempo de resposta ao paciente,
# intervalos, entrada no sistema, com quem conversou e quem andou no funil depois. Soma, por pessoa, o que o
# Dashboard dos Agentes já media (consultas e cirurgias que ela agendou, ligações, resposta ao Radar).
# Acesso: o mesmo nó do Dashboard dos Agentes (relatorios.agentes). Cache de 5 min por período.
class Api::V1::Accounts::Crm::TeamMonitorsController < Api::V1::Accounts::BaseController
  include Crm::ResolvesPeriod
  include Crm::AgentPerformance

  TZ = ActiveSupport::TimeZone['America/Sao_Paulo']
  CACHE_TTL = 5.minutes
  MAX_DAYS = 400 # "Este ano" cabe; mais que isso é pesado demais para a tela

  def show
    since, until_at = standard_period_range || [TZ.now.beginning_of_month, TZ.now.end_of_day]
    since = [since, until_at - MAX_DAYS.days].max
    key = ['cevico_team_monitor_v2', account.id, since.to_i, (until_at.to_i / 300), admins?]
    payload = Rails.cache.fetch(key, expires_in: CACHE_TTL) { build(since, until_at, admins?) }
    render json: payload.merge(period: params[:preset].presence || 'month')
  end

  private

  def account
    Current.account
  end

  # a chavinha "Com administradores" da tela
  def admins?
    ActiveModel::Type::Boolean.new.cast(params[:admins]) || false
  end

  def build(since, until_at, admins)
    report = Crm::TeamResponse.new(account, since: since, until_at: until_at, admins: admins).call
    ids = report[:people].pluck(:id).grep(Integer)
    extras = ids.any? ? extras_by_user(since, until_at, ids) : {}
    report[:people].each { |p| p[:extras] = extras[p[:id]] }
    report.merge(since: since.in_time_zone(TZ).to_date.iso8601, until: until_at.in_time_zone(TZ).to_date.iso8601)
  end

  # o que o Dashboard dos Agentes já media (Crm::AgentPerformance), só das pessoas da tela
  def extras_by_user(since, until_at, ids)
    radar = radar_stats(since, until_at)
    agents_rows(since, until_at, radar[:by_responder], user_ids: ids).to_h do |row|
      [row[:id], row.slice(:appointments_created, :surgeries_created, :calls_answered, :calls_talk_minutes,
                           :radar_responded, :radar_avg_response_min, :conversations_assigned,
                           :conversations_resolved)]
    end
  rescue StandardError => e
    Rails.logger.warn "[TeamMonitor] extras: #{e.class}: #{e.message}"
    {}
  end
end
