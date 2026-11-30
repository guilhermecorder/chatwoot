# 🔎 VIGIA DO AGENDAMENTO (item 433): a cada 15 min varre as conversas das
# caixas do Atendente de Agendamento atrás de quem QUIS marcar e ficou sem
# consulta (Crm::SchedulingWatch::Round) e, às 11h e às 14h dos dias úteis,
# avisa a responsável por WhatsApp (Crm::SchedulingWatch::Notifier).
# Desligado por padrão: só trabalha na conta com ai_config.scheduling_watch
# enabled = true. Com o vigia desligado a rodada só deixa o sinal de vida.
# Com account_id = "Varrer agora" pedido na tela (uma conta, uma vez).
class Crm::SchedulingWatchJob < ApplicationJob
  queue_as :low
  # sem nova tentativa automática: a próxima rodada (15 min) é a nova tentativa
  sidekiq_options retry: 0

  LOCK_KEY = 'cevico:vigia_agendamento:conta:%<id>s'.freeze
  LOCK_TTL = 10.minutes

  def perform(account_id = nil)
    scope = CrmSetting.where("ai_config -> '#{Crm::SchedulingWatch::CONFIG_KEY}' IS NOT NULL")
    scope = scope.where(account_id: account_id) if account_id
    scope.find_each { |settings| run_account(settings) }
    Crm::CronHealth.ran!('vigia_agendamento') unless account_id # sinal de vida da rodada do cron
  end

  private

  def run_account(settings)
    return unless Crm::SchedulingWatch.config(settings.ai_config)['enabled']

    tag = "[#{Crm::SchedulingWatch::NAME}] conta #{settings.account_id}"
    # uma rodada por conta de cada vez (o cron e o "Varrer agora" não se atropelam)
    ran = Redis::LockManager.new.with_lock(format(LOCK_KEY, id: settings.account_id), LOCK_TTL.to_i) do
      result = Crm::SchedulingWatch::Round.new(settings).call
      notices = Crm::SchedulingWatch::Notifier.new(settings).call
      Rails.logger.info "#{tag}: #{result.inspect} avisos=#{notices.inspect}"
    end
    Rails.logger.info "#{tag}: outra rodada em andamento, pulei" unless ran
  rescue StandardError => e
    Rails.logger.error "[#{Crm::SchedulingWatch::NAME}] conta #{settings.account_id}: #{e.message}"
    Crm::CronHealth.failed!('vigia_agendamento', e, account: settings.account)
  end
end
