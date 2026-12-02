require 'rails_helper'

# 🧭 item 446 (01/12) — "Visão geral" do Meu Painel · Aquisição: total + fontes,
# etapas, investimento (foto diária da Meta e do Google), custo por etapa, receita e ROAS.
# 🧭 item 451 (02/12): etapas em grupos que fecham, atividade à parte, taxas de
# conversão, evidências (como a fonte foi reconhecida) e motivos da "Sem origem".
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

    expect(payload[:etapas].pluck(:key)).to eq(%w[chegaram orcamento agendaram avaliacoes_av confirmaram_av compareceram_av
                                                  indicacao_tm fecharam_tm operaram_tm])
    expect(payload[:etapas].pluck(:grupo).uniq).to eq(%w[contato agenda cirurgia])
    expect(payload[:atividade].pluck(:key)).to eq(%w[operaram cirurgias_marcadas])
    expect(payload[:colunas].keys).to eq(%w[total google_ads meta_ads instagram_organico google_organico parceiros outros])
    expect(total).to include(investimento: 140.0, investimento_anterior: 50.0, receita: 9000.0, roas: 64.29)
    expect(total[:etapas]['chegaram']).to eq(valor: 2, anterior: 0)
    expect(meta).to include(investimento: 100.0, receita: 9000.0, roas: 90.0)
    expect(meta[:custo_por]).to include('chegaram' => 100.0, 'agendaram' => 100.0, 'compareceram_av' => nil, 'operaram' => nil)
    expect(meta[:custo_por].keys).to eq(described_class::COST_KEYS)
    expect(payload[:colunas]['outros']).to include(investimento: 0, roas: nil, custo_por: nil)
  end

  it 'traz as conversões, as evidências e os motivos da "Sem origem"', :aggregate_failures do
    payload = board
    total = payload[:colunas]['total']
    outros = payload[:colunas]['outros']

    expect(total[:taxas]).to include(agendamento_por_contato: 50.0, orcamento_por_contato: 0.0, agendamento_por_orcamento: nil,
                                     confirmacao: nil, cirurgia_por_fechamento: nil)
    expect(total[:taxas].keys).to eq(described_class::TAXAS.keys)
    expect(total[:atividade]).to eq('operaram' => { valor: 0, anterior: 0 }, 'cirurgias_marcadas' => { valor: 0, anterior: 0 })
    expect(total[:evidencias]['chegaram']).to eq('clique' => 1, 'mensagem' => 0, 'caixa' => 0, 'equipe' => 0) # a Ana
    expect(payload[:colunas]['meta_ads'][:evidencias]['agendaram']).to include('clique' => 1)
    # o Edu: conversa na Caixa Google sem mensagem → sem pista
    expect(outros[:motivos]['chegaram']).to eq([{ key: 'sem_pista', label: 'Escreveu sem nenhuma pista', valor: 1 }])
    expect(outros[:motivos]['agendaram']).to eq([])
    expect(payload[:colunas]['meta_ads'][:motivos]).to be_nil
  end

  it 'a linha do tempo tem um ponto por dia e soma o número de cima', :aggregate_failures do
    payload = board
    serie = payload[:colunas]['total'][:serie]

    expect(payload[:balde]).to eq('dia')
    expect(serie.size).to eq(7)
    expect(serie.sum { |p| p[:chegaram] }).to eq(2)
    expect(serie.sum { |p| p[:investimento] }).to eq(140.0)
    expect(serie.last).to include(dia: now.to_date.iso8601, investimento: 100.0, chegaram: 1, agendaram: 1, orcamento: 0,
                                  avaliacoes_av: 0, compareceram_av: 0, operaram: 0)
    expect(payload[:colunas]['google_ads'][:serie].sum { |p| p[:investimento] }).to eq(40.0)
  end
end
