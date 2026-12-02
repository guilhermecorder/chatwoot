# 🧭 item 446 (01/12) — uma linha do Agente de Campanhas (Cevico::CampaignAgent::Row,
# já fechada pelo Reader) no formato da "Visão detalhada" do Meu Painel · Aquisição.
# Taxas em % (CTR 1.8 = 1,8 %); campo sem dado = nil (a tela mostra "—").
module Crm::Acquisition::RowJson
  module_function

  FONTES = Crm::Acquisition::Fontes

  def campaign(row, prev:, objective:, serie:)
    google = row['channel'] == 'google'
    platform(row).merge(
      id: row['id'], nome: row['name'], objetivo: objective, status: row['status'],
      alcance: google ? nil : row['reach'], conversas: google ? nil : row['conversations'], cpm: rates(row)['cpm'],
      anterior: prev && { investimento: prev['spend'], leads: prev['leads'], agendaram: prev['booked'] },
      serie: serie
    ).merge(crm(row))
  end

  def ad(row, creative:, video:)
    platform(row).merge(
      id: row['id'], nome: row['name'], campanha_id: row['campaign_id'], campanha: row['campaign_name'],
      formato: row['format'], miniatura: creative&.thumbnail_src || row['thumbnail'], status: row['status'],
      ctr_link: FONTES.pct(rates(row)['ctr']),
      gancho: video ? FONTES.pct(rates(row)['hook_rate']) : nil,
      retencao_media: video ? FONTES.pct(rates(row)['hold_rate']) : nil
    ).merge(crm(row))
  end

  # os números da plataforma (Meta/Google)
  def platform(row)
    { investimento: row['spend'], impressoes: row['impressions'], cliques: row['link_clicks'],
      ctr: FONTES.pct(rates(row)['ctr']), cpc: rates(row)['cpc'] }
  end

  # a jornada do CRM (leads → cirurgia) e o dinheiro que ela trouxe
  # 🧭 item 451 (02/12): + taxa_agendamento = "% de agendamento a cada 100 leads"
  def crm(row)
    spend = row['spend']
    { leads: row['leads'], cpl: rates(row)['cpl'],
      agendaram: row['booked'], custo_agendamento: rates(row)['cost_booked'], taxa_agendamento: booking_rate(row),
      compareceram: row['attended'], custo_comparecimento: FONTES.per(spend, row['attended']),
      fecharam: row['closed'], operaram: row['surgeries'], receita: row['revenue'], roas: rates(row)['roas'] }
  end

  def booking_rate(row)
    leads = row['leads'].to_f
    leads.positive? ? (row['booked'].to_f * 100 / leads).round(1) : nil
  end

  def rates(row)
    row['rates'] || {}
  end
end
