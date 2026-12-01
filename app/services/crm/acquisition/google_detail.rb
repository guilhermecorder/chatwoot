# 🧭 item 446 (01/12) — "Visão detalhada" do Google: campanhas (foto diária do GA4 +
# jornada do CRM) e as PALAVRAS-CHAVE do período (GA4 ao vivo, Crm::GoogleKeywordsService)
# com os leads de cada termo (utm_term das páginas). Anúncio por anúncio só quando
# ligarmos a API do Google Ads. GA4 fora do ar não derruba a tela: palavras vazias + aviso.
class Crm::Acquisition::GoogleDetail < Crm::Acquisition::PaidDetail
  OFFLINE = 'Google fora do ar agora'.freeze

  def call
    { tem_anuncios: false, campanhas: campanhas, anuncios: [], palavras: palavras, aviso: @aviso }
  end

  private

  def channel
    'google'
  end

  def spend_by_campaign
    Crm::Acquisition::Spend.google_by_campaign(@account, *FONTES.dates(@since, @until_at))
  end

  # página → a campanha pelo utm_id/utm_campaign (id ou nome)
  def campaign_id_for(result)
    return nil if result.nil?

    campaign_by_name(result.campaign)
  end

  # ── palavras-chave ─────────────────────────────────────────────────────
  def palavras
    data = keywords_data
    return [] unless data[:configured]

    rows = data.dig(:keywords, :rows)
    if data[:error].present? || rows.nil?
      @aviso = OFFLINE
      return []
    end

    leads = leads_by_term
    rows.map { |row| { termo: row[:term], cliques: row[:clicks], custo: row[:cost], leads: leads[row[:term].to_s.downcase.strip].to_i } }
  end

  # o mesmo cache do Financeiro & CAC (10 min)
  def keywords_data
    from, to = FONTES.dates(@since, @until_at)
    Rails.cache.fetch("cevico:google_keywords:#{@account.id}:#{from}:#{to}", expires_in: 10.minutes) do
      Crm::GoogleKeywordsService.new(account: @account, since_date: from, until_date: to).call
    end
  rescue StandardError => e
    Rails.logger.warn "[CEVICO aquisição] palavras do Google: #{e.class}: #{e.message}"
    { configured: true, error: e.message }
  end

  # { termo => leads } das páginas com anúncio do Google no período
  def leads_by_term
    @account.contacts
            .where("additional_attributes -> 'page_ads' ->> 'source' = 'google_ads'")
            .where("(additional_attributes -> 'page_ads' ->> 'captured_at')::timestamptz BETWEEN ? AND ?", @since, @until_at)
            .pluck(Arel.sql("additional_attributes -> 'page_ads' ->> 'utm_term'"))
            .compact_blank.map { |term| term.downcase.strip }.tally
  end
end
