# 📊 ITEM 459 (03/12): tela "Pesquisa de satisfação" — o NPS enviado à mão.
# Toda a regra mora em Crm::NpsManual (quem aparece, cercas, envio e a marca
# que deixa a resposta com o Atendente de Pós-operatório).
class Api::V1::Accounts::Crm::SatisfactionSurveysController < Api::V1::Accounts::BaseController
  include Crm::ResolvesPeriod

  # GET — a lista do período (padrão: 90 dias, o PRK pede 29 dias de espera)
  def show
    since, until_at = standard_period_range || [(Crm::ResolvesPeriod::PERIOD_TZ.now - 89.days).beginning_of_day,
                                                Crm::ResolvesPeriod::PERIOD_TZ.now.end_of_day]
    rows = manual.rows(since, until_at)
    render json: { rows: rows, counts: manual.counts(rows), numbers: manual.numbers, template: manual.template_name,
                   period: { since: since, until: until_at } }
  end

  # GET preview?key=t123 — a mensagem já montada para este paciente
  def preview
    data = manual.preview(params[:key])
    render json: data, status: data[:error] ? :unprocessable_entity : :ok
  end

  # POST deliver { key:, inbox_id: }
  def deliver
    result = manual.deliver(params[:key], params[:inbox_id])
    return render json: { error: result[:error] }, status: :unprocessable_entity unless result[:ok]

    render json: { row: result[:row], conversation_id: result[:conversation_id] }
  end

  private

  def manual
    @manual ||= Crm::NpsManual.new(account: Current.account, user: Current.user)
  end
end
