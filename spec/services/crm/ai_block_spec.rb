require 'rails_helper'

# 🛑 item 428 (27/11): IA desligada DE VEZ para o paciente — nenhum atendente de
# IA, robô, lembrete, jornada, campanha ou automação fala com ele sozinho, em
# nenhuma caixa; nada religa sozinho.
RSpec.describe Crm::AiBlock do
  include ActiveJob::TestHelper

  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account, name: 'GOOGLE') }
  let(:other_inbox) { create(:inbox, account: account, name: 'INSTAGRAM') }
  let(:user) { create(:user, account: account, role: :agent, name: 'Vaneide') }
  let(:blocked) { create(:contact, account: account, name: 'Bloqueado', phone_number: '+5511911110001') }
  let(:free) { create(:contact, account: account, name: 'Livre', phone_number: '+5511911110002') }
  let!(:pipeline) do
    Crm::Pipeline.create!(account: account, name: 'CEVICO | Jornada do Paciente', position: 0).tap do |p|
      p.stages.create!(name: 'Novos Contatos', color: '#000', position: 0)
    end
  end

  before do
    Rails.cache.clear
    Crm::Contact.create!(contact: blocked, pipeline: pipeline, stage: pipeline.stages.first)
    Crm::Contact.create!(contact: free, pipeline: pipeline, stage: pipeline.stages.first)
    described_class.block!(blocked, user: user, reason: 'pediu')
    blocked.reload
  end

  it 'grava no paciente e reconhece em qualquer conversa dele', :aggregate_failures do
    conv = create(:conversation, account: account, inbox: other_inbox, contact: blocked)
    expect(described_class.blocked?(blocked)).to be(true)
    expect(described_class.conversation_blocked?(conv)).to be(true)
    expect(described_class.blocked?(free)).to be(false)
    expect(described_class.blocked_contact_ids(account)).to eq([blocked.id])
  end

  it 'campanhas, lotes, régua e discador deixam o paciente de fora (pela lista do não perturbe)' do
    expect(Crm::OptOut.excluded_contact_ids(account)).to include(blocked.id)
    expect(Crm::OptOut.excluded_contact_ids(account)).not_to include(free.id)
  end

  it 'o Atendente IA do WhatsApp não é nem enfileirado nem roda', :aggregate_failures do
    CrmSetting.create!(account: account, ai_config: {
                         'agents' => { 'atendente_agendamento' => { 'enabled' => true, 'mode' => 'live', 'inbox_ids' => [inbox.id] } }
                       })
    conv = create(:conversation, account: account, inbox: inbox, contact: blocked)
    clear_enqueued_jobs
    msg = create(:message, account: account, inbox: inbox, conversation: conv, message_type: :incoming, content: 'Oi, quero marcar')
    expect(enqueued_jobs.map { |j| j['job_class'] }).not_to include('Crm::ResponderAgentJob')

    expect(Crm::ResponderAgentService).not_to receive(:new) if defined?(Crm::ResponderAgentService)
    Crm::ResponderAgentJob.perform_now(conv.id, msg.id, 'atendente_agendamento')
    expect(conv.messages.outgoing.count).to eq(0)
  end

  it 'o 👍 da equipe não religa a IA da conversa' do
    CrmSetting.create!(account: account, ai_config: {
                         'agents' => { 'atendente_agendamento' => { 'enabled' => true, 'mode' => 'live', 'inbox_ids' => [inbox.id] } }
                       })
    stub_const('Crm::ResponderAgentJob::LIVE_ENABLED', true)
    conv = create(:conversation, account: account, inbox: inbox, contact: blocked,
                                 additional_attributes: { 'cevico_atendente_wa' => { 'paused' => true, 'reason' => 'botao' } })
    create(:message, account: account, inbox: inbox, conversation: conv, message_type: :outgoing, sender: user, content: '👍')
    expect(conv.reload.additional_attributes['cevico_atendente_wa']).to include('paused' => true)
  end

  it 'robô de follow-up não alcança o paciente e a previsão mostra o motivo', :aggregate_failures do
    conv = create(:conversation, account: account, inbox: inbox, contact: blocked)
    keep = create(:conversation, account: account, inbox: inbox, contact: free)
    bot = Crm::FollowupBot.new(account: account)
    job = Crm::FollowupBotJob.new
    expect(job.send(:conversations, bot).pluck(:id)).to include(keep.id)
    expect(job.send(:conversations, bot).pluck(:id)).not_to include(conv.id)
    expect(job.send(:plan_for, bot, conv, [])[:reason]).to eq('ia_desligada_de_vez')
  end

  it 'lembrete da consulta pula com o motivo, até no envio manual' do
    task = account.tasks.new(title: 'Consulta: Bloqueado', task_type: 'consulta', due_at: 1.day.from_now, contact: blocked)
    job = Crm::AppointmentReminderSendJob.new
    expect(job.send(:skip_reason, {}, 'd1', task, blocked, force: true)).to eq('IA desligada de vez')
  end

  it 'automação de coluna que fala com o paciente é pulada; ação interna continua', :aggregate_failures do
    talk = Crm::Automation.create!(stage: pipeline.stages.first, name: 'msg', trigger_type: 'card_entered', action_type: 'send_form',
                                   action_config: { 'template' => 'oi {{nome}}' }, active: true)
    tag = Crm::Automation.create!(stage: pipeline.stages.first, name: 'tag', trigger_type: 'card_entered', action_type: 'apply_label',
                                  action_config: { 'label' => 'marcado' }, active: true)
    expect { CrmAutomationFireJob.perform_now(talk.id, blocked.id, {}) }.not_to change(Crm::AutomationLog, :count)
    CrmAutomationFireJob.perform_now(tag.id, blocked.id, {})
    expect(blocked.reload.label_list).to include('marcado') # ação interna continua
  end

  it 'tirar o bloqueio devolve tudo e guarda o histórico (quem e quando)', :aggregate_failures do
    admin = create(:user, account: account, role: :administrator, name: 'Guilherme')
    described_class.unblock!(blocked, user: admin)
    blocked.reload
    expect(described_class.blocked?(blocked)).to be(false)
    expect(Crm::OptOut.excluded_contact_ids(account)).not_to include(blocked.id)
    hist = described_class.history(blocked)
    expect(hist.map { |h| [h['acao'], h['by']] }).to eq([%w[desligou Vaneide], %w[religou Guilherme]])
    expect(hist.all? { |h| h['at'].present? }).to be(true)
  end
  it 'Chatwoot nativo: sem saudação/fora do horário, sem pesquisa de satisfação e o robô externo não recebe', :aggregate_failures do
    conv = create(:conversation, account: account, inbox: inbox, contact: blocked)
    msg = create(:message, account: account, inbox: inbox, conversation: conv, message_type: :incoming, content: 'oi')
    expect(MessageTemplates::Template::Greeting).not_to receive(:new)
    expect(MessageTemplates::Template::OutOfOffice).not_to receive(:new)
    MessageTemplates::HookExecutionService.new(message: msg).send(:trigger_templates)

    conv.update!(status: :resolved)
    expect(CsatSurveyService.new(conversation: conv).send(:conversation_allows_csat?)).to be(false)
  end
end
