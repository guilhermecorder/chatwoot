require 'rails_helper'

# item 435 (30/11): "SIM" ao lembrete → agradecimento fixo, com nome, dia e hora
RSpec.describe Crm::ConfirmationThanks do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account, name: 'JOSAFA de Almeida Mota', phone_number: '+5511999990435') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:tz) { ActiveSupport::TimeZone['America/Sao_Paulo'] }
  let(:due) { (tz.now + 1.day).change(hour: 14, min: 0) }
  let!(:task) do
    account.tasks.create!(title: 'Consulta', task_type: 'consulta', modality: 'avaliacao', unit: 'paulista', creator: admin,
                          due_at: due, contact: contact, phone: contact.phone_number)
  end

  before do
    contact.update!(additional_attributes: { 'cevico_appt_reminders' => { task.id.to_s => { 'd1' => Time.current.iso8601 } } })
  end

  def patient_says(text)
    message = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, content: text)
    CrmListener.instance.send(:handle_appointment_confirmation, message, contact)
    message
  end

  def thanks
    conversation.messages.where(message_type: :outgoing, private: false)
                .where("additional_attributes ->> 'cevico_auto' = ?", described_class::MARK)
  end

  it 'responde o SIM com o primeiro nome, o dia da semana, a data e a hora', :aggregate_failures do
    patient_says('SIM')

    expect(task.reload.confirmed_at).to be_present
    expect(thanks.count).to eq(1)
    text = thanks.first.content
    weekday = described_class::WEEKDAYS[due.wday]
    expect(text).to start_with('Maravilha, Josafa!')
    expect(text).to include("para #{weekday}, #{due.strftime('%d/%m')}, às 14h.")
    expect(text).to include('Será uma honra para nós cuidar de você')
    expect(thanks.first.additional_attributes['cevico_encerrou']).to be(true)
  end

  it 'não repete quando o paciente manda o SIM duas vezes (texto e botão)' do
    patient_says('Sim')
    patient_says('SIM')
    expect(thanks.count).to eq(1)
  end

  it 'o Atendente IA entende o SIM como já respondido (sem resposta dobrada)' do
    message = patient_says('sim, confirmo')
    expect(Crm::ResponderAgentJob.already_replied?(conversation, message.id)).to be(true)
  end

  it 'confirma mas NÃO agradece quando o sim vem com pergunta (quem responde é a IA ou a equipe)', :aggregate_failures do
    message = patient_says('sim, posso levar acompanhante?')
    expect(task.reload.confirmed_at).to be_present
    expect(thanks.count).to eq(0)
    expect(Crm::ResponderAgentJob.already_replied?(conversation, message.id)).to be(false)
  end

  it 'não agradece paciente com a IA desligada de vez' do
    contact.update!(additional_attributes: contact.additional_attributes.merge(
      Crm::AiBlock::KEY => { 'by' => 'Equipe', 'at' => Time.current.iso8601, 'reason' => 'equipe' }
    ))
    patient_says('sim')
    expect(thanks.count).to eq(0)
  end

  it 'pode ser desligado na configuração' do
    CrmSetting.find_or_create_by!(account_id: account.id).update!(ai_config: { 'confirmacao_resposta' => { 'enabled' => false } })
    patient_says('sim')
    expect(thanks.count).to eq(0)
  end

  it 'NÃO responde quando a resposta é recusa' do
    patient_says('não vou conseguir')
    expect(thanks.count).to eq(0)
  end

  describe '.text' do
    it 'sem nome usável, sem minuto zero e com duas consultas no mesmo dia', :aggregate_failures do
      contact.update!(name: '5511999990435')
      task.update!(due_at: due.change(hour: 9, min: 30))
      text = described_class.text(contact: contact, task: task, other_times: ['14:00'])
      expect(text).to start_with('Maravilha! 🙌')
      expect(text).to include('Suas consultas estão confirmadas')
      expect(text).to include('às 09h30 e às 14h.')
    end
  end
end
