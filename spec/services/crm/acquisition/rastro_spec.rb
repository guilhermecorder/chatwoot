require 'rails_helper'

# 🧭 item 451 (02/12) — o RASTRO de cada paciente no Painel Aquisição: a fonte, COMO
# foi reconhecida (clique · mensagem · caixa · equipe) e, na "Sem origem", o motivo.
# Ordem: clique → equipe parceiro/indicação → 1ª conversa (caixa de parceiro, mensagem
# pronta do anúncio, caixa onde o paciente começou; clínica abriu segue adiante) →
# demais chaves da equipe → Sem origem com motivo.
RSpec.describe Crm::Acquisition::Rastro do
  let(:account) { create(:account) }
  let(:now) { ActiveSupport::TimeZone['America/Sao_Paulo'].now }
  let(:google) { create(:inbox, account: account, name: 'GOOGLE') }
  let(:instagram) { create(:inbox, account: account, name: 'INSTAGRAM') }
  let(:confirmacao) { create(:inbox, account: account, name: 'INSTAGRAM 3 [CONFIRMAÇÃO DE CONSULTA]') }
  let(:balcao) { create(:inbox, account: account, name: 'cevico.sp') }
  let(:oftalmo) { create(:inbox, account: account, name: 'Oftalmofacil') }
  let(:google_pronta) { 'Olá! Gostaria de solicitar informações sobre a cirurgia refrativa.' }

  before do
    travel_to Time.current.in_time_zone('America/Sao_Paulo').change(hour: 12)
    Current.reset
  end

  after { Current.reset }

  def person(attrs = {})
    create(:contact, account: account, name: 'Paciente', created_at: now - 2.days, additional_attributes: attrs)
  end

  def talk(contact, inbox, *messages, at: now - 1.day)
    create(:conversation, account: account, inbox: inbox, contact: contact, created_at: at).tap do |conv|
      messages.each_with_index do |(type, content, extra), i|
        sender = type == :incoming ? contact : create(:user, account: account)
        create(:message, { account: account, inbox: inbox, conversation: conv, message_type: type, content: content, sender: sender,
                           created_at: at + (i + 1).minutes }.merge(extra || {}))
      end
    end
  end

  def trace(contact)
    ids = [contact.id]
    described_class.new(account).for_contacts(ids, Crm::AcquisitionChannel.new(account).for_contacts(ids))[contact.id].to_h
  end

  it 'o clique vence tudo (mesmo escrevendo a mensagem do Google)' do
    ana = person('meta_ads' => { 'source_id' => '111', 'captured_at' => now.iso8601 })
    talk(ana, google, [:incoming, google_pronta])

    expect(trace(ana)).to eq(fonte: 'meta_ads', evidencia: 'clique', motivo: nil)
  end

  it 'a mensagem pronta do anúncio do Google leva ao Google, em qualquer caixa' do
    bia = person
    talk(bia, instagram, [:incoming, google_pronta], [:outgoing, 'Olá, aqui é a CEVICO'])

    expect(trace(bia)).to eq(fonte: 'google_ads', evidencia: 'mensagem', motivo: nil)
  end

  it 'paciente que começou na caixa GOOGLE vai para o Google (página sem source conhecido não é clique)' do
    caio = person('page_ads' => { 'source' => 'direto', 'captured_at' => now.iso8601 })
    talk(caio, google, [:incoming, 'oi, quanto custa?'])

    expect(trace(caio)).to eq(fonte: 'google_ads', evidencia: 'caixa', motivo: nil)
  end

  it 'a 1ª mensagem ignora nota privada, atividade e template; anexo sem texto conta como mensagem do paciente' do
    duda = person
    talk(duda, instagram, [:outgoing, 'nota interna', { private: true }], [:activity, 'Conversa atribuída'], [:incoming, nil])

    expect(trace(duda)).to eq(fonte: 'meta_ads', evidencia: 'caixa', motivo: nil)
  end

  it 'a caixa de confirmação não diz de onde a pessoa veio' do
    edu = person
    talk(edu, confirmacao, [:incoming, 'SIM'])

    expect(trace(edu)).to eq(fonte: 'outros', evidencia: nil, motivo: 'sem_pista')
  end

  it 'a conversa do 🧪 Simulador fica fora: vale a 1ª conversa de verdade' do
    fabio = person
    talk(fabio, create(:inbox, account: account, name: Crm::AgentSimulator::INBOX_NAME), [:incoming, 'teste'], at: now - 10.days)
    talk(fabio, google, [:incoming, 'oi'])

    expect(trace(fabio)).to include(fonte: 'google_ads', evidencia: 'caixa')
  end

  it 'clínica abriu a conversa: Sem origem com o motivo, mesmo com o carimbo do balcão' do
    gil = person('canal_origem' => { 'key' => 'balcao' })
    talk(gil, google, [:outgoing, 'Olá! Sua consulta está chegando'], [:incoming, 'oi'])

    expect(trace(gil)).to eq(fonte: 'outros', evidencia: nil, motivo: 'clinica_abriu')
  end

  it 'clínica abriu, mas a equipe marcou "Google · anúncio": vale a equipe' do
    hugo = person('canal_origem' => { 'key' => 'google_anuncio' })
    talk(hugo, balcao, [:outgoing, 'Olá!'])

    expect(trace(hugo)).to eq(fonte: 'google_ads', evidencia: 'equipe', motivo: nil)
  end

  it 'equipe marcou parceiro ou indicação → Parceiros e indicação (antes da conversa)', :aggregate_failures do
    iara = person('canal_origem' => { 'key' => 'indicacao' })
    talk(iara, google, [:incoming, google_pronta])
    joao = person('canal_origem' => { 'key' => 'parceiro' })

    expect(trace(iara)).to eq(fonte: 'parceiros', evidencia: 'equipe', motivo: nil)
    expect(trace(joao)).to eq(fonte: 'parceiros', evidencia: 'equipe', motivo: nil)
  end

  it 'caixa do OftalmoFácil → Parceiros, tanto faz quem começou' do
    kika = person
    talk(kika, oftalmo, [:outgoing, 'Confirmação da sua cirurgia'])

    expect(trace(kika)).to eq(fonte: 'parceiros', evidencia: 'caixa', motivo: nil)
  end

  it 'equipe marcou "Passou na clínica" e o paciente escreveu numa caixa sem fonte → Sem origem pelo balcão' do
    leo = person('canal_origem' => { 'key' => 'balcao' })
    talk(leo, balcao, [:incoming, 'bom dia'])

    expect(trace(leo)).to eq(fonte: 'outros', evidencia: nil, motivo: 'equipe_balcao')
  end

  it 'sem conversa nenhuma: cadastrado pela equipe', :aggregate_failures do
    mel = person
    nina = person('canal_origem' => { 'key' => 'ligacao' })

    expect(trace(mel)).to eq(fonte: 'outros', evidencia: nil, motivo: 'sem_conversa')
    expect(trace(nina)).to eq(fonte: 'outros', evidencia: nil, motivo: 'equipe_ligacao')
  end

  it 'o mapa da conta vence o nome da caixa' do
    account.update!(custom_attributes: { 'cevico_aquisicao_caixas' => { balcao.id.to_s => 'instagram_organico' } })
    otto = person
    talk(otto, balcao, [:incoming, 'oi'])

    expect(trace(otto)).to eq(fonte: 'instagram_organico', evidencia: 'caixa', motivo: nil)
  end

  it 'o nome das caixas da produção cai na fonte certa' do
    nomes = { 'GOOGLE' => 'google_ads', 'INSTAGRAM' => 'meta_ads', 'INSTAGRAM 2' => 'meta_ads',
              'INSTAGRAM 3 [CONFIRMAÇÃO DE CONSULTA]' => 'nenhuma', 'Antigo NPS | ORGÂNICO - BIO INSTA - TESTE GOOGLE' => 'instagram_organico',
              'SITE' => 'google_organico', 'cevico.sp' => 'nenhuma', 'Oftalmofacil' => 'parceiros', '🧪 Simulador de agentes' => 'ignorar' }

    expect(nomes.keys.index_with { |nome| Crm::Acquisition::Caixas.by_name(nome) }).to eq(nomes)
  end
end
