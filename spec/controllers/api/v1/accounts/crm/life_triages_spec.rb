require 'rails_helper'

# 🚦 01/12/2026 (LIFE): Conversas 2.0 — os três endereços da triagem e a trava de acesso (nó `conversas`).
RSpec.describe 'Conversas 2.0 da LIFE (triagem)', type: :request do
  let(:tz) { ActiveSupport::TimeZone['America/Sao_Paulo'] }
  let(:now) { tz.parse('2026-12-01 15:00') }
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Guilherme') }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account, name: 'Ana') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:base) { "/api/v1/accounts/#{account.id}/crm/life_triage" }

  before do
    travel_to now
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, sender: contact,
                     content: 'Quero um orçamento para uma conta de 500', created_at: now - 1.hour)
  end

  it 'devolve a lista com as filas, o mapa e as linhas de trabalho', :aggregate_failures do
    get base, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    body = response.parsed_body
    expect(body['modo']).to eq('lista')
    expect(body['filas'].pluck('key')).to eq(Crm::LifeTriage::FILA_KEYS)
    expect(body['etapas'].pluck('key')).to eq(Crm::LifeTriage::ETAPA_KEYS)
    expect(body['rows'].first).to include('name' => 'Ana', 'fila' => 'sem_atendimento', 'temperatura' => 'quente')
  end

  it 'devolve os números do período sem as linhas', :aggregate_failures do
    get base, params: { parte: 'numeros', preset: 'last7' }, headers: admin.create_new_auth_token

    expect(response).to have_http_status(:ok)
    body = response.parsed_body
    expect(body['modo']).to eq('numeros')
    expect(body['resumo']).to include('sem_atendimento' => 1, 'atendidas' => 0)
    expect(body).not_to have_key('rows')
  end

  it 'filtra uma fila e ignora filtro desconhecido', :aggregate_failures do
    get "#{base}/rows", params: { fila: 'sem_atendimento', etapa: 'inventada' }, headers: admin.create_new_auth_token

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['total']).to eq(1)
  end

  it 'marca visto e volta para aberto', :aggregate_failures do
    post "#{base}/mark", params: { conversation_id: conversation.display_id, status: 'visto' },
                         headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('status' => 'visto', 'visto_por' => 'Guilherme')

    post "#{base}/mark", params: { conversation_id: conversation.display_id, status: 'aberto' },
                         headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body).to include('status' => 'aberto')
  end

  it 'recusa situação desconhecida' do
    post "#{base}/mark", params: { conversation_id: conversation.display_id, status: 'apagar' },
                         headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'não entrega nada sem login' do
    get base
    expect(response).to have_http_status(:unauthorized)
  end
end
