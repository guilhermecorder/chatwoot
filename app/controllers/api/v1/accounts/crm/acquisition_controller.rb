# 🧭 item 446 (01/12) — ORIGEM em todos os indicadores + Meu Painel · Aquisição.
#   origin  quem chegou/agendou/… veio de qual fonte e caixa (sem R$):
#           administrador ou quem tem inicio.indicadores (painel completo)
#   board   visão geral por fonte, com investimento, custo por etapa e ROAS
#   detail  campanhas e anúncios de uma fonte (?fonte=)
#           board e detail têm R$: administrador ou quem tem inicio.aquisicao
# Período: a MESMA régua do home/journey (Crm::ResolvesPeriod) + base de comparação;
# lente fixa na clínica (Crm::Acquisition::People). Cache de 10 min por conta e período.
class Api::V1::Accounts::Crm::AcquisitionController < Api::V1::Accounts::BaseController
  include Crm::ResolvesPeriod

  TZ = ActiveSupport::TimeZone['America/Sao_Paulo']
  CACHE_VERSION = 'v451'.freeze

  before_action -> { require_node!('inicio.indicadores') }, only: [:origin]
  before_action -> { require_node!('inicio.aquisicao') }, only: [:board, :detail]

  def origin
    render json: cached('origin') { Crm::Acquisition::Origin.new(**period_args).call }
  end

  def board
    render json: cached('board') { Crm::Acquisition::Board.new(**period_args).call }
  end

  def detail
    fonte = params[:fonte].to_s
    return render json: { error: 'Fonte desconhecida.' }, status: :unprocessable_entity unless Crm::Acquisition::Fontes::KEYS.include?(fonte)

    render json: cached('detail', fonte) { Crm::Acquisition::Detail.new(**period_args, fonte: fonte).call }
  end

  private

  def require_node!(node)
    return if can_node?(node)

    render json: { error: 'Você não tem acesso a esta área. Peça a um administrador.' }, status: :forbidden
  end

  def can_node?(node)
    return true if Current.account_user&.administrator? == true

    Cevico::Access.for(Current.account, Current.user, account_user: Current.account_user).can?(node, 'view')
  end

  def period_args
    since, until_at = period
    { account: Current.account, since: since, until_at: until_at, compare: comparison }
  end

  def period
    @period ||= standard_period_range || [TZ.now.beginning_of_day, TZ.now.end_of_day]
  end

  def comparison
    @comparison ||= period_comparison(*period)
  end

  def cached(kind, extra = nil)
    since, until_at = period
    key = ['cevico:acquisition', CACHE_VERSION, kind, Current.account.id, since.to_i, until_at.to_i, comparison.cache_key, extra].join(':')
    Rails.cache.fetch(key, expires_in: 10.minutes) { JSON.parse(yield.to_json) }
  end
end
