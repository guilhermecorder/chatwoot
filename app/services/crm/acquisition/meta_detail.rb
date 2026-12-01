# 🧭 item 446 (01/12) — "Visão detalhada" da Meta: campanhas (com o OBJETIVO vindo
# da Graph API) e a análise de criativo de cada anúncio — CTR, gancho (3 s ÷
# impressões), retenção (ThruPlay ÷ 3 s), a curva 3 s → 25 → 50 → 75 → 100 % e,
# quando a Meta manda, a curva segundo a segundo (play_curve).
class Crm::Acquisition::MetaDetail < Crm::Acquisition::PaidDetail
  RETENTION_POINTS = %w[3s 25% 50% 75% 100%].freeze

  def call
    # as campanhas primeiro: é a busca do objetivo que diz se a Meta respondeu (aviso)
    { tem_anuncios: true, campanhas: campanhas, anuncios: anuncios, palavras: [], aviso: objectives_service.aviso }
  end

  private

  def channel
    'meta'
  end

  def objective_of(campaign_id)
    objectives[campaign_id.to_s]
  end

  def objectives
    @objectives ||= objectives_service.call(rows.pluck('id'))
  end

  def objectives_service
    @objectives_service ||= Crm::Acquisition::Objectives.new(@account)
  end

  def spend_by_campaign
    Crm::Acquisition::Spend.meta_by_campaign(@account, *FONTES.dates(@since, @until_at))
  end

  # clique no anúncio → a campanha do anúncio; página → o utm_campaign
  def campaign_id_for(result)
    return nil if result.nil?
    return ad_campaigns[result.ad_id.to_s].presence if result.ad_id.present?

    campaign_by_name(result.campaign)
  end

  def ad_campaigns
    @ad_campaigns ||= Crm::AdCreative.where(account_id: @account.id).pluck(:ad_id, :campaign_id).to_h
  end

  # ── anúncios ───────────────────────────────────────────────────────────
  def ad_rows
    @ad_rows ||= rows.flat_map { |campaign| Array(campaign['children']).flat_map { |set| Array(set['children']) } }
                     .sort_by { |row| -row['spend'].to_f }
  end

  def anuncios
    ids = ad_rows.pluck('id')
    creatives = Crm::AdCreative.where(account_id: @account.id, ad_id: ids).index_by(&:ad_id)
    insights = Crm::AdInsight.where(account_id: @account.id, ad_id: ids).between(*FONTES.dates(@since, @until_at))
                             .pluck(:ad_id, :metrics).group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
    ad_rows.map { |row| ad_json(row, creatives[row['id']], insights[row['id']] || []) }
  end

  def ad_json(row, creative, list)
    total = Crm::AdMetrics.sum(list)
    video = creative&.format == 'video' || total['plays_3s'].to_f.positive?
    Crm::Acquisition::RowJson.ad(row, creative: creative, video: video)
                             .merge(retencao: video ? retention(total) : nil, curva: video ? curve(list) : nil)
  end

  # % das impressões que chegou a cada marco
  def retention(total)
    return nil unless total['impressions'].to_f.positive?

    RETENTION_POINTS.zip(Crm::AdMetrics.retention_curve(total)).map { |point, share| { ponto: point, pct: FONTES.pct(share) } }
  end

  # % de quem ainda assiste em cada segundo (média dos dias, pesada pelas reproduções)
  def curve(list)
    days = list.select { |m| curve_day?(m) }
    return nil if days.empty?

    weight = days.sum { |m| m['plays'].to_f }
    Array.new(days.map { |m| m['play_curve'].size }.max) do |i|
      (days.sum { |m| m['play_curve'][i].to_f * m['plays'].to_f } / weight).round(1)
    end
  end

  def curve_day?(metrics)
    metrics['play_curve'].is_a?(Array) && metrics['play_curve'].any? && metrics['plays'].to_f.positive?
  end
end
