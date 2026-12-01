# 🧭 TRIAGEM DA LIFE: o que vale para a CONTA inteira numa rodada (lido uma vez só): os atendentes de IA ligados,
# as caixas deles, as colunas da Jornada da venda e os contatos que ficam de fora.
class Crm::LifeTriage::Context
  # colunas em que a pessoa já passou do orçamento e está perto do dinheiro (as mesmas do Meu Painel 3)
  FUNDO_KEYS = %w[vistoria pagamento proposta investimento credito].freeze
  WON_KEYS = %w[fechado instalado].freeze
  LOST_KEY = 'perdido'.freeze
  QUOTE_KEY = 'enviado'.freeze
  ETAPA_BY_KEY = {
    'sem' => 'novo_contato', 'leads' => 'novo_contato', 'sondagem' => 'novo_contato', 'conta' => 'novo_contato',
    'enviado' => 'orcamento', 'vistoria' => 'negociacao', 'pagamento' => 'negociacao', 'proposta' => 'negociacao',
    'investimento' => 'negociacao', 'credito' => 'negociacao', 'fechado' => 'fechou', 'instalado' => 'fechou'
  }.freeze

  attr_reader :account, :now, :since, :until_at, :ai_config, :agents, :live_agents, :stages, :quote_stage_ids,
              :excluded_contact_ids

  def initialize(account:, since:, until_at:, now: Time.current)
    @account = account
    @now = now
    @since = since
    @until_at = until_at
    @ai_config = CrmSetting.find_by(account_id: account.id)&.ai_config || {}
    all = (@ai_config['agents'] || {}).slice(*CrmListener::RESPONDER_KEYS)
    @agents = all.select { |_key, a| a.is_a?(Hash) && a['enabled'] == true }
    @live_agents = @agents.select { |_key, a| Crm::ResponderAgentJob.live_mode?(a) }
    load_stages
    @excluded_contact_ids = partner_contact_ids
  end

  # caixas dos atendentes de IA ligados; sem nenhum configurado, todas as caixas da conta
  def inbox_ids
    @inbox_ids ||= begin
      ids = agents.values.flat_map { |a| Array(a['inbox_ids']).map(&:to_i) }.uniq
      ids.presence || account.inboxes.pluck(:id)
    end
  end

  # um atendente de IA ao vivo cobre esta caixa e esta coluna (ou o "sem cartão")?
  def ai_covers?(inbox_id, stage_id)
    live_agents.any? do |_key, a|
      next false unless Array(a['inbox_ids']).map(&:to_i).include?(inbox_id)

      stage_id ? Array(a['stage_ids']).map(&:to_i).include?(stage_id) : a['no_card'] == true
    end
  end

  # { nome:, key: (cor da Jornada), position:, cor:, funil: (o ambiente do CRM) } da coluna
  def stage(stage_id)
    stages[stage_id]
  end

  def config_json
    { ia_ligada: live_agents.any? }
  end

  private

  def load_stages
    @stages = Crm::Stage.joins(:pipeline).where(crm_pipelines: { account_id: account.id })
                        .pluck('crm_stages.id', 'crm_stages.name', 'crm_stages.position', 'crm_stages.color', 'crm_pipelines.name')
                        .to_h do |id, name, position, color, pipeline|
      [id, { nome: name, key: Crm::TeamResponse::ConversationMap.key_for(name), position: position, cor: color, funil: pipeline }]
    end
    @quote_stage_ids = @stages.select { |_id, s| s[:key] == QUOTE_KEY }.keys
  end

  def partner_contact_ids
    return Set.new unless Crm::PartnerGuard.respond_to?(:excluded_contact_ids)

    Crm::PartnerGuard.excluded_contact_ids(account).to_set
  rescue StandardError
    Set.new
  end
end
