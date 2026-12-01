# 🚦 CONVERSAS 2.0 — TRIAGEM (item 439): cada conversa recente da 1ª fase em UMA
# fila (sem atendimento, para você, IA cuidando, em follow-up, encerradas,
# agendaram), com os números do "100% de atendimento". Regra em Crm::Triage.
# Acesso: nó `conversas` (ver lê a tela; editar marca "Visto").
# Ajuste 442 (retorno dele de 30/11 noite): a LISTA não tem período ("as conversas
# são as conversas"); os NÚMEROS seguem a régua de período de sempre e são só CEVICO.
#   GET  crm/triage                                       a lista: filas + linhas de trabalho, sem período
#   GET  crm/triage?parte=numeros&preset=…(&from=&to=)    os números: resumo, agendaram e o mapa
#        (preset da régua PeriodRuler: today yesterday last2 last7 last_week month
#        last_month last90 year custom; fora dela, 7 dias; até 92 dias, o resto é cortado)
#   GET  crm/triage/rows?fila=&etapa=&sub=&limit=         uma lista filtrada (até 100), sem período
#   POST crm/triage/mark  conversation_id + status (visto | aberto) → a linha
#   GET  crm/triage/ia?preset=…(&from=&to=) [&inbox_id=]  🤖 a IA no atendimento, na MESMA régua
#        (last30 da chavinha antiga ainda vale); regra em Crm::Triage::AiShare.
#        A ação se chama analytics para valer como LEITURA no catálogo de acessos.
class Api::V1::Accounts::Crm::TriagesController < Api::V1::Accounts::BaseController
  include Crm::ResolvesPeriod

  def show
    render json: (params[:parte].to_s == 'numeros' ? numbers_triage : list_triage).payload
  end

  def rows
    limit = params[:limit].presence ? params[:limit].to_i : Crm::Triage::ROWS_DEFAULT
    render json: list_triage.rows(fila: filter(:fila, Crm::Triage::FILA_KEYS), etapa: filter(:etapa, Crm::Triage::ETAPAS.map(&:first)),
                             sub: params[:sub].presence&.to_s, limit: limit.clamp(1, Crm::Triage::ROWS_MAX))
  end

  def mark
    status = params[:status].to_s
    unless Crm::Triage::MARK_STATUSES.include?(status)
      return render json: { error: 'Situação inválida (use visto ou aberto).' },
                    status: :unprocessable_entity
    end

    conversation = Current.account.conversations.find_by!(display_id: params[:conversation_id])
    row = Crm::Triage.mark!(account: Current.account, conversation: conversation, status: status, user: Current.user)
    return render json: { error: 'Esta conversa não está na triagem.' }, status: :unprocessable_entity if row.nil?

    render json: row
  end

  def analytics
    since, until_at = ai_period
    render json: Crm::Triage::AiShare.new(account: Current.account, since: since, until_at: until_at,
                                         inbox_id: params[:inbox_id].presence&.to_i).payload
  end

  private

  def list_triage
    Crm::Triage.list(account: Current.account)
  end

  def numbers_triage
    since, until_at = numbers_period
    Crm::Triage.new(account: Current.account, since: since, until_at: until_at, preset: params[:preset], modo: 'numeros')
  end

  # a régua de período (PeriodRuler + "Hoje + ontem"); fora dela, 7 dias
  def numbers_period
    params[:preset] = Crm::Triage::DEFAULT_PRESET unless Crm::Triage::NUMBER_PRESETS.include?(params[:preset].to_s)
    standard_period_range
  end

  # 🤖 o período dos indicadores da IA: a MESMA régua dos números (o corte de 92 dias
  # fica no serviço); last30 e de/até sem preset seguem valendo (telas antigas)
  def ai_period
    now = PERIOD_TZ.now
    return [(now - 29.days).beginning_of_day, now.end_of_day] if params[:preset].to_s == 'last30'
    return custom_period_range(now) if params[:preset].blank? && (params[:from].present? || params[:to].present?)

    numbers_period
  end

  def filter(key, allowed)
    value = params[key].to_s
    allowed.include?(value) ? value : nil
  end
end
