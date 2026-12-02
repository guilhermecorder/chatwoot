# 🎧 ITEM 455 — DASHBOARD DOS AGENTES 2.0 (02/12/2026). O monitoramento a fundo de cada atendente, com a tecnologia
# da "Equipe comercial" da LIFE (Crm::TeamResponse): rotina no horário comercial, tempo de resposta ao paciente,
# intervalos, entrada no sistema, com quem conversou e quem andou no funil depois. Soma, por pessoa, o que o
# Dashboard dos Agentes já media (consultas e cirurgias que ela agendou, ligações, resposta ao Radar).
# Acesso: o mesmo nó do Dashboard dos Agentes (relatorios.agentes).
# ⚡ item 456: o resultado fica guardado e é preparado em segundo plano (Crm::TeamMonitorCache). Período longo que
# ainda não está pronto devolve `calculando: true` na hora (a tela pergunta de novo) em vez de estourar o tempo.
class Api::V1::Accounts::Crm::TeamMonitorsController < Api::V1::Accounts::BaseController
  include Crm::ResolvesPeriod

  TZ = ActiveSupport::TimeZone['America/Sao_Paulo']

  def show
    since, until_at = Crm::TeamMonitorCache.clamp(*(standard_period_range || default_range))
    payload = Crm::TeamMonitorCache.read(account, since, until_at, admins?)
    payload ||= Crm::TeamMonitorCache.build!(account, since, until_at, admins?) if Crm::TeamMonitorCache.inline?(since, until_at)
    return render json: payload.merge(period: period) if payload

    Crm::TeamMonitorCache.enqueue(account, since, until_at, admins?)
    render json: { calculando: true, period: period }
  end

  private

  def account
    Current.account
  end

  def period
    params[:preset].presence || 'month'
  end

  def default_range
    [TZ.now.beginning_of_month, TZ.now.end_of_day]
  end

  # a chavinha "Com administradores" da tela
  def admins?
    ActiveModel::Type::Boolean.new.cast(params[:admins]) || false
  end
end
