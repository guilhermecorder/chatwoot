# 🧭 item 446 (01/12) — o OBJETIVO de cada campanha da Meta (venda, lead, alcance…).
# Não fica guardado no banco: vem da Graph API (Crm::MetaGraph, campo `objective`)
# e fica no cache por 24 h. A Meta fora do ar NUNCA derruba a tela: devolve o que
# tem no cache e um aviso.
class Crm::Acquisition::Objectives
  LABELS = {
    'OUTCOME_ENGAGEMENT' => 'Mensagens', 'MESSAGES' => 'Mensagens', 'OUTCOME_LEADS' => 'Leads', 'LEAD_GENERATION' => 'Leads',
    'OUTCOME_SALES' => 'Vendas', 'CONVERSIONS' => 'Vendas', 'OUTCOME_AWARENESS' => 'Alcance', 'REACH' => 'Alcance',
    'BRAND_AWARENESS' => 'Alcance', 'OUTCOME_TRAFFIC' => 'Tráfego', 'LINK_CLICKS' => 'Tráfego',
    'OUTCOME_APP_PROMOTION' => 'Aplicativo', 'VIDEO_VIEWS' => 'Visualizações'
  }.freeze
  OFFLINE = 'Meta fora do ar agora'.freeze
  TTL = 24.hours
  # campanha que a Meta não devolveu (apagada): tenta de novo em 1 h
  MISSING_TTL = 1.hour

  attr_reader :aviso

  def initialize(account)
    @account = account
    @aviso = nil
  end

  # { campaign_id => "Mensagens" | nil }
  def call(campaign_ids)
    ids = Array(campaign_ids).map(&:to_s).grep(/\A\d+\z/).uniq
    return {} if ids.empty?

    raw = cached(ids)
    missing = ids - raw.keys
    raw.merge!(fetch(missing)) if missing.any?
    raw.transform_values { |value| self.class.label(value) }
  end

  def self.label(value)
    return nil if value.blank?

    LABELS[value.to_s.upcase] || value.to_s
  end

  private

  def cache_key(id)
    ['cevico:campaign_objective', @account.id, id].join(':')
  end

  def cached(ids)
    found = Rails.cache.read_multi(*ids.map { |id| cache_key(id) })
    ids.each_with_object({}) { |id, acc| acc[id] = found[cache_key(id)] if found.key?(cache_key(id)) }
  end

  def fetch(ids)
    graph = Crm::MetaGraph.new(account: @account)
    return {} unless graph.configured?

    objects = graph.fetch_objects(ids, 'objective')
    # nada voltou de nada: a Meta não respondeu (não guarda, para tentar na próxima)
    return offline! if objects.empty?

    ids.to_h do |id|
      value = objects.dig(id, 'objective').to_s
      Rails.cache.write(cache_key(id), value, expires_in: value.present? ? TTL : MISSING_TTL)
      [id, value]
    end
  rescue StandardError => e
    Rails.logger.warn "[CEVICO aquisição] objetivo das campanhas: #{e.class}: #{e.message}"
    offline!
  end

  def offline!
    @aviso = OFFLINE
    {}
  end
end
