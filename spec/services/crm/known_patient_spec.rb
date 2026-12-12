require 'rails_helper'

# 🩺 item 463 (11/12): a IA precisa reconhecer o paciente antigo pelo histórico
RSpec.describe Crm::KnownPatient do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:felipe) { create(:contact, account: account, name: 'Felipe Ferraz', phone_number: '+5511962626234') }

  def task_for(contact, type:, at:, **extra)
    account.tasks.create!({ title: "Consulta: #{contact.name}", task_type: type, due_at: at, contact: contact,
                            phone: contact.phone_number, creator: admin }.merge(extra))
  end

  it 'contato novo, sem nada: não é paciente antigo, mas a regra vai para a IA', :aggregate_failures do
    info = described_class.check(account, felipe)
    expect(info[:known]).to be(false)
    expect(described_class.context_line(info)).to include('nada encontrado', 'REGRA DO PACIENTE ANTIGO')
  end

  it 'consulta com presença marcada e cirurgia na Agenda contam; avaliação sem presença marcada e falta não', :aggregate_failures do
    task_for(felipe, type: 'consulta', at: 20.days.ago, modality: 'avaliacao')
    task_for(felipe, type: 'consulta', at: 15.days.ago, modality: 'retorno', attendance: 'missed')
    expect(described_class.known?(account, felipe)).to be(false)

    task_for(felipe, type: 'consulta', at: 10.days.ago, modality: 'avaliacao', attendance: 'attended', doctor: 'Dra. Roberta Negri')
    info = described_class.check(account, felipe)
    expect(info).to include(known: true, via: :cadastro, doctor: 'Dra. Roberta Negri')
    expect(described_class.context_line(info)).to include('JÁ É PACIENTE', 'consulta')
  end

  it 'retorno passado sem presença marcada conta (quem marca retorno já é paciente)' do
    task_for(felipe, type: 'consulta', at: 30.days.ago, modality: 'retorno')
    expect(described_class.known?(account, felipe)).to be(true)
  end

  it 'cirurgia marcada (futura) na Agenda conta' do
    task_for(felipe, type: 'cirurgia', at: 10.days.from_now, procedure: 'FACO OD')
    expect(described_class.check(account, felipe)[:lines].first).to include('cirurgia marcada para', 'FACO OD')
  end

  it 'o caso do Felipe: catarata no Oftalmofácil num cadastro DUPLICADO, telefone faltando um dígito', :aggregate_failures do
    duplicado = create(:contact, account: account, name: 'Felipe  ferraz', phone_number: '+551196262624')
    Crm::OftalmofacilSurgery.create!(account: account, contact_id: duplicado.id, item_token: 'of-463', status_kind: 'agendada',
                                     procedure_name: 'FACECTOMIA COM LIO IMPORTADA ( MONOCULAR )', eye: 'Olho Direito',
                                     surgery_date: Date.new(2025, 12, 2))
    info = described_class.check(account, felipe)
    expect(info).to include(known: true, via: :parecido)
    expect(info[:other_contacts].first[:id]).to eq(duplicado.id)
    expect(described_class.context_line(info)).to include('outro cadastro', 'FACECTOMIA', '02/12/2025')
  end

  it 'mesmo nome com telefone bem diferente NÃO é a mesma pessoa; cirurgia cancelada não conta', :aggregate_failures do
    outro = create(:contact, account: account, name: 'Felipe Ferraz', phone_number: '+5511988887777')
    task_for(outro, type: 'cirurgia', at: 30.days.ago)
    Crm::OftalmofacilSurgery.create!(account: account, contact_id: felipe.id, item_token: 'of-463b', status_kind: 'cancelada',
                                     surgery_date: Date.new(2025, 12, 2))
    expect(described_class.known?(account, felipe)).to be(false)
  end

  it 'um dígito de diferença no telefone' do
    expect(described_class.distance('11962626234', '1196262624')).to eq(1)
    expect(described_class.distance('11962626234', '11988887777')).to be > 1
  end
end
