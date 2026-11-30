# 🔎 VIGIA DO AGENDAMENTO (item 433): a cada 15 min varre as conversas das
# caixas do Atendente de Agendamento atrás de quem QUIS marcar e ficou sem
# consulta (Crm::SchedulingWatch::Round) e, às 11h e às 14h dos dias úteis,
# avisa a responsável por WhatsApp (Crm::SchedulingWatch::Notifier).
# Desligado por padrão: só trabalha na conta com ai_config.scheduling_watch
# enabled = true. Com o vigia desligado a rodada só deixa o sinal de vida.
# Com account_id = "Varrer agora" pedido na tela (uma conta, uma vez).
#
# 📡 item 434: a MESMA rodada dispara a passada do RADAR DO AGENDAMENTO quando
# chega um dos horários dele (padrão 08:00, 11:00, 14:00 e 18:00). A passada
# roda num job próprio (Crm::SchedulingRadarJob), que no fim manda o aviso às
# responsáveis. Com o radar ligado esta rodada trabalha mesmo com o vigia
# desligado (fecha os casos resolvidos) e as regras de texto ficam em repouso.
class Crm::SchedulingWatchJob < ApplicationJob
  queue_as :low
  # sem nova tentativa automática: a próxima rodada (15 min) é a nova tentativa
  sidekiq_options retry: 0

  LOCK_KEY = 'cevico:vigia_agendamento:conta:%<id>s'.freeze
  LOCK_TTL = 10.minutes

  def perform(account_id = nil)
    scope = CrmSetting.where("ai_config -> '#{Crm::SchedulingWatch::CONFIG_KEY}' IS NOT NULL " \
                             "OR ai_config -> '#{Crm::SchedulingRadar::CONFIG_KEY}' IS NOT NULL")
    scope = scope.where(account_id: account_id) if account_id
    scope.find_each { |settings| run_account(settings) }
    Crm::CronHealth.ran!('vigia_agendamento') unless account_id # sinal de vida da rodada do cron
  end

  private

  def run_account(settings) # rubocop:disable Metrics/AbcSize
    radar = Crm::SchedulingRadar.config(settings.ai_config)
    return unless Crm::SchedulingWatch.config(settings.ai_config)['enabled'] || radar['enabled']

    tag = "[#{Crm::SchedulingWatch::NAME}] conta #{settings.account_id}"
    # uma rodada por conta de cada vez (o cron e o "Varrer agora" não se atropelam)
    ran = Redis::LockManager.new.with_lock(format(LOCK_KEY, id: settings.account_id), LOCK_TTL.to_i) do
      result = Crm::SchedulingWatch::Round.new(settings).call
      notices = Crm::SchedulingWatch::Notifier.new(settings).call
      Rails.logger.info "#{tag}: #{result.inspect} avisos=#{notices.inspect}"
    end
    queue_radar_pass(settings, radar) if ran
    Rails.logger.info "#{tag}: outra rodada em andamento, pulei" unless ran
  rescue StandardError => e
    Rails.logger.error "[#{Crm::SchedulingWatch::NAME}] conta #{settings.account_id}: #{e.message}"
    Crm::CronHealth.failed!('vigia_agendamento', e, account: settings.account)
  end

  # 📡 chegou um horário de passada do radar e ela ainda não começou? manda rodar.
  # (a própria passada marca o horário antes de começar: pedir duas vezes não roda duas)
  def queue_radar_pass(settings, radar)
    return unless radar['enabled']

    slot = Crm::SchedulingRadar.due_slot(radar)
    return if slot.nil? || !Crm::SchedulingRadar.pass_pending?(settings.reload.ai_config, slot)

    Crm::SchedulingRadarJob.perform_later(settings.account_id, slot)
  end
end
