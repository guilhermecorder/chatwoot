require 'rails_helper'

# 🧭 item 446 (01/12) — "Visão geral" do Meu Painel · Aquisição: total + 5 fontes,
# etapas, investimento (foto diária da Meta e do Google), custo por etapa, receita e ROAS.
RSpec.describe Crm::Acquisition::Board do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account, name: 'Caixa Google') }
  let!(:pipeline) do
    Crm::Pipeline.create!(account: account, name: 'CEVICO', position: 0).tap do |p|
      ['Novos Contatos', 'Agendamento de Consulta'].each_with_index { |name, i| p.stages.create!(name: name, color: '#000', position: i) }
    end
  end
  let(:now) { ActiveSupport::TimeZone['America/Sao_Paulo'].now }
  let(:since) { (now - 6.days).beginning_of_day }
  let(:until_at) { now.end_of_day }
  let(:ana) { person('Ana', now, 'meta_ads' => { 'source_id' => '111', 'captured_at' => now.iso8601 }) }

  before do
    travel_to Time.current.in_time_zone('America/Sao_Paulo').change(hour: 12)
    Rails.cache.clear
    Current.reset
    CrmSetting.create!(account: account, agenda_config: {})
    enter(ana, now)
    person('Edu', now - 2.days)
    today = now.to_date
    Crm::AdInsight.create!(account: account, ad_id: '111', date: today, metrics: { 'spend' => 100 })
    Crm::AdInsight.create!(account: account, ad_id: '111', date: today - 8, metrics: { 'spend' => 50 })
    Crm::CampaignDay.create!(account: account, channel: 'google', campaign_id: 'g1', campaign_name: 'Lasik', date: today - 1, spend: 40)
    patients = instance_double(Crm::AcquisitionPatients, revenue_keys: [ana.id], partner?: false)
    allow(patients).to receive(:revenue_of).with(ana.id).and_return(9000.0)
    allow(Crm::AcquisitionPatients).to receive(:new).and_return(patients)
  end

  after { Current.reset }

  def person(name, arrived, attrs = {})
    create(:contact, account: account, name: name, created_at: arrived, additional_attributes: attrs).tap do |c|
      create(:conversation, account: account, inbox: inbox, contact: c, created_at: arrived)
    end
  end

  def enter(contact, moment)
    stage = pipeline.stages.find_by(name: 'Agendamento de Consulta')
    card = Crm::Contact.new(contact: contact, pipeline: pipeline, stage: stage).tap { |c| c.save!(validate: false) }
    Crm::StageLog.create!(crm_contact_id: card.id, stage_id: stage.id, stage_name: stage.name, event_type: 'entered', entered_at: moment)
  end

  def board
    described_class.new(account: account, since: since, until_at: until_at, compare: Crm::PeriodComparison.new(since, until_at)).call
  end

  it 'monta as colunas com etapas, investimento, custo por etapa, receita e ROAS', :aggregate_failures do
    payload = board
    total = payload[:colunas]['total']
    meta = payload[:colunas]['meta_ads']

    expect(payload[:etapas].pluck(:key)).to eq(%w[chegaram orcamento agendaram confirmaram compareceram indicacoes fecharam operaram])
    expect(payload[:colunas].keys).to eq(%w[total google_ads meta_ads instagram_organico google_organico outros])
    expect(total).to include(investimento: 140.0, investimento_anterior: 50.0, receita: 9000.0, roas: 64.29)
    expect(total[:etapas]['chegaram']).to eq(valor: 2, anterior: 0)
    expect(meta).to include(investimento: 100.0, receita: 9000.0, roas: 90.0)
    expect(meta[:custo_por]).to include('chegaram' => 100.0, 'agendaram' => 100.0, 'compareceram' => nil)
    expect(payload[:colunas]['outros']).to include(investimento: 0, roas: nil, custo_por: nil)
  end

  it 'a linha do tempo tem um ponto por dia e soma o número de cima', :aggregate_failures do
    payload = board
    serie = payload[:colunas]['total'][:serie]

    expect(payload[:balde]).to eq('dia')
    expect(serie.size).to eq(7)
    expect(serie.sum { |p| p[:chegaram] }).to eq(2)
    expect(serie.sum { |p| p[:investimento] }).to eq(140.0)
    expect(serie.last).to include(dia: now.to_date.iso8601, investimento: 100.0, chegaram: 1, agendaram: 1)
    expect(payload[:colunas]['google_ads'][:serie].sum { |p| p[:investimento] }).to eq(40.0)
  end
end
