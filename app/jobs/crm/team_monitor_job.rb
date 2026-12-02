# ⚡ item 456: calcula um período do Dashboard dos Agentes 2.0 em segundo plano e guarda pronto
# (Crm::TeamMonitorCache). A tela, que recebeu `calculando: true`, pergunta de novo e acha pronto.
class Crm::TeamMonitorJob < ApplicationJob
  queue_as :low

  def perform(account_id, since_i, until_i, admins)
    account = Account.find_by(id: account_id)
    return unless account

    tz = Crm::TeamMonitorCache::TZ
    since = Time.zone.at(since_i).in_time_zone(tz)
    until_at = Time.zone.at(until_i).in_time_zone(tz)
    Crm::TeamMonitorCache.build!(account, since, until_at, admins)
  ensure
    Crm::TeamMonitorCache.release(account, since, until_at, admins) if account && since && until_at
  end
end
