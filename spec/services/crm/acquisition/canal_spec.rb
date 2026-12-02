require 'rails_helper'

# 🧭 item 454 (02/12) — a regra nova de origem (Rastro, item 451) nos 3 canais do
# Financeiro & CAC: clique igual a antes; sem clique de anúncio → campanha "(sem clique
# gravado)"; equipe → "(informado pela equipe)"; o resto → orgânico com o detalhe.
RSpec.describe Crm::Acquisition::Canal do
  let(:account) { create(:account) }
  let(:now) { ActiveSupport::TimeZone['America/Sao_Paulo'].now }
  let(:google) { create(:inbox, account: account, name: 'GOOGLE') }
  let(:organico) { create(:inbox, account: account, name: 'ORGÂNICO - BIO INSTA') }
  let(:balcao) { create(:inbox, account: account, name: 'cevico.sp') }
  let(:google_pronta) { 'Olá! Gostaria de solicitar informações sobre a cirurgia refrativa.' }

  before do
    travel_to Time.current.in_time_zone('America/Sao_Paulo').change(hour: 12)
    Current.reset
  end

  after { Current.reset }

  def person(attrs = {})
    create(:contact, account: account, name: 'Paciente', created_at: now - 2.days, additional_attributes: attrs)
  end

  def talk(contact, inbox, type, content, at: now - 1.day)
    create(:conversation, account: account, inbox: inbox, contact: contact, created_at: at).tap do |conv|
      sender = type == :incoming ? contact : create(:user, account: account)
      create(:message, account: account, inbox: inbox, conversation: conv, message_type: type, content: content, sender: sender,
                       created_at: at + 1.minute)
    end
  end

  def canal(contact)
    described_class.new(account).for_contacts([contact.id])[contact.id].to_h
  end

  it 'com clique, tudo igual ao Crm::AcquisitionChannel (mais a fonte e a evidência)' do
    ana = person('meta_ads' => { 'source_id' => '111', 'captured_at' => now.iso8601 })
    Crm::AdCreative.create!(account: account, ad_id: '111', campaign_id: 'c1', campaign_name: 'Catarata CTWA')
    talk(ana, google, :incoming, google_pronta)

    expect(canal(ana)).to include(channel: 'meta', detail: 'clique no anúncio → WhatsApp', campaign: 'Catarata CTWA', ad_id: '111',
                                  fonte: 'meta_ads', evidencia: 'clique', motivo: nil)
  end

  it 'mensagem pronta do anúncio do Google sem clique → Google, campanha "(sem clique gravado)"' do
    bia = person
    talk(bia, balcao, :incoming, google_pronta)

    expect(canal(bia)).to include(channel: 'google', campaign: '(sem clique gravado)', fonte: 'google_ads', evidencia: 'mensagem',
                                  detail: 'mensagem pronta do anúncio (sem clique gravado)')
  end

  it 'escreveu primeiro no número dos anúncios → canal pago, campanha "(sem clique gravado)"' do
    caio = person
    talk(caio, google, :incoming, 'oi, quanto custa?')

    expect(canal(caio)).to include(channel: 'google', campaign: described_class::NO_CLICK_CAMPAIGN, evidencia: 'caixa',
                                   detail: 'escreveu primeiro no número dos anúncios (sem clique gravado)')
  end

  it 'equipe marcou o anúncio → canal pago, campanha "(informado pela equipe)" e a chave da equipe' do
    duda = person('canal_origem' => { 'key' => 'meta_anuncio' })

    expect(canal(duda)).to include(channel: 'meta', campaign: '(informado pela equipe)', team_key: 'meta_anuncio', evidencia: 'equipe',
                                   detail: 'informado pela equipe: Instagram / Facebook · anúncio')
  end

  it 'orgânico reconhecido pela caixa ou pela equipe leva o rótulo da fonte e o como', :aggregate_failures do
    edu = person
    talk(edu, organico, :incoming, 'oi')
    fabi = person('canal_origem' => { 'key' => 'google_busca' })

    expect(canal(edu)).to include(channel: 'organico', campaign: nil, fonte: 'instagram_organico', evidencia: 'caixa',
                                  detail: 'Instagram orgânico (escreveu primeiro no número do perfil)')
    expect(canal(fabi)).to include(channel: 'organico', campaign: nil, fonte: 'google_organico', evidencia: 'equipe',
                                   detail: 'Google orgânico (informado pela equipe)')
  end

  it 'parceiros e Sem origem (com o motivo) ficam no orgânico', :aggregate_failures do
    gil = person('canal_origem' => { 'key' => 'indicacao' })
    hugo = person
    talk(hugo, google, :outgoing, 'Olá! Sua consulta está chegando')

    expect(canal(gil)).to include(channel: 'organico', detail: 'Parceiros e indicação', fonte: 'parceiros', evidencia: 'equipe')
    expect(canal(hugo)).to include(channel: 'organico', campaign: nil, fonte: 'outros', evidencia: nil, motivo: 'clinica_abriu',
                                   detail: 'Sem origem: conversa aberta pela clínica')
  end

  it 'contato que não existe não entra' do
    ivo = person

    expect(described_class.new(account).for_contacts([ivo.id, -1]).keys).to eq([ivo.id])
  end
end
