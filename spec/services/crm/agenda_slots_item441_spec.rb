require 'rails_helper'

# 🧩 item 441 (30/11): (A) UM BLOCO POR MÉDICO NO DIA — a abertura que sobrepõe ou encosta
# na faixa da semana do mesmo médico e unidade ESTENDE o bloco dele ("ajustar horário deste
# dia" = `replace`, a lista do dia vira a agenda inteira dele); (B) AGENDAS INDEPENDENTES
# POR MÉDICO — com dois médicos no mesmo horário da unidade, os pacientes de um não ocupam
# a agenda do outro (07/12 na Paulista: Dr. Gustavo 13:00–15:00 × Dr. Henrique 13:15–16:30).
RSpec.describe Crm::AgendaSlots do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:tz) { described_class::TZ }
  let(:thursday) { (tz.now.to_date + 7).then { |d| d + ((4 - d.wday) % 7) } }
  let(:gustavo_name) { 'Dr. Gustavo Bittar' }
  let(:henrique_name) { 'Dr. Henrique Gemelli' }
  let(:gustavo) { { 'unit' => 'paulista', 'doctor' => gustavo_name } }
  let(:weekly) { gustavo.merge('dow' => 4, 'start' => '08:30', 'end' => '11:00', 'block' => 15) }
  let(:full_week) { %w[08:30 08:45 09:00 09:15 09:30 09:45 10:00 10:15 10:30 10:45] }

  def configure(extra, windows: [weekly])
    CrmSetting.find_or_initialize_by(account: account).update!(agenda_config: { 'windows' => windows }.merge(extra))
  end

  def open_day(day, start, finish, block: 15, **extra)
    gustavo.merge('date' => day.to_s, 'start' => start, 'end' => finish, 'block' => block).merge(extra.stringify_keys)
  end

  def times_on(day, doctor: nil, **)
    slots = described_class.free_slots_on(account, day, **)
    slots = slots.select { |s| s[:doctor] == doctor } if doctor
    slots.map { |s| s[:time] }
  end

  def periods(day)
    described_class.day_loads(account, day).map { |l| [l[:doctor], l[:start], l[:end]] }
  end

  def book(time, doctor: nil, day: thursday)
    account.tasks.create!(title: "Consulta #{time}", task_type: 'consulta', modality: 'avaliacao', unit: 'paulista', creator: user,
                          doctor: doctor, due_at: tz.parse("#{day} #{time}"))
  end

  describe 'A · um bloco por médico no dia' do
    it 'abertura em cima da faixa da semana estende o bloco (08:30–15:00) no ritmo da abertura', :aggregate_failures do
      configure({ 'open_days' => [open_day(thursday, '09:00', '15:00', block: 10)] })
      times = times_on(thursday)
      expect(periods(thursday)).to eq([[gustavo_name, '08:30', '15:00']])
      expect(times).to eq(times.uniq)
      expect(times).to eq(times.sort)
      expect(times.first(3)).to eq(%w[08:30 08:40 08:50])
      expect(times.last).to eq('14:50')
      expect(times).not_to include('08:45')
    end

    it 'o prompt anuncia um período só do médico (o bloco estendido)', :aggregate_failures do
      configure({ 'open_days' => [open_day(thursday, '09:00', '15:00')] })
      rules = described_class.rules_text(account)
      expect(rules).to include("#{gustavo_name}: atende das 08:30 às 15:00 neste dia (a rotina da semana foi estendida só nesta data)")
      expect(rules.scan("quinta #{thursday.strftime('%d/%m')}").size).to eq(1)
      lines = described_class.free_slots_text(account, days: 14, per_window: 3).lines.grep(/#{thursday.strftime('%d/%m')}/)
      expect(lines.size).to eq(1)
    end

    it '`replace` troca a faixa da semana naquele dia (encurta); nos outros dias ela fica intacta', :aggregate_failures do
      configure({ 'open_days' => [open_day(thursday, '09:00', '10:00', replace: true)] })
      expect(times_on(thursday)).to eq(%w[09:00 09:15 09:30 09:45])
      expect(periods(thursday)).to eq([[gustavo_name, '09:00', '10:00']])
      expect(times_on(thursday + 7)).to eq(full_week)
      expect(described_class.doctor_at(account, thursday, '10:30', 'paulista')).to eq(gustavo_name)
      expect(described_class.rules_text(account)).to include('neste dia o horário é das 09:00 às 10:00 (ajustado só nesta data)')
    end

    it '`replace` de outro médico não tira a faixa do Dr. Gustavo' do
      configure({ 'open_days' => [open_day(thursday, '09:00', '10:00', replace: true, doctor: henrique_name)] })
      expect(times_on(thursday, doctor: gustavo_name)).to eq(full_week)
    end

    it 'manhã e tarde com intervalo vazio continuam dois blocos', :aggregate_failures do
      configure({ 'open_days' => [open_day(thursday, '13:00', '15:00')] })
      expect(periods(thursday)).to eq([[gustavo_name, '08:30', '11:00'], [gustavo_name, '13:00', '15:00']])
      expect(times_on(thursday)).to include('10:45', '13:00')
      expect(times_on(thursday)).not_to include('11:00', '12:00')
    end

    it 'sem encaixe (`solo`) diferente não une: vale o recorte do item 432', :aggregate_failures do
      configure({ 'open_days' => [open_day(thursday, '10:00', '13:00', block: 20, solo: true)] })
      expect(periods(thursday)).to eq([[gustavo_name, '08:30', '10:00'], [gustavo_name, '10:00', '13:00']])
    end

    it 'reserva (`only`) diferente não une: a faixa da semana de avaliação segue recortada como antes' do
      configure({ 'open_days' => [open_day(thursday, '10:00', '13:00', only: ['pos_op'])] })
      expect(times_on(thursday, modality: 'pos_op')).to include('10:00', '12:50')
      expect(times_on(thursday)).to eq(full_week) # a abertura só de pós-op não entra na grade de avaliação
    end

    it 'duas faixas da SEMANA que encostam continuam duas (separadas de propósito)' do
      configure({}, windows: [weekly, weekly.merge('start' => '11:00', 'end' => '12:00')])
      expect(periods(thursday)).to eq([[gustavo_name, '08:30', '11:00'], [gustavo_name, '11:00', '12:00']])
    end
  end

  describe 'B · agendas independentes por médico (dono do horário)' do
    let(:henrique) { { 'unit' => 'paulista', 'doctor' => henrique_name } }
    let(:two_doctors) do
      [gustavo.merge('dow' => 4, 'start' => '13:00', 'end' => '15:00', 'block' => 15),
       henrique.merge('dow' => 4, 'start' => '13:15', 'end' => '16:30', 'block' => 15)]
    end

    before { configure({}, windows: two_doctors) }

    it 'a consulta do médico A às 14:00 tira a vaga dele e NÃO a do médico B', :aggregate_failures do
      book('14:00', doctor: gustavo_name)
      expect(times_on(thursday, doctor: gustavo_name)).not_to include('14:00')
      expect(times_on(thursday, doctor: henrique_name)).to include('14:00')
    end

    # 🔒 item 442 (30/11 noite): o Dr. Henrique fechou o Dr. Gustavo num dia e os pacientes
    # do Gustavo passaram a ocupar a agenda do Henrique. Fechar = parar de agendar, só isso.
    it 'médico FECHADO no dia continua dono dos pacientes dele (não ocupa a vaga do outro)', :aggregate_failures do
      configure({ 'blocked_days' => [{ 'date' => thursday.to_s, 'doctor' => gustavo_name }] }, windows: two_doctors)
      book('14:00', doctor: gustavo_name)
      expect(times_on(thursday, doctor: gustavo_name)).to be_empty
      expect(times_on(thursday, doctor: henrique_name)).to include('14:00')
    end

    it 'consulta sem médico no horário dos dois ocupa só o primeiro', :aggregate_failures do
      book('14:00')
      expect(times_on(thursday, doctor: gustavo_name)).not_to include('14:00')
      expect(times_on(thursday, doctor: henrique_name)).to include('14:00')
    end

    it 'com um médico só cobrindo o horário, a consulta com OUTRO nome continua ocupando', :aggregate_failures do
      book('13:00', doctor: henrique_name) # 13:00 só o Dr. Gustavo atende
      expect(times_on(thursday, doctor: gustavo_name)).not_to include('13:00')

      configure({})
      book('09:00', doctor: henrique_name)
      expect(times_on(thursday)).not_to include('09:00')
    end

    it 'o teto por hora é de cada médico quando os dois se sobrepõem', :aggregate_failures do
      configure({ 'hourly_evaluations' => 2 }, windows: two_doctors)
      book('14:00', doctor: gustavo_name)
      book('14:15', doctor: gustavo_name)
      expect(times_on(thursday, doctor: gustavo_name).grep(/\A14:/)).to eq([])
      expect(times_on(thursday, doctor: henrique_name).grep(/\A14:/)).to eq(%w[14:00 14:15 14:30 14:45])
    end

    it 'o paciente das 13:00 (só o médico A atende) não entra na conta da hora do médico B, que começa 13:15', :aggregate_failures do
      configure({ 'hourly_evaluations' => 1 }, windows: two_doctors)
      book('13:00', doctor: gustavo_name)
      expect(times_on(thursday, doctor: gustavo_name).grep(/\A13:/)).to eq([])
      expect(times_on(thursday, doctor: henrique_name).grep(/\A13:/)).to include('13:15')
    end

    it 'doctor_at devolve o médico com o horário livre; slot_available? enquanto um dos dois tiver vaga', :aggregate_failures do
      expect(described_class.doctor_at(account, thursday, '14:00', 'paulista')).to eq(gustavo_name)
      book('14:00', doctor: gustavo_name)
      expect(described_class.doctor_at(account, thursday, '14:00', 'paulista')).to eq(henrique_name)
      expect(described_class.slot_available?(account, date: thursday, time: '14:00', unit: 'paulista')).to be(true)
      book('14:00', doctor: henrique_name)
      expect(described_class.slot_available?(account, date: thursday, time: '14:00', unit: 'paulista')).to be(false)
      expect(described_class.doctor_at(account, thursday, '14:00', 'paulista')).to eq(gustavo_name)
    end

    it 'a nota do Secretário conta só as avaliações do médico informado', :aggregate_failures do
      book('14:00', doctor: gustavo_name)
      book('14:00', doctor: henrique_name)
      at = tz.parse("#{thursday} 14:00")
      expect(described_class.evaluation_excess(account, at, 'paulista', doctor: henrique_name)).to eq([])
      expect(described_class.evaluation_excess(account, at, 'paulista')).to eq([])
    end
  end

  describe 'sanitize_open_days (tela "ajustar horário deste dia")' do
    let(:settings) { Api::V1::Accounts::Crm::SettingsController.new }
    let(:base) { { 'date' => '2026-12-10', 'doctor' => 'Dr. Gustavo Bittar', 'unit' => 'paulista', 'start' => '09:00', 'end' => '15:00' } }

    it 'guarda `replace` só quando é verdadeiro', :aggregate_failures do
      saved = settings.send(:sanitize_open_days, [
                              base.merge('replace' => true),
                              base.merge('start' => '16:00', 'end' => '17:00', 'replace' => 'false'),
                              base.merge('start' => '18:00', 'end' => '19:00')
                            ])
      expect(saved.size).to eq(3)
      expect(saved.first).to include('replace' => true)
      expect(saved[1]).not_to have_key('replace')
      expect(saved[2]).not_to have_key('replace')
    end

    it 'aceita `replace` vindo da tela (parâmetros do Rails)' do
      params = ActionController::Parameters.new(base.merge('replace' => 'true'))
      expect(settings.send(:sanitize_open_days, [params]).first).to include('replace' => true)
    end
  end
end
