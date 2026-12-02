# ⚡ item 456: de 20 em 20 minutos deixa prontos os períodos mais abertos do Dashboard dos Agentes 2.0 ("Mês
# passado", "Este mês", "Últimos 7 dias", só a equipe). Período aberto é recalculado sempre (o guardado dura 30 min);
# o mês passado, que não muda mais, só quando ainda não está guardado.
class Crm::TeamMonitorWarmJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    Account.where(id: CrmSetting.select(:account_id)).find_each do |account|
      Crm::TeamMonitorCache::WARM_PRESETS.each { |preset| warm(account, preset) }
    rescue StandardError => e
      Rails.logger.error "[TeamMonitor] conta #{account.id}: #{e.class}: #{e.message}"
    end
  end

  private

  def warm(account, preset)
    since, until_at = Crm::TeamMonitorCache.clamp(*Crm::TeamMonitorCache.preset_range(preset))
    return if Crm::TeamMonitorCache.closed?(until_at) && Crm::TeamMonitorCache.read(account, since, until_at, false)

    Crm::TeamMonitorCache.build!(account, since, until_at, false)
  end
end
