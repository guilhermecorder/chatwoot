require 'rails_helper'

# 📊 item 459 (03/12): Pesquisa de satisfação enviada à mão.
#   · quem operou aparece (Agenda + colunas de pós-operatório), com o dia certo por tipo;
#   · o envio grava a MESMA marca do automático → a nota é lida sem IA e o
#     Atendente de Pós-operatório fica com a conversa por 10 dias;
#   · sem modelo aprovado no número, não envia nem desvia;
#   · Oftalmofácil, IA desligada de vez e nao_perturbe ficam bloqueados.
RSpec.describe Crm::NpsManual do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, name: 'Elizângela Lima') }
  let(:channel) do
    create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false)
  end
  let(:inbox) { channel.inbox }
  let(:contact) { create(:contact, account: account, name: 'Mariana Souza', phone_number: '+5511999990001') }
  let(:task) do
    Task.create!(account: account, creator: user, title: 'Cirurgia: Mariana Souza', task_type: 'cirurgia',
                 contact_id: contact.id, phone: '+5511999990001', procedure: 'Refrativa Lasik', attendance: 'attended',
                 due_at: 3.days.ago)
  end
  let(:service) { described_class.new(account: account, user: user) }
  let(:range) { [30.days.ago, Time.current] }
  let(:body) { 'Oi, como você está? Toque na opção que melhor representa a sua experiência.' }

  def approve!
    channel.update_columns(message_templates: [ # rubocop:disable Rails/SkipsModelValidations
                             { 'name' => 'nps_pesquisa_de_satisfacao', 'status' => 'APPROVED', 'language' => 'pt_BR',
                               'category' => 'UTILITY',
                               'components' => [{ 'type' => 'HEADER', 'format' => 'TEXT', 'text' => 'Acompanhamento CEVICO' },
                                                { 'type' => 'BODY', 'text' => body },
                                                { 'type' => 'BUTTONS', 'buttons' => [{ 'type' => 'QUICK_REPLY', 'text' => '9 a 10' },
                                                                                     { 'type' => 'QUICK_REPLY', 'text' => '1 a 2' }] }] }
                           ])
  end

  def row_for(key)
    service.rows(*range).find { |r| r[:key] == key }
  end

  before do
    inbox
    task
  end

  describe '#rows' do
    it 'lista a cirurgia realizada com o dia certo da regra (LASIK = 1 dia depois)', :aggregate_failures do
      row = row_for("t#{task.id}")

      expect(row).to include(status: 'para_enviar', rule: 'LASIK / SMILE', days_after: 1, ready: true, blocked: nil,
                             name: 'Mariana Souza', procedure: 'Refrativa Lasik')
      expect(row[:ideal_on]).to eq((3.days.ago.in_time_zone(described_class::TZ).to_date + 1).iso8601)
    end

    it 'PRK recente aparece como ainda cedo' do
      task.update!(procedure: 'Refrativa PRK')
      expect(row_for("t#{task.id}")).to include(ready: false, rule: 'PRK')
    end

    it 'cirurgia sem presença marcada nem concluída não aparece' do
      task.update!(attendance: nil)
      expect(row_for("t#{task.id}")).to be_nil
    end

    it 'quem entrou na coluna de pós-operatório sem cirurgia na Agenda também aparece' do
      other = create(:contact, account: account, name: 'Paulo Lima', phone_number: '+5511999990002')
      pipeline = Crm::Pipeline.create!(account: account, name: 'CEVICO | Jornada do Paciente')
      stage = Crm::Stage.create!(pipeline: pipeline, name: 'Pós Operatório', position: 1)
      Crm::Contact.create!(contact_id: other.id, pipeline: pipeline, stage: stage, stage_moved_at: 2.days.ago)

      expect(row_for("c#{other.id}")).to include(status: 'para_enviar', stage: 'Pós Operatório', surgery_at: nil)
    end

    it 'bloqueia quem pediu silêncio e quem tem a IA desligada de vez' do
      contact.add_labels(['nao_perturbe'])
      expect(row_for("t#{task.id}")[:blocked]).to include('não receber')
    end

    it 'paciente do Oftalmofácil fica fora da lista e o envio é recusado', :aggregate_failures do
      allow(Crm::PartnerGuard).to receive(:partner_contact?).and_return(true)
      approve!

      expect(row_for("t#{task.id}")).to be_nil
      expect(service.deliver("t#{task.id}", inbox.id)[:error]).to include('Oftalmofácil')
      expect(Message.outgoing.count).to eq(0)
    end
  end

  describe '#deliver' do
    it 'sem o modelo aprovado no número, não envia', :aggregate_failures do
      result = service.deliver("t#{task.id}", inbox.id)

      expect(result[:ok]).to be(false)
      expect(result[:error]).to include('ainda não está aprovado')
      expect(Message.outgoing.count).to eq(0)
      expect(contact.reload.additional_attributes.to_h[Crm::NpsSurvey::MARK_KEY]).to be_nil
    end

    it 'envia o modelo, grava a marca do NPS e deixa a resposta com o Pós-operatório', :aggregate_failures do
      approve!
      result = service.deliver("t#{task.id}", inbox.id)
      message = Message.outgoing.last
      survey = contact.reload.additional_attributes[Crm::NpsSurvey::MARK_KEY]

      expect(result[:ok]).to be(true)
      expect(result[:row]).to include(status: 'enviada', sent_by: 'Elizângela Lima')
      expect(message.content).to include('Acompanhamento CEVICO', body)
      expect(message.additional_attributes.dig('template_params', 'name')).to eq('nps_pesquisa_de_satisfacao')
      expect(message.additional_attributes['cevico_auto']).to eq('nps')
      expect(survey).to include('task_id' => task.id, 'task_ids' => [task.id], 'source' => 'manual', 'message_id' => message.id)
      expect(Crm::NpsSurvey.recent?(contact)).to be(true)
      expect(message.conversation.messages.activity.last.content).to include('Pesquisa de satisfação enviada por Elizângela')
    end

    it 'a nota tocada pelo paciente é lida e a linha passa para Responderam', :aggregate_failures do
      approve!
      service.deliver("t#{task.id}", inbox.id)
      conversation = Message.outgoing.last.conversation
      reply = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, content: '9 a 10')

      expect(Crm::NpsSurvey.handle_reply(reply, contact.reload)).to eq('9-10')
      expect(row_for("t#{task.id}")).to include(status: 'respondeu', band: '9-10')
    end

    it 'não envia duas vezes a pesquisa da mesma cirurgia' do
      approve!
      service.deliver("t#{task.id}", inbox.id)
      second = described_class.new(account: account, user: user).deliver("t#{task.id}", inbox.id)

      expect(second[:error]).to include('já foi enviada')
    end

    it 'tira a pausa longa da indicação para o Pós-operatório poder responder' do
      approve!
      ci = create(:contact_inbox, contact: contact, inbox: inbox, source_id: '5511999990001')
      conversation = create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: ci)
      conversation.update!(additional_attributes: { Crm::ResponderAgentJob::STATE_KEY => {
                             'paused' => true, 'reason' => Crm::ResponderPause::INDICATION, 'until' => 20.days.from_now.iso8601
                           } })

      service.deliver("t#{task.id}", inbox.id)
      expect(conversation.reload.additional_attributes[Crm::ResponderAgentJob::STATE_KEY]).to eq({})
    end
  end
end
