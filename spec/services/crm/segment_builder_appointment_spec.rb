require 'rails_helper'

# 📅 item 431: lote para ANTECIPAR consulta — o público da Segmentação vira quem já tem avaliação marcada
RSpec.describe Crm::SegmentBuilder do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:pipeline) { account.crm_pipelines.create!(name: 'CEVICO | Jornada do Paciente') }
  let(:stage) { pipeline.stages.create!(name: 'Agendamento de Consulta', position: 1) }
  let(:source) do
    described_class.normalize_source('stage_ids' => [stage.id], 'min_age_days' => 0, 'quiet_hours' => 0, 'exclude_campaign_days' => 0,
                                     'only_with_appointment' => true, 'appointment_from' => (Date.current + 7).to_s,
                                     'skip_future_appointment' => true)
  end

  def patient(name, phone, due_in: nil, modality: 'avaliacao')
    contact = create(:contact, account: account, name: name, phone_number: phone, created_at: 10.days.ago)
    Crm::Contact.create!(pipeline: pipeline, stage: stage, contact: contact)
    if due_in
      account.tasks.create!(title: "Consulta: #{name}", task_type: 'consulta', modality: modality, unit: 'paulista', creator: admin,
                            contact: contact, due_at: due_in.days.from_now)
    end
    contact
  end

  it 'só entra quem tem AVALIAÇÃO marcada do dia pedido em diante', :aggregate_failures do
    later = patient('Ana Longe', '+5511911110001', due_in: 10)
    patient('Bia Perto', '+5511911110002', due_in: 3)          # consulta antes do dia pedido
    patient('Caio Sem', '+5511911110003')                      # sem consulta
    patient('Davi Retorno', '+5511911110004', due_in: 12, modality: 'retorno')

    expect(source['skip_future_appointment']).to be(false) # a regra de tirar quem tem consulta sai sozinha
    expect(described_class.pool(account, source).pluck(:contact_id)).to eq([later.id])
    expect(described_class.preview(account, source)[:eligible]).to eq(1)
  end

  it 'sem a opção, o filtro novo não mexe em nada' do
    plain = described_class.normalize_source('stage_ids' => [stage.id], 'appointment_from' => '2026-12-01')
    expect(plain.slice('only_with_appointment', 'appointment_from', 'skip_future_appointment'))
      .to eq('only_with_appointment' => false, 'appointment_from' => '', 'skip_future_appointment' => true)
  end
end
