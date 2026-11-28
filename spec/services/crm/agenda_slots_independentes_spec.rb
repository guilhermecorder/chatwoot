require 'rails_helper'

# 🗂️ AGENDAS INDEPENDENTES (28/11, ele: "a agenda de avaliações é uma página em
# branco… 4 horários por hora, a cada 15 minutos… pós-operatório e retorno têm a
# própria agenda, de 10 em 10 minutos… não deve haver choque de agenda")
RSpec.describe Crm::AgendaSlots do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:tz) { described_class::TZ }
  let(:day) do
    d = tz.now.to_date + 14
    d += 1 until d.tuesday?
    d
  end
  let(:extra) { {} }
  let(:config) do
    { 'windows' => [{ 'dow' => 2, 'unit' => 'paulista', 'doctor' => 'Dr. Henrique Gemelli', 'start' => '08:00', 'end' => '09:00',
                      'block' => 10 }] }.merge(extra)
  end

  before { CrmSetting.create!(account: account, agenda_config: config) }

  def book(time, modality: 'avaliacao', source: nil, task_type: 'consulta')
    account.tasks.create!(title: "Consulta #{time}", task_type: task_type, modality: modality, unit: 'paulista', creator: user,
                          source: source, due_at: tz.parse("#{day} #{time}"))
  end

  def evaluations
    described_class.free_slots_on(account, day).map { |s| s[:time] }
  end

  def followups(modality = 'retorno')
    described_class.free_slots_on(account, day, modality: modality).map { |s| s[:time] }
  end

  it 'cada faixa do médico tem duas grades: avaliação de 15 em 15 e retorno/pós-op de 10 em 10', :aggregate_failures do
    expect(evaluations).to eq(%w[08:00 08:15 08:30 08:45])
    expect(followups).to eq(%w[08:00 08:10 08:20 08:30 08:40 08:50])
    expect(followups('pos_op')).to eq(%w[08:00 08:10 08:20 08:30 08:40 08:50])
  end

  it 'retorno e pós-op não ocupam horário de avaliação', :aggregate_failures do
    %w[08:00 08:10 08:20 08:30 08:40 08:50].each_with_index do |time, i|
      book(time, modality: i.even? ? 'retorno' : 'pos_op')
    end
    expect(evaluations).to eq(%w[08:00 08:15 08:30 08:45])
    expect(followups).to eq([])
  end

  it 'avaliação não ocupa horário de retorno/pós-op', :aggregate_failures do
    %w[08:00 08:15 08:30 08:45].each { |time| book(time) }
    expect(evaluations).to eq([])
    expect(followups).to eq(%w[08:00 08:10 08:20 08:30 08:40 08:50])
  end

  it 'exame, cirurgia e teleconsulta não ocupam nenhuma das duas grades', :aggregate_failures do
    book('08:00', modality: 'exames')
    book('08:10', modality: 'teleconsulta')
    book('08:20', task_type: 'cirurgia', modality: nil)
    expect(evaluations).to eq(%w[08:00 08:15 08:30 08:45])
    expect(followups).to eq(%w[08:00 08:10 08:20 08:30 08:40 08:50])
  end

  it 'paciente do OftalmoFácil ocupa só a grade do tipo dele', :aggregate_failures do
    book('08:00', modality: 'retorno', source: 'oftalmofacil')
    book('08:30', modality: 'avaliacao', source: 'oftalmofacil')
    expect(evaluations).to eq(%w[08:00 08:15 08:45])
    expect(followups).to eq(%w[08:10 08:20 08:30 08:40 08:50])
  end

  it 'consulta externa (portal de terceiros) ocupa a grade de avaliação' do
    book('08:15', task_type: 'consulta_externa', modality: nil)
    expect(evaluations).to eq(%w[08:00 08:30 08:45])
  end

  context 'with os minutos de cada grade configurados' do
    let(:extra) { { 'evaluation_block' => 20, 'followup_block' => 30 } }

    it 'usa os minutos da conta', :aggregate_failures do
      expect(evaluations).to eq(%w[08:00 08:20 08:40])
      expect(followups).to eq(%w[08:00 08:30])
    end
  end

  it 'minutos fora de 5–60 voltam ao padrão (15 e 10)' do
    expect(described_class.lane_steps_from('evaluation_block' => 2, 'followup_block' => 90)).to eq('avaliacao' => 15, 'retorno' => 10)
  end

  context 'with cadeado antigo (sem agenda) às 08:10' do
    let(:extra) { { 'blocked' => [{ 'date' => day.to_s, 'time' => '08:10', 'unit' => 'paulista' }] } }

    it 'fecha a avaliação das 08:00 (08:00–08:14) e o retorno das 08:10', :aggregate_failures do
      expect(evaluations).to eq(%w[08:15 08:30 08:45])
      expect(followups).to eq(%w[08:00 08:20 08:30 08:40 08:50])
    end
  end

  context 'with cadeado só da agenda de avaliação às 08:15' do
    let(:extra) { { 'blocked' => [{ 'date' => day.to_s, 'time' => '08:15', 'unit' => 'paulista', 'lane' => 'avaliacao' }] } }

    it 'fecha só a avaliação', :aggregate_failures do
      expect(evaluations).to eq(%w[08:00 08:30 08:45])
      expect(followups).to eq(%w[08:00 08:10 08:20 08:30 08:40 08:50])
    end
  end

  context 'with faixa reservada só para pós-operatório' do
    let(:config) do
      { 'windows' => [{ 'dow' => 2, 'unit' => 'paulista', 'doctor' => 'Dr. Henrique Gemelli', 'start' => '08:00', 'end' => '09:00',
                        'block' => 15, 'only' => ['pos_op'] }] }
    end

    it 'não tem grade de avaliação; a de pós-op vai de 10 em 10', :aggregate_failures do
      expect(evaluations).to eq([])
      expect(followups('pos_op')).to eq(%w[08:00 08:10 08:20 08:30 08:40 08:50])
    end
  end

  it 'a carga do período (régua do item 422) é a da grade de avaliação' do
    book('08:00')
    book('08:10', modality: 'retorno')
    book('08:20', modality: 'pos_op')
    expect(described_class.day_loads(account, day).first[:load]).to eq(25) # 1 avaliação ÷ 4 horários
  end
end
