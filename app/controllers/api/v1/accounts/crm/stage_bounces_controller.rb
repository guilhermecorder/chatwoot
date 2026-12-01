# 🔁 item 448 (01/12): conserto das VOLTAS INDEVIDAS para "Envio de Orçamento"
# (Crm::StageBounce). Só administrador ou quem tem "tratamento de dados".
#   GET  crm/stage_bounces?days=90  → o que seria consertado (nada muda)
#   POST crm/stage_bounces/apply    → marca as voltas e devolve os cards parados
#   POST crm/stage_bounces/undo     → as entradas marcadas voltam a contar
class Api::V1::Accounts::Crm::StageBouncesController < Api::V1::Accounts::BaseController
  include Crm::AccessControl

  before_action -> { require_capability(:data_tools) }

  def show
    render json: Crm::StageBounce.summary(Current.account, since: since).merge(days: days)
  end

  def apply
    render json: Crm::StageBounce.apply!(Current.account, since: since).merge(days: days)
  end

  def undo
    render json: { undone: Crm::StageBounce.undo!(Current.account) }
  end

  private

  def days
    params[:days].present? ? params[:days].to_i.clamp(1, 365) : 90
  end

  def since
    days.days.ago.beginning_of_day
  end
end
