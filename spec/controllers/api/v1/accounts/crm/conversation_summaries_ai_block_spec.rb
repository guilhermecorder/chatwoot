require 'rails_helper'

# 🛑 item 428 (27/11): o terceiro botão — IA desligada DE VEZ para o paciente
RSpec.describe 'CRM conversation_summary — ai_block', type: :request do
  let(:account) { create(:account) }
  let(:agent_user) { create(:user, account: account, role: :agent, name: 'Vaneide') }
  let(:admin_user) { create(:user, account: account, role: :administrator, name: 'Guilherme') }
  let(:inbox) { create(:inbox, account: account) }
  let(:other_inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account) }
  let!(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let!(:other_conversation) { create(:conversation, account: account, inbox: other_inbox, contact: contact) }
  let(:base) { "/api/v1/accounts/#{account.id}/crm/conversation_summary" }

  before do
    stub_const('Crm::ResponderAgentJob::LIVE_ENABLED', true)
    CrmSetting.create!(account: account, ai_config: {
                         'agents' => { 'atendente_agendamento' => { 'enabled' => true, 'mode' => 'live', 'inbox_ids' => [inbox.id] } }
                       })
  end

  def block!(user, **extra)
    post "#{base}/ai_block", params: { conversation_id: conversation.display_id, blocked: true, **extra },
                             headers: user.create_new_auth_token, as: :json
  end

  def unblock!(user)
    post "#{base}/ai_block", params: { conversation_id: conversation.display_id, blocked: false },
                             headers: user.create_new_auth_token, as: :json
  end

  it 'atendente desliga de vez: grava no PACIENTE quem/quando/motivo e deixa nota em todas as conversas abertas', :aggregate_failures do
    block!(agent_user, reason: 'pediu', obs: 'pediu por telefone')
    expect(response).to have_http_status(:success)
    blk = response.parsed_body.dig('responder', 'block')
    expect(blk).to include('blocked' => true, 'by' => 'Vaneide', 'reason' => 'pediu', 'obs' => 'pediu por telefone', 'can_unblock' => false)
    expect(blk['reason_text']).to include('pediu')

    st = contact.reload.additional_attributes['cevico_ia_desligada']
    expect(st).to include('by' => 'Vaneide', 'by_id' => agent_user.id, 'reason' => 'pediu')
    expect(Time.zone.parse(st['at'])).to be_within(1.minute).of(Time.current)
    expect(contact.additional_attributes['cevico_ia_desligada_hist'].last).to include('acao' => 'desligou', 'by' => 'Vaneide')

    [conversation, other_conversation].each do |conv|
      expect(conv.messages.where(message_type: :activity, private: true).last.content).to include('IA DESLIGADA DE VEZ').and include('Vaneide')
    end
    expect(Crm::AiBlock.blocked?(contact)).to be(true)
    expect(Crm::AiBlock.blocked_contact_ids(account)).to eq([contact.id])
  end

  it 'atendente NÃO tira o bloqueio; administrador tira e fica no histórico', :aggregate_failures do
    block!(agent_user)
    unblock!(agent_user)
    expect(response).to have_http_status(:forbidden)
    expect(Crm::AiBlock.blocked?(contact.reload)).to be(true)

    unblock!(admin_user)
    expect(response).to have_http_status(:success)
    expect(response.parsed_body.dig('responder', 'block')).to include('blocked' => false, 'can_unblock' => true)
    expect(Crm::AiBlock.blocked?(contact.reload)).to be(false)
    expect(contact.additional_attributes['cevico_ia_desligada_hist'].map { |h| h['acao'] }).to eq(%w[desligou religou])
    expect(conversation.messages.where(message_type: :activity).last.content).to include('IA LIGADA DE NOVO').and include('Guilherme')
  end

  # 🔓 item 444: o admin libera uma atendente em Acessos ("Religar a IA desligada de vez")
  it 'atendente com a liberação "Religar a IA desligada de vez" tira o bloqueio', :aggregate_failures do
    block!(agent_user)
    CrmSetting.find_by(account: account).update!(agent_permissions: { 'tree' => { agent_user.id.to_s => { 'conversas.religar_ia' => 'edit' } } })
    unblock!(agent_user)
    expect(response).to have_http_status(:success)
    expect(response.parsed_body.dig('responder', 'block')).to include('blocked' => false, 'can_unblock' => true)
    expect(Crm::AiBlock.blocked?(contact.reload)).to be(false)
  end

  it 'com a IA desligada de vez a chavinha da conversa não religa' do
    block!(agent_user)
    post "#{base}/toggle_responder", params: { conversation_id: conversation.display_id, paused: false },
                                     headers: admin_user.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to include('desligada de vez')
  end

  it 'o estado vem no GET /responder, mesmo em caixa sem atendente de IA', :aggregate_failures do
    block!(agent_user)
    get "#{base}/responder", params: { conversation_id: other_conversation.display_id }, headers: agent_user.create_new_auth_token, as: :json
    rs = response.parsed_body['responder']
    expect(rs['available']).to be(false)
    expect(rs['block']).to include('blocked' => true, 'by' => 'Vaneide')
    expect(rs['block']['history'].first).to include('acao' => 'desligou')
  end

  it 'motivo desconhecido vira "outro" e desligar duas vezes não duplica o histórico' do
    block!(agent_user, reason: 'xyz')
    block!(admin_user, reason: 'pediu')
    st = contact.reload.additional_attributes
    expect(st['cevico_ia_desligada']).to include('reason' => 'outro', 'by' => 'Vaneide')
    expect(st['cevico_ia_desligada_hist'].size).to eq(1)
  end
end
