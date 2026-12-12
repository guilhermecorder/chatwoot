require 'rails_helper'

# 🩺 item 463 (11/12): paciente antigo não recebe valor nem agendamento da IA — a equipe assume
RSpec.describe Crm::ResponderAgentJob do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:contact) { create(:contact, account: account, name: 'Felipe Ferraz', phone_number: '+5511962626234') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:offer) do
    { mensagens: ['Boa! Posso te ajudar a marcar a consulta de avaliação, que já inclui os exames (R$ 150).',
                  'Tenho quarta 16/12 às 09:10 na Av. Paulista. Qual fica melhor pra você?'],
      etapa: 'oferta', agendar: false, agendamento: {}, pausar: false, chamar_humano: false, leitura: 'Quer avaliação.' }
  end
  let(:sent) { conversation.messages.where(message_type: :outgoing).pluck(:content) }
  let(:state) { conversation.reload.additional_attributes&.dig(described_class::STATE_KEY) }

  before do
    stub_const('Crm::ResponderAgentJob::LIVE_ENABLED', true)
    admin
    CrmSetting.create!(account: account, ai_config: { 'api_key' => 'sk-teste',
                                                      'agents' => { 'atendente_agendamento' => { 'enabled' => true, 'mode' => 'live',
                                                                                                 'inbox_ids' => [inbox.id], 'no_card' => true } } })
    allow_any_instance_of(described_class).to receive(:sleep) # rubocop:disable RSpec/AnyInstance
  end

  def run_with(result, text: 'Gostaria de fazer exame de avaliação')
    incoming = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, content: text)
    service = instance_double(Crm::ResponderAgentService, call: result, spent_usd: 0.0, script_version: 'v1')
    allow(Crm::ResponderAgentService).to receive(:new).and_return(service)
    described_class.perform_now(conversation.id, incoming.id, 'atendente_agendamento')
  end

  it 'lead sem histórico: a oferta com valor sai como a IA escreveu' do
    run_with(offer)
    expect(sent).to eq(offer[:mensagens])
  end

  it 'paciente com cirurgia no histórico: a oferta com R$ não sai, vai a frase fixa, abre tarefa e pausa', :aggregate_failures do
    account.tasks.create!(title: 'Cirurgia: Felipe', task_type: 'cirurgia', due_at: 1.year.ago, contact: contact, creator: admin,
                          procedure: 'FACO OD')
    run_with(offer)

    expect(sent).to eq([described_class::OLD_PATIENT_TEXT])
    expect(state).to include('paused' => true, 'reason' => 'chamou_humano')
    expect(account.tasks.where(task_type: Crm::HandoffTask::TASK_TYPE).first.title).to include('Paciente antigo')
  end

  it 'sem nada no sistema, mas o paciente CONTOU da cirurgia: o agendamento não acontece', :aggregate_failures do
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming,
                     content: 'Pois completou 1 ano de cirugia')
    expect_any_instance_of(described_class).not_to receive(:book!) # rubocop:disable RSpec/AnyInstance
    run_with(offer.merge(mensagens: ['Fechado, Felipe! Consulta marcada: quarta, 16/12 às 09:10.'], agendar: true,
                         agendamento: { dia: '2026-12-16', hora: '09:10', unidade: 'paulista' }),
             text: 'Pode ser dia 16 às 9:10')

    expect(sent).to eq([described_class::OLD_PATIENT_TEXT])
  end

  it 'paciente antigo perguntando o endereço (sem valor, sem agendar): a IA responde normalmente' do
    account.tasks.create!(title: 'Cirurgia: Felipe', task_type: 'cirurgia', due_at: 1.year.ago, contact: contact, creator: admin)
    reply = offer.merge(mensagens: ['Fica na Al. Casa Branca, 35, 9º andar.'])
    run_with(reply, text: 'qual o endereço?')
    expect(sent).to eq(reply[:mensagens])
  end
end
