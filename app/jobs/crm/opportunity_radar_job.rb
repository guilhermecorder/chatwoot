# Roda o Radar de Oportunidades para as contas que têm o agente configurado.
# O cron dispara a cada 10 min, mas o job só age dentro do expediente
# (07:30–18:00 de São Paulo); fora dele roda apenas a cada 4 horas
# (20h, 00h e 04h) — ver Crm::OpportunityRadarService.
class Crm::OpportunityRadarJob < ApplicationJob
  queue_as :low

  TZ = ActiveSupport::TimeZone['America/Sao_Paulo']

  # chave do agente → serviço (o Radar da Jornada é o mesmo motor, item 427)
  RADARS = {
    'opportunity' => Crm::OpportunityRadarService,
    'journey_radar' => Crm::JourneyRadarService
  }.freeze

  # Sem argumentos = rodada do cron (todas as contas, janela de horário).
  # Com account_id + overrides = radar PONTUAL pedido na tela (roda uma vez).
  def perform(account_id = nil, overrides = {})
    if account_id
      account = Account.find(account_id)
      result = Crm::OpportunityRadarService.new(account: account).call(overrides)
      Rails.logger.info "[Crm::OpportunityRadar] radar pontual account=#{account_id} #{result.inspect}"
      return
    end

    # 🚨 #217: fora do horário o cron também está vivo — deixa o sinal de vida
    return Crm::CronHealth.ran!('radar') unless should_run_now?

    CrmSetting.find_each do |settings|
      agents = (settings.ai_config || {})['agents'] || {}
      # 📡 item 427: os dois Radares (entrada e jornada), cada um com o seu
      # interruptor — um falhar não impede o outro de rodar
      RADARS.each do |agent_key, service_class|
        run_radar(settings, agents[agent_key] || {}, service_class)
      end
    end
    Crm::CronHealth.ran!('radar') # 🚨 #217: sinal de vida da rodada (o vigia confere)
  end

  private

  def run_radar(settings, radar, service_class)
    # opt-in explícito: só roda com o interruptor LIGADO (enabled == true)
    return unless radar['enabled'] == true
    # sem vigia (formato novo) nem coluna (formato antigo) = radar desligado
    return if Array(radar['watchers']).empty? && Array(radar['stage_ids']).empty?

    result = service_class.new(account: settings.account).call
    Rails.logger.info "[#{service_class.name}] account=#{settings.account_id} #{result.inspect}"
  rescue StandardError => e
    Rails.logger.error "[#{service_class.name}] account=#{settings.account_id} falhou: #{e.message}"
    Crm::CronHealth.failed!('radar', e, account: settings.account) # 🚨 #217: avisa se repetir
  end

  # expediente (07:30–18:00 SP): toda execução do cron (a cada 10 min).
  # noite/madrugada: só nas janelas de 4 em 4 horas (20h, 00h, 04h).
  def should_run_now?
    now = TZ.now
    minutes = (now.hour * 60) + now.min
    daytime = minutes >= (7 * 60) + 30 && minutes < 18 * 60
    return true if daytime

    [20, 0, 4].include?(now.hour) && now.min < 10
  end
end
