require 'rails_helper'

# 💙 item 438: GET crm/home/satisfaction — satisfação do pós-operatório no
# período escolhido na régua (pela data da resposta). Sem dinheiro: a equipe toda vê.
RSpec.describe 'CEVICO satisfação do pós-operatório no Meu Painel', type: :request do
  let(:account) { create(:account) }
  # let! = a pessoa nasce ANTES do 1º pedido (o 1º request pode recarregar as classes)
  let!(:agent) { create(:user, account: account, role: :agent) }
  let(:base) { "/api/v1/accounts/#{account.id}/crm/home/satisfaction" }

  before do
    Rails.cache.clear
    Current.reset
  end

  it 'devolve o período pedido, as faixas, o anterior e o geral para qualquer atendente', :aggregate_failures do
    create(:contact, account: account, additional_attributes: { 'nps' => { 'score' => 9, 'at' => '2026-11-10T12:00:00-03:00' } })
    create(:contact, account: account, additional_attributes: { 'nps' => { 'score' => 4, 'at' => '2026-11-12T12:00:00-03:00' } })
    create(:contact, account: account, additional_attributes: { 'nps' => { 'score' => 10, 'at' => '2026-10-20T12:00:00-03:00' } })

    get base, params: { preset: 'custom', from: '2026-11-01', to: '2026-11-30' }, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
    body = response.parsed_body
    expect(body.keys).to match_array(%w[periodo total media faixas satisfacao_pct anterior geral])
    expect(body['periodo']).to eq('de' => '2026-11-01T00:00:00-03:00', 'ate' => '2026-11-30T23:59:59-03:00')
    expect(body).to include('total' => 2, 'media' => 6.5, 'satisfacao_pct' => 50)
    expect(body['faixas'].map { |f| f['key'] }).to eq(%w[9-10 7-8 5-6 3-4 1-2])
    expect(body['faixas'].find { |f| f['key'] == '3-4' }).to include('label' => 'Insatisfeito', 'total' => 1, 'pct' => 50)
    expect(body['anterior']).to eq('total' => 1, 'satisfacao_pct' => 100)
    expect(body['geral']).to eq('total' => 3, 'satisfacao_pct' => 67)
  end

  it 'sem login não entra' do
    get base, params: { preset: 'month' }, as: :json
    expect(response).to have_http_status(:unauthorized)
  end
end
