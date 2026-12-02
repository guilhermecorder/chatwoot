require 'rails_helper'

# 🧭 item 446 (01/12) — "Visão detalhada" do Meu Painel · Aquisição, uma fonte por vez:
# Meta (campanhas com objetivo + análise de criativo), Google (campanhas + palavras)
# e orgânicos (as origens detalhadas, sem R$). Meta/GA4 fora do ar não derrubam a tela.
RSpec.describe Crm::Acquisition::Detail do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:inbox) { create(:inbox, account: account, name: 'Caixa Google') }
  let!(:pipeline) do
    Crm::Pipeline.create!(account: account, name: 'CEVICO', position: 0).tap do |p|
      ['Novos Contatos', 'Agendamento de Consulta'].each_with_index { |name, i| p.stages.create!(name: name, color: '#000', position: i) }
    end
  end
  let(:now) { ActiveSupport::TimeZone['America/Sao_Paulo'].now }
  let(:since) { (now - 6.days).beginning_of_day }
  let(:until_at) { now.end_of_day }
  let(:graph) { instance_double(Crm::MetaGraph, configured?: true) }

  before do
    travel_to Time.current.in_time_zone('America/Sao_Paulo').change(hour: 12)
    Rails.cache.clear
    Current.reset
    CrmSetting.create!(account: account, agenda_config: {})
    allow(Crm::MetaGraph).to receive(:new).and_return(graph)
  end

  after { Current.reset }

  def person(name, arrived, attrs = {})
    create(:contact, account: account, name: name, created_at: arrived, additional_attributes: attrs).tap do |c|
      create(:conversation, account: account, inbox: inbox, contact: c, created_at: arrived)
    end
  end

  def book(contact, moment)
    stage = pipeline.stages.find_by(name: 'Agendamento de Consulta')
    card = Crm::Contact.new(contact: contact, pipeline: pipeline, stage: stage).tap { |c| c.save!(validate: false) }
    Crm::StageLog.create!(crm_contact_id: card.id, stage_id: stage.id, stage_name: stage.name, event_type: 'entered', entered_at: moment)
    Task.create!(account: account, creator: user, title: 'Consulta: Paciente', task_type: 'consulta', contact: contact, due_at: now + 2.days)
  end

  def detail(fonte)
    described_class.new(account: account, since: since, until_at: until_at, compare: Crm::PeriodComparison.new(since, until_at), fonte: fonte).call
  end

  describe 'Meta' do
    before do
      Crm::AdCreative.create!(account: account, ad_id: '111', ad_name: 'LDO-V05 G1', adset_id: 's1', adset_name: 'Conjunto', campaign_id: '120001',
                              campaign_name: 'CEV-TOP-V01', effective_status: 'ACTIVE', format: 'video', synced_at: Time.current)
      Crm::AdInsight.create!(account: account, ad_id: '111', date: now.to_date, metrics: {
                               'spend' => 100, 'impressions' => 1000, 'reach' => 800, 'link_clicks' => 20, 'plays_3s' => 300, 'thruplay' => 100,
                               'p25' => 200, 'p50' => 120, 'p75' => 80, 'p100' => 50, 'plays' => 400, 'play_curve' => [100, 80, 60]
                             })
      book(person('Ana', now, 'meta_ads' => { 'source_id' => '111', 'captured_at' => now.iso8601 }), now)
    end

    it 'traz a campanha com o objetivo e o anúncio com gancho e retenção', :aggregate_failures do
      allow(graph).to receive(:fetch_objects).and_return('120001' => { 'id' => '120001', 'objective' => 'OUTCOME_ENGAGEMENT' })
      payload = detail('meta_ads')
      campanha = payload[:campanhas].first
      anuncio = payload[:anuncios].first

      expect(payload).to include(fonte: 'meta_ads', tem_anuncios: true, aviso: nil)
      expect(campanha).to include(id: '120001', nome: 'CEV-TOP-V01', objetivo: 'Mensagens', investimento: 100.0, ctr: 2.0,
                                  leads: 1, agendaram: 1, custo_agendamento: 100.0, taxa_agendamento: 100.0)
      expect(campanha[:serie].last).to include(dia: now.to_date.iso8601, investimento: 100.0, leads: 1, agendaram: 1)
      expect(anuncio).to include(id: '111', campanha_id: '120001', formato: 'video', gancho: 30.0, retencao_media: 33.33, curva: [100.0, 80.0, 60.0])
      expect(anuncio[:retencao].first(2)).to eq([{ ponto: '3s', pct: 30.0 }, { ponto: '25%', pct: 20.0 }])
    end

    it 'com a Meta fora do ar, devolve o banco e um aviso', :aggregate_failures do
      allow(graph).to receive(:fetch_objects).and_return({})
      payload = detail('meta_ads')

      expect(payload[:aviso]).to eq('Meta fora do ar agora')
      expect(payload[:campanhas].first).to include(objetivo: nil, investimento: 100.0)
    end
  end

  it 'Google: campanhas do dia a dia e as palavras com os leads de cada termo', :aggregate_failures do
    Crm::CampaignDay.create!(account: account, channel: 'google', campaign_id: '555', campaign_name: 'Lasik SP', date: now.to_date - 1,
                             spend: 40, clicks: 10, impressions: 200)
    person('Bia', now - 1.day, 'page_ads' => { 'source' => 'google_ads', 'campaign' => 'Lasik SP', 'utm_term' => 'lasik preço',
                                               'captured_at' => (now - 1.day).iso8601 })
    keywords = instance_double(Crm::GoogleKeywordsService,
                               call: { configured: true, keywords: { rows: [{ term: 'lasik preço', clicks: 30, cost: 90.0 }] } })
    allow(Crm::GoogleKeywordsService).to receive(:new).and_return(keywords)
    payload = detail('google_ads')
    campanha = payload[:campanhas].first

    expect(payload).to include(tem_anuncios: false, anuncios: [], aviso: nil)
    expect(campanha).to include(id: '555', investimento: 40.0, leads: 1, alcance: nil, conversas: nil)
    expect(campanha[:serie].sum { |p| p[:leads] }).to eq(1)
    expect(payload[:palavras]).to eq([{ termo: 'lasik preço', cliques: 30, custo: 90.0, leads: 1 }])
  end

  it 'orgânico: as origens detalhadas, sem R$', :aggregate_failures do
    person('Caio', now - 2.days, 'page_ads' => { 'source' => 'social', 'captured_at' => (now - 2.days).iso8601 })
    person('Edu', now - 1.day)
    payload = detail('instagram_organico')

    expect(payload[:campanhas].size).to eq(1)
    expect(payload[:campanhas].first).to include(nome: 'Redes sociais', leads: 1, investimento: nil, cpl: nil, roas: nil)
    expect(payload[:campanhas].first[:serie].sum { |p| p[:leads] }).to eq(1)
  end

  # 🧭 item 451: na "Sem origem", as origens detalhadas são os MOTIVOS
  it 'Sem origem: agrupa pelo motivo', :aggregate_failures do
    person('Edu', now - 1.day) # conversa sem mensagem nenhuma
    payload = detail('outros')

    expect(payload[:campanhas].map { |c| [c[:nome], c[:leads]] }).to eq([['Escreveu sem nenhuma pista', 1]])
  end
end
