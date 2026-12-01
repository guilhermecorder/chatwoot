require 'rails_helper'

# 🧭 18/11/2026 (LIFE): botões "Etapa da venda" na conversa e na Central do cliente.
RSpec.describe 'Etapa da venda do cliente', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent, name: 'Fernando') }
  let(:contact) { create(:contact, account: account, name: 'Marlene') }
  let(:base) { "/api/v1/accounts/#{account.id}/crm/patients/#{contact.id}" }

  before { Current.reset }

  it 'lê a etapa, marca e desfaz', :aggregate_failures do
    get "#{base}/sale_steps", headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:success)
    expect(response.parsed_body['current']).to eq('leads')

    post "#{base}/sale_step", params: { step: 'proposta' }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:success)
    expect(response.parsed_body['current']).to eq('proposta')
    expect(contact.reload.label_list).to include('proposta-de-fechamento')

    post "#{base}/sale_step", params: { step: 'proposta', undo: true }, headers: agent.create_new_auth_token, as: :json
    expect(response.parsed_body['current']).to eq('leads')
  end

  # 🎧 01/12: o atendente com acesso enxuto (Conversas, sem a Central do cliente) LÊ a etapa
  # na conversa do Conversas 2.0, mas não marca
  it 'quem só tem Conversas lê a etapa e não marca', :aggregate_failures do
    tree = { 'conversas' => 'edit', 'pacientes' => 'none', 'crm' => 'none' }
    CrmSetting.create!(account: account, agent_permissions: { 'tree' => { agent.id.to_s => tree } })

    get "#{base}/sale_steps", headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:success)

    post "#{base}/sale_step", params: { step: 'proposta' }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:forbidden)
  end

  it 'sem Conversas e sem Clientes, nem lê' do
    tree = { 'conversas' => 'none', 'pacientes' => 'none' }
    CrmSetting.create!(account: account, agent_permissions: { 'tree' => { agent.id.to_s => tree } })
    get "#{base}/sale_steps", headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:forbidden)
  end

  it 'recusa etapa que não é de marcar à mão' do
    post "#{base}/sale_step", params: { step: 'enviado' }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end
end
