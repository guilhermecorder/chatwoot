# 👓 30/11: roda todo dia de madrugada (config/schedule.yml) e leva cada card
# da base para a coluna do tempo que ele tem hoje (Otica::BaseRefresh).
class Otica::BaseRefreshJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    moved = Otica::BaseRefresh.run_all!
    Rails.logger.info "[Otica::BaseRefreshJob] #{moved} card(s) da base mudaram de coluna"
  end
end
