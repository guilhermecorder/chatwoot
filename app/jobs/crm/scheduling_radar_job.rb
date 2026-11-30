# 📡 RADAR DO AGENDAMENTO (item 434): roda UMA passada de uma conta
# (Crm::SchedulingRadar::Pass) e, logo depois, o aviso por WhatsApp às
# responsáveis com o que sobrou para gente (Crm::SchedulingWatch::Notifier).
#
# Quem chama: a rodada de 15 min do vigia (Crm::SchedulingWatchJob), quando
# chega um horário de passada, e o botão "Passar agora" da tela (slot manual).
# Não entra no cron por conta própria. Sem nova tentativa automática: a
# passada que falhou fica registrada com erro e a seguinte acontece no próximo
# horário (as cutucadas do follow-up voltam sozinhas enquanto isso).
class Crm::SchedulingRadarJob < ApplicationJob
  queue_as :low
  sidekiq_options retry: 0

  LOCK_KEY = 'cevico:radar_agendamento:conta:%<id>s'.freeze
  # até 600 leituras de poucos segundos cada: a trava cobre a passada mais longa
  LOCK_TTL = 60.minutes

  def perform(account_id, slot) # rubocop:disable Metrics/AbcSize
    settings = CrmSetting.find_by(account_id: account_id)
    return if settings.nil? || !Crm::SchedulingRadar.enabled?(settings.ai_config)

    tag = "[#{Crm::SchedulingRadar::NAME}] conta #{account_id} passada #{slot}"
    # uma passada por conta de cada vez (a do horário e o "Passar agora" não se atropelam)
    ran = Redis::LockManager.new.with_lock(format(LOCK_KEY, id: account_id), LOCK_TTL.to_i) do
      score = Crm::SchedulingRadar::Pass.new(settings, slot: slot).call
      Rails.logger.info "#{tag}: #{score.inspect}"
      notices = Crm::SchedulingWatch::Notifier.new(settings.reload).call(after_pass: true)
      Rails.logger.info "#{tag}: avisos=#{notices.inspect}" if notices.any?
    end
    Rails.logger.info "#{tag}: outra passada em andamento, pulei" unless ran
  rescue StandardError => e
    Rails.logger.error "[#{Crm::SchedulingRadar::NAME}] conta #{account_id}: #{e.class}: #{e.message}"
    Crm::CronHealth.failed!('vigia_agendamento', e, account: settings&.account, item: "radar passada #{slot}")
  end
end
