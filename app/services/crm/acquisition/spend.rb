# 🧭 item 446 (01/12) — INVESTIMENTO por dia, lido do banco (as fotos diárias):
#   Meta   = cevico_ad_insights.metrics->spend (por anúncio por dia)
#   Google = cevico_campaign_days.spend (canal google, por campanha por dia)
# Orgânicos e "Outros" não têm investimento (0).
module Crm::Acquisition::Spend
  module_function

  SPEND_SQL = "COALESCE((metrics->>'spend')::numeric, 0)".freeze

  # { Date => R$ } da fonte no intervalo de datas
  def daily(account, fonte, from, to)
    case fonte.to_s
    when 'meta_ads'
      Crm::AdInsight.where(account_id: account.id).between(from, to).group(:date).sum(Arel.sql(SPEND_SQL)).transform_values(&:to_f)
    when 'google_ads'
      Crm::CampaignDay.google.where(account_id: account.id).between(from, to).group(:date).sum(:spend).transform_values(&:to_f)
    else {}
    end
  end

  # { campaign_id => { Date => R$ } } da Meta (anúncio → campanha pelo espelho dos criativos)
  def meta_by_campaign(account, from, to)
    rows = Crm::AdInsight.where(account_id: account.id).between(from, to).pluck(:ad_id, :date, Arel.sql(SPEND_SQL))
    campaigns = Crm::AdCreative.where(account_id: account.id, ad_id: rows.map(&:first).uniq).pluck(:ad_id, :campaign_id).to_h
    rows.each_with_object(Hash.new { |h, k| h[k] = Hash.new(0.0) }) do |(ad_id, date, value), acc|
      acc[campaigns[ad_id].to_s][date] += value.to_f
    end
  end

  # { campaign_id => { Date => R$ } } do Google
  def google_by_campaign(account, from, to)
    Crm::CampaignDay.google.where(account_id: account.id).between(from, to).pluck(:campaign_id, :date, :spend)
                    .each_with_object(Hash.new { |h, k| h[k] = Hash.new(0.0) }) do |(id, date, value), acc|
      acc[id.to_s][date] += value.to_f
    end
  end
end
