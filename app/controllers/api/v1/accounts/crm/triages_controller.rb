# 🚦 CONVERSAS 2.0 — TRIAGEM (item 439): cada conversa recente da 1ª fase em UMA
# fila (sem atendimento, para você, IA cuidando, em follow-up, encerradas,
# agendaram), com os números do "100% de atendimento". Regra em Crm::Triage.
# Acesso: nó `conversas` (ver lê a tela; editar marca "Visto").
#   GET  crm/triage?preset=last7                         a tela inteira (cache de 45 s)
#   GET  crm/triage/rows?preset=&fila=&etapa=&sub=&limit= uma lista filtrada (até 100)
#   POST crm/triage/mark  conversation_id + status (visto | aberto) → a linha
#   GET  crm/triage/ia?preset=today|last7|last30 (ou from/to AAAA-MM-DD) [&inbox_id=]
#        🤖 a IA no atendimento (retorno dele de 30/11): quanto a IA cuidou sozinha, se
#        acertou, quem agendou e as mensagens da equipe; regra em Crm::Triage::AiShare.
#        A ação se chama analytics para valer como LEITURA no catálogo de acessos.
class Api::V1::Accounts::Crm::TriagesController < Api::V1::Accounts::BaseController
  include Crm::ResolvesPeriod

  def show
    render json: triage.payload
  end

  def rows
    limit = params[:limit].presence ? params[:limit].to_i : Crm::Triage::ROWS_DEFAULT
    render json: triage.rows(fila: filter(:fila, Crm::Triage::FILA_KEYS), etapa: filter(:etapa, Crm::Triage::ETAPAS.map(&:first)),
                             sub: params[:sub].presence&.to_s, limit: limit.clamp(1, Crm::Triage::ROWS_MAX))
  end

  def mark
    status = params[:status].to_s
    unless Crm::Triage::MARK_STATUSES.include?(status)
      return render json: { error: 'Situação inválida (use visto ou aberto).' },
                    status: :unprocessable_entity
    end

    conversation = Current.account.conversations.find_by!(display_id: params[:conversation_id])
    since, until_at = period
    row = Crm::Triage.mark!(account: Current.account, conversation: conversation, status: status, user: Current.user,
                            since: since, until_at: until_at)
    return render json: { error: 'Esta conversa não está na triagem.' }, status: :unprocessable_entity if row.nil?

    render json: row
  end

  def analytics
    since, until_at = ai_period
    render json: Crm::Triage::AiShare.new(account: Current.account, since: since, until_at: until_at,
                                         inbox_id: params[:inbox_id].presence&.to_i).payload
  end

  private

  def triage
    since, until_at = period
    Crm::Triage.new(account: Current.account, since: since, until_at: until_at, preset: params[:preset])
  end

  # só os períodos da régua que a triagem aceita (padrão: últimos 7 dias); mais de 31 dias é cortado
  def period
    params[:preset] = Crm::Triage::DEFAULT_PRESET unless Crm::Triage::PRESETS.include?(params[:preset].to_s)
    standard_period_range
  end

  # 🤖 o período dos indicadores da IA: Hoje · 7 dias · 30 dias (ou de/até); padrão 7 dias,
  # até 92 dias (o resto é cortado no serviço)
  def ai_period
    now = PERIOD_TZ.now
    return [(now - 29.days).beginning_of_day, now.end_of_day] if params[:preset].to_s == 'last30'
    return custom_period_range(now) if params[:from].present? || params[:to].present?

    params[:preset] = Crm::Triage::DEFAULT_PRESET unless Crm::Triage::AiShare::PRESETS.include?(params[:preset].to_s)
    standard_period_range
  end

  def filter(key, allowed)
    value = params[key].to_s
    allowed.include?(value) ? value : nil
  end
end
