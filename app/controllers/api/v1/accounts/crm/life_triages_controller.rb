# 🚦 CONVERSAS 2.0 DA LIFE — TRIAGEM (01/12/2026): cada conversa recente em UMA fila (sem atendimento, para você,
# IA cuidando, em follow-up, encerradas, fecharam), do mais quente para o mais frio. Regra em Crm::LifeTriage.
# Acesso: nó `conversas` (ver lê a tela; editar marca "Visto").
#   GET  crm/life_triage                                    a lista: filas + linhas de trabalho, sem período
#   GET  crm/life_triage?parte=numeros&preset=…(&from=&to=) os números do período (régua de sempre; até 92 dias)
#   GET  crm/life_triage/rows?fila=&etapa=&sub=&limit=      uma fila filtrada (até 100)
#   POST crm/life_triage/mark  conversation_id + status (visto | aberto) → a linha
class Api::V1::Accounts::Crm::LifeTriagesController < Api::V1::Accounts::BaseController
  include Crm::ResolvesPeriod

  def show
    render json: (params[:parte].to_s == 'numeros' ? numbers_triage : list_triage).payload
  end

  def rows
    limit = params[:limit].presence ? params[:limit].to_i : Crm::LifeTriage::ROWS_DEFAULT
    render json: list_triage.rows(fila: filter(:fila, Crm::LifeTriage::FILA_KEYS), etapa: filter(:etapa, Crm::LifeTriage::ETAPA_KEYS),
                                  sub: filter(:sub, Crm::LifeTriage::SUB_KEYS), limit: limit.clamp(1, Crm::LifeTriage::ROWS_MAX))
  end

  def mark
    status = params[:status].to_s
    unless Crm::LifeTriage::MARK_STATUSES.include?(status)
      return render json: { error: 'Situação inválida (use visto ou aberto).' },
                    status: :unprocessable_entity
    end

    conversation = Current.account.conversations.find_by!(display_id: params[:conversation_id])
    row = Crm::LifeTriage.mark!(account: Current.account, conversation: conversation, status: status, user: Current.user)
    return render json: { error: 'Esta conversa não está na triagem.' }, status: :unprocessable_entity if row.nil?

    render json: row
  end

  private

  def list_triage
    Crm::LifeTriage.list(account: Current.account)
  end

  def numbers_triage
    params[:preset] = Crm::LifeTriage::DEFAULT_PRESET unless Crm::LifeTriage::NUMBER_PRESETS.include?(params[:preset].to_s)
    since, until_at = standard_period_range
    Crm::LifeTriage.new(account: Current.account, since: since, until_at: until_at, preset: params[:preset], modo: 'numeros')
  end

  def filter(key, allowed)
    value = params[key].to_s
    allowed.include?(value) ? value : nil
  end
end
