require 'rails_helper'

# 🔁 item 448: volta indevida para "Envio de Orçamento" sai dos indicadores e o card parado volta
RSpec.describe Crm::StageBounce do
  let(:account) { create(:account) }
  let(:pipeline) { Crm::Pipeline.create!(account: account, name: 'Jornada', position: 0) }
  let!(:novos) { Crm::Stage.create!(pipeline: pipeline, name: 'Novos Contatos', position: 0, color: '#64748b') }
  let!(:envio) { Crm::Stage.create!(pipeline: pipeline, name: 'Envio de Orçamento', position: 1, color: '#f97316') }
  let!(:cirurgia) { Crm::Stage.create!(pipeline: pipeline, name: 'Cirurgia Agendada', position: 11, color: '#7c3aed') }

  let!(:voltou_e_arrastado) do
    card(cirurgia).tap do |c|
      move(c, envio, 'robo')
      move(c, cirurgia, 'equipe')
    end
  end
  let!(:parado) { card(cirurgia).tap { |c| move(c, envio, 'robo') } }
  let!(:equipe_voltou) { card(cirurgia).tap { |c| move(c, envio, 'equipe') } }
  let!(:andou_para_frente) { card(novos).tap { |c| move(c, envio, 'robo') } }

  def card(stage)
    Crm::Contact.create!(contact: create(:contact, account: account), pipeline: pipeline, stage: stage)
  end

  def move(card, stage, via)
    Crm::Stamp.with(via: via) { card.update!(stage: stage) }
  end

  it 'acha só a volta do robô vinda de uma coluna mais adiante', :aggregate_failures do
    list = described_class.cases(account)
    expect(list.map { |c| c[:card_id] }).to contain_exactly(voltou_e_arrastado.id, parado.id)
    expect(list.find { |c| c[:card_id] == parado.id }).to include(stuck: true, from_stage: 'Cirurgia Agendada', back_to_id: cirurgia.id)
    expect(list.find { |c| c[:card_id] == voltou_e_arrastado.id }).to include(stuck: false)
    expect(list.find { |c| c[:card_id] == voltou_e_arrastado.id }[:reentry_log_id]).to be_present
  end

  it 'tira as voltas dos indicadores, devolve o card parado e tem volta', :aggregate_failures do
    result = described_class.apply!(account)
    expect(result).to eq(marked: 3, restored: 1)
    expect(parado.reload.stage_id).to eq(cirurgia.id)
    expect(parado.stage_logs.order(:id).last.event_type).to eq('volta_corrigida')
    expect(Crm::StageLog.where(stage_id: envio.id, event_type: 'entered').pluck(:crm_contact_id))
      .to contain_exactly(equipe_voltou.id, andou_para_frente.id)
    expect(described_class.cases(account)).to be_empty # rodar de novo não muda nada
    expect(described_class.undo!(account)).to eq(3)
  end
end
