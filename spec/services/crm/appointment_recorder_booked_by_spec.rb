require 'rails_helper'

# 👪 item 431 (29/11): consulta marcada por OUTRA pessoa (a mãe agenda a filha) leva o nome
# e o número de quem agendou, e o aviso da consulta vai para essa pessoa quando o paciente
# não tem telefone. Junto: a ferramenta horarios_do_dia separa dia fechado de dia no limite.
RSpec.describe Crm::AppointmentRecorder do
  let(:account) { create(:account) }
  let!(:admin) { create(:user, account: account, role: :administrator) }
  let(:mother) { create(:contact, account: account, name: 'Carla Souza', phone_number: '+5511999990000') }
  let(:daughter) { create(:contact, account: account, name: 'Luiza Souza', phone_number: nil) }
  let(:tz) { Crm::AgendaSlots::TZ }
  let(:starts_at) { (tz.now + 5.days).change(hour: 9, min: 0) }

  def record(extra = {})
    described_class.record(
      account: account, contact: daughter, new_only: true,
      result: { found: true, starts_at: starts_at, name: 'Luiza Souza', phone: mother.phone_number, unit: 'paulista',
                booked_by: mother, relation: 'Mãe' }.merge(extra)
    )
  end

  it 'a consulta da filha guarda o nome, o número e o parentesco de quem agendou', :aggregate_failures do
    expect(record).to eq(:created)
    task = account.tasks.find_by!(title: 'Consulta: Luiza Souza')
    expect(task.booked_by).to eq('contact_id' => mother.id, 'contact_name' => 'Carla Souza', 'phone' => '+5511999990000', 'relation' => 'mãe')
    note = task.comments.last
    expect(note['text']).to include('Agendado por Carla Souza (mãe)', '+5511999990000', 'não do paciente')

    task.stamp_booked_by!(mother, relation: 'mãe') # de novo não duplica
    expect(task.reload.comments.count { |c| c['kind'] == Task::BOOKED_BY_KIND }).to eq(1)
  end

  it 'consulta do próprio paciente não ganha responsável', :aggregate_failures do
    described_class.record(account: account, contact: mother,
                           result: { found: true, starts_at: starts_at, name: 'Carla Souza', unit: 'paulista', booked_by: mother })
    expect(account.tasks.find_by!(title: 'Consulta: Carla Souza').booked_by).to be_nil
    expect(record(booked_by: nil)).to eq(:created)
    expect(account.tasks.find_by!(title: 'Consulta: Luiza Souza').booked_by).to be_nil
  end

  it 'o lembrete de paciente sem telefone vai para quem agendou', :aggregate_failures do
    record
    task = account.tasks.find_by!(title: 'Consulta: Luiza Souza')
    job = Crm::AppointmentReminderSendJob.new
    expect(job.send(:booker_contact, account, task)).to eq(mother)

    mother.update!(phone_number: nil)
    expect(job.send(:booker_contact, account, task)).to be_nil
  end

  describe 'horarios_do_dia sem vaga' do
    let(:inbox) { create(:inbox, account: account) }
    let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: mother) }
    let(:monday) do
      d = tz.now.to_date + 7
      d += 1 until d.monday?
      d
    end
    let(:tools) { Crm::ResponderTools.new(conversation: conversation, agent_key: 'atendente_pos', live: false) }

    before do
      CrmSetting.create!(account: account, agenda_config: {
                           'windows' => [{ 'dow' => 1, 'unit' => 'paulista', 'doctor' => 'Dr. Henrique Gemelli', 'start' => '08:00',
                                           'end' => '09:00', 'block' => 15 }]
                         })
    end

    it 'dia com atendimento no limite: não é para negar, e sim pedir encaixe à equipe', :aggregate_failures do
      %w[08:00 08:15 08:30 08:45].each do |time|
        account.tasks.create!(title: "Consulta #{time}", task_type: 'consulta', modality: 'avaliacao', unit: 'paulista', creator: admin,
                              due_at: tz.parse("#{monday} #{time}"))
      end
      result = tools.call('horarios_do_dia', { 'dia' => monday.to_s, 'unidade' => 'paulista' })
      expect(result[:vagas]).to be_empty
      expect(result[:aviso]).to include('NÃO diga que o dia está sem vaga', 'abrir_tarefa')
    end

    it 'dia sem atendimento ou fechado: oferece o dia mais próximo', :aggregate_failures do
      expect(tools.call('horarios_do_dia', { 'dia' => (monday + 1).to_s })[:aviso]).to include('não há atendimento')
      setting = CrmSetting.find_by(account: account)
      setting.update!(agenda_config: setting.agenda_config.merge('blocked_days' => [monday.to_s]))
      expect(tools.call('horarios_do_dia', { 'dia' => monday.to_s })[:aviso]).to include('não há atendimento')
    end
  end
end
