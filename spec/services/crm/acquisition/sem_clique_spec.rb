require 'rails_helper'

# 🧭 item 454 (02/12) — quem veio da Meta ou do Google SEM clique gravado: contatos
# novos do período, sem clique pago, que a regra nova de origem põe num canal pago
# (mensagem pronta · número dos anúncios · equipe). Vira a linha "(sem clique gravado)"
# do Agente de Campanhas e o cartão `sem_clique` da Central de Criativos.
RSpec.describe Crm::Acquisition::SemClique do
  let(:account) { create(:account) }
  let(:now) { ActiveSupport::TimeZone['America/Sao_Paulo'].now }
  let(:since_date) { now.to_date - 6 }
  let(:until_date) { now.to_date }
  let(:google) { create(:inbox, account: account, name: 'GOOGLE') }
  let(:instagram) { create(:inbox, account: account, name: 'INSTAGRAM') }
  let(:google_pronta) { 'Olá! Gostaria de solicitar informações sobre a cirurgia refrativa.' }
  let(:service) { described_class.new(account, since_date: since_date, until_date: until_date) }
  let(:people) { {} }

  before do
    travel_to Time.current.in_time_zone('America/Sao_Paulo').change(hour: 12)
    Current.reset
    Rails.cache.clear
    # sem clique: Google pela mensagem pronta e pelo número; Meta pelo número e pela equipe
    people[:bia] = talk(person, google, :incoming, google_pronta)
    people[:caio] = talk(person, google, :incoming, 'oi, quanto custa?')
    people[:duda] = talk(person({ 'canal_origem' => { 'key' => 'meta_anuncio' } }), google, :outgoing, 'Olá! Sua consulta está chegando')
    people[:edu] = talk(person, instagram, :incoming, 'oi')
    # fora: clique gravado (Meta e página do Google) e contato antigo
    people[:ana] = talk(person({ 'meta_ads' => { 'source_id' => '111' } }), google, :incoming, google_pronta)
    people[:fabi] = talk(person({ 'page_ads' => { 'source' => 'google_ads' } }), google, :incoming, 'oi')
    people[:gil] = talk(person({}, created_at: now - 40.days), google, :incoming, google_pronta)
  end

  after { Current.reset }

  def person(attrs = {}, created_at: now - 2.days)
    create(:contact, account: account, name: 'Paciente', created_at: created_at, additional_attributes: attrs)
  end

  # a 1ª conversa (com uma mensagem) de cada um; devolve o contato
  def talk(contact, inbox, type, content)
    at = contact.created_at + 1.minute
    conv = create(:conversation, account: account, inbox: inbox, contact: contact, created_at: at)
    sender = type == :incoming ? contact : create(:user, account: account)
    create(:message, account: account, inbox: inbox, conversation: conv, message_type: type, content: content, sender: sender,
                     created_at: at + 1.minute)
    contact
  end

  it 'separa por canal quem veio sem clique, com a forma de reconhecimento', :aggregate_failures do
    expect(service.contact_ids('google')).to contain_exactly(people[:bia].id, people[:caio].id)
    expect(service.evidencias('google')).to eq('mensagem' => 1, 'caixa' => 1, 'equipe' => 0)
    expect(service.contact_ids('meta')).to contain_exactly(people[:duda].id, people[:edu].id)
    expect(service.evidencias('meta')).to eq('mensagem' => 0, 'caixa' => 1, 'equipe' => 1)
  end

  it 'canal sem ninguém devolve lista vazia e zeros', :aggregate_failures do
    empty = described_class.new(account, since_date: now.to_date - 100, until_date: now.to_date - 90)

    expect(empty.contact_ids('google')).to eq([])
    expect(empty.evidencias('meta')).to eq('mensagem' => 0, 'caixa' => 0, 'equipe' => 0)
  end

  it 'Agente de Campanhas: a linha "(sem clique gravado)" do canal, sem gasto, dentro dos totais', :aggregate_failures do
    result = Cevico::CampaignAgent::Reader.new(account: account, since_date: since_date, until_date: until_date, channels: %w[google]).call
    row = result[:campaigns].find { |c| c['id'] == 'google-team' }

    expect(row).to include('team' => true, 'name' => '(sem clique gravado)', 'channel' => 'google', 'leads' => 2, 'spend' => 0.0,
                           'status' => nil, 'children' => [], 'evidencias' => { 'mensagem' => 1, 'caixa' => 1, 'equipe' => 0 })
    expect(row['note']).to eq('pessoas que vieram deste canal sem clique gravado: 1 pela mensagem pronta do anúncio, ' \
                              '1 por escrever primeiro no número dos anúncios')
    expect(result[:totals]['google']['leads']).to eq(2)
  end

  it 'Central de Criativos: o cartão sem_clique só da Meta (nil quando não há ninguém)', :aggregate_failures do
    criativos = Crm::CreativeAnalyticsService.new(account: account, since_date: since_date, until_date: until_date)
    vazio = Crm::CreativeAnalyticsService.new(account: account, since_date: now.to_date - 100, until_date: now.to_date - 90)

    expect(criativos.sem_clique).to include(leads: 2, booked: 0, attended: 0, closed: 0, surgeries: 0, revenue: 0,
                                            evidencias: { mensagem: 0, caixa: 1, equipe: 1 })
    expect(vazio.sem_clique).to be_nil
  end
end
