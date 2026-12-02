require 'rails_helper'

# 🧭 item 446 (01/12): quem vê o quê no Meu Painel · Aquisição.
#   origin        administrador ou quem tem inicio.indicadores (painel completo)
#   board/detail  têm R$: administrador ou quem tem inicio.aquisicao
RSpec.describe 'CEVICO Meu Painel · Aquisição', type: :request do
  let(:account) { create(:account) }
  # let! = as pessoas nascem ANTES do 1º pedido (o 1º request pode recarregar as classes)
  let!(:admin) { create(:user, account: account, role: :administrator) }
  let!(:agent) { create(:user, account: account, role: :agent) }
  let(:base) { "/api/v1/accounts/#{account.id}/crm/acquisition" }
  let(:period) { { preset: 'custom', from: '2026-11-01', to: '2026-11-30' } }

  before do
    Rails.cache.clear
    Current.reset
    CrmSetting.find_or_create_by!(account: account)
  end

  def grant!(nodes)
    settings = CrmSetting.find_or_create_by!(account: account)
    settings.update!(agent_permissions: { 'tree' => { agent.id.to_s => nodes } })
  end

  it 'atendente sem marcação não vê nenhuma das três', :aggregate_failures do
    %w[origin board detail].each do |action|
      get "#{base}/#{action}", params: period.merge(fonte: 'meta_ads'), headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:forbidden), action
    end
  end

  it 'administrador vê a origem, a visão geral e o detalhe', :aggregate_failures do
    get "#{base}/origin", params: period, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:success)
    expect(response.parsed_body['etapas'].keys).to include('chegaram', 'faltaram', 'confirmaram_av')

    get "#{base}/board", params: period, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['colunas'].keys).to eq(%w[total google_ads meta_ads instagram_organico google_organico parceiros outros])

    get "#{base}/detail", params: period.merge(fonte: 'outros'), headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body).to include('fonte' => 'outros', 'tem_anuncios' => false)

    get "#{base}/detail", params: period.merge(fonte: 'tiktok'), headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'quem tem o painel completo vê a origem, mas não o R$', :aggregate_failures do
    grant!('inicio.indicadores' => 'view')

    get "#{base}/origin", params: period, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:success)

    get "#{base}/board", params: period, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:forbidden)
  end

  it 'sem login não entra' do
    get "#{base}/origin", params: period, as: :json
    expect(response).to have_http_status(:unauthorized)
  end
end
