require 'rails_helper'

# LIFE 28/11: o Radar de Oportunidades precisa ver o ENVIO DA CONTA. A conta de
# luz chega quase sempre como foto sem legenda (ou PDF), e a conversa que a IA
# lia só tinha mensagens com texto: a foto sumia e o "mandou a conta" nunca
# virava oportunidade.
RSpec.describe Crm::OpportunityRadarService do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account, name: 'Carlos Teste') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:service) { described_class.new(account: account) }

  before { conversation.update!(waiting_since: 20.minutes.ago, status: :open) }

  def transcript
    service.send(:build_transcript, conversation, 'Solicitação da Conta')
  end

  it 'foto da conta sem legenda e áudio entram na conversa que a IA lê', :aggregate_failures do
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                     content: 'Me manda uma foto da sua conta de luz?')
    foto = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, content: nil)
    anexo = foto.attachments.create!(account_id: account.id, file_type: :image,
                                     file: Rack::Test::UploadedFile.new(Rails.root.join('spec/assets/sample.png'), 'image/png'))
    anexo.update!(meta: { 'cevico_media' => { 'status' => 'done', 'tipo' => 'documento', 'descricao' => 'conta de luz da CPFL',
                                              'texto' => 'Consumo 450 kWh · Total R$ 412,30' } })
    audio = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, content: nil)
    som = audio.attachments.create!(account_id: account.id, file_type: :audio,
                                    file: Rack::Test::UploadedFile.new(Rails.root.join('spec/assets/sample.ogg'), 'audio/ogg'))
    som.update!(meta: { 'transcribed_text' => 'tá aí a conta, quero o orçamento', 'cevico_media' => { 'status' => 'done' } })

    text = transcript

    expect(text).to include('Etapa da jornada (coluna do CRM): Solicitação da Conta')
    expect(text).to include('Me manda uma foto da sua conta de luz?')
    expect(text).to include('conta de luz da CPFL')
    expect(text).to include('Total R$ 412,30')
    expect(text).to include('tá aí a conta, quero o orçamento')
  end

  it 'mensagem sem texto e sem anexo continua de fora' do
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, content: 'oi')
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, content: '')

    expect(transcript.lines.grep(%r{\A\[\d{2}/\d{2} }).size).to eq(1)
  end

  it 'nota interna não entra, mesmo com anexo' do
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, content: 'oi')
    nota = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                            private: true, content: nil)
    nota.attachments.create!(account_id: account.id, file_type: :image,
                             file: Rack::Test::UploadedFile.new(Rails.root.join('spec/assets/sample.png'), 'image/png'))

    expect(transcript).not_to include('imagem')
  end
end
