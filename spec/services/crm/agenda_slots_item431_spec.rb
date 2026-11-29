require 'rails_helper'

# 🧩 item 431 (29/11): conversa #10557 — a IA negou a segunda 30/11 ("está sem vaga") com
# horários de avaliação vazios na tela. (1) o encaixe pede UM vizinho livre, não dois;
# (2) RITMO PRÓPRIO: o bloco do dia aberto (ou da faixa marcada) é o ritmo da avaliação
# para os robôs; (3) a ferramenta sabe dizer se o dia está fechado ou só no limite.
RSpec.describe Crm::AgendaSlots do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:tz) { described_class::TZ }
  let(:monday) do
    d = tz.now.to_date + 7
    d += 1 until d.monday?
    d
  end
  # a segunda 30/11 de produção: 15 avaliações, 6 horários com 2 pacientes
  let(:booked) { %w[08:00 08:30 08:30 09:00 09:00 09:30 09:50 09:50 10:20 10:20 10:50 11:00 11:00 11:45 11:45] }
  let(:balance) { { 'enabled' => true, 'target' => 85, 'ceiling' => 90, 'insist' => 95, 'spacing' => true } }
  let(:henrique) { { 'unit' => 'paulista', 'doctor' => 'Dr. Henrique Gemelli', 'start' => '08:00', 'end' => '12:00' } }

  def configure(extra)
    CrmSetting.find_or_initialize_by(account: account).update!(agenda_config: { 'load_balance' => balance }.merge(extra))
  end

  def book(time, day = monday)
    account.tasks.create!(title: "Consulta #{time}", task_type: 'consulta', modality: 'avaliacao', unit: 'paulista', creator: user,
                          due_at: tz.parse("#{day} #{time}"))
  end

  def free_times(**)
    described_class.free_slots_on(account, monday, **).map { |s| s[:time] }
  end

  context 'with o período no ritmo geral (15 em 15, 4 por hora)' do
    before do
      configure('windows' => [henrique.merge('dow' => 1, 'block' => 15)])
      booked.each { |t| book(t) }
    end

    it 'sobra um horário na hora das 8 e um na das 10 (antes: nenhum)', :aggregate_failures do
      # 08:15 e 08:45 são vizinhos de encaixes que ainda têm o outro lado livre; 10:00 é o
      # último respiro do encaixe das 09:45 (o das 09:30 já tem paciente): fica vetado
      expect(free_times).to eq(%w[08:15 08:45 10:30])
    end

    it 'com mais uma avaliação o período chega a 100% e os robôs param (limite de encaixe 95%)' do
      book('08:15')
      expect(free_times).to eq([])
    end

    it 'a carga do período continua a mesma (94%: 15 pacientes em 16 horários)' do
      expect(described_class.day_loads(account, monday).first[:load]).to eq(94)
    end
  end

  context 'with dia aberto no bloco de 10 minutos (ritmo próprio)' do
    before do
      # (lista de faixas vazia cairia nas faixas padrão: uma sexta qualquer mantém a segunda só com a abertura)
      configure('windows' => [henrique.merge('dow' => 5, 'block' => 15)],
                'open_days' => [henrique.merge('date' => monday.to_s, 'block' => 10)])
      booked.each { |t| book(t) }
    end

    it 'a avaliação vai de 10 em 10, até 6 por hora, e a carga é medida nessa grade', :aggregate_failures do
      times = free_times
      expect(times).to include('08:10', '08:50', '10:40', '11:20')
      expect(times).not_to include('08:00', '08:15', '08:30') # ocupado ou fora da grade de 10
      expect(times.grep(/\A09:/)).to eq(%w[09:10 09:20 09:40]) # a hora das 9 tem 5 de 6: ainda cabe uma
      expect(described_class.day_loads(account, monday).first[:load]).to eq(63) # 15 pacientes em 24 horários
    end

    it 'o robô fica sabendo do ritmo do dia nas regras da agenda' do
      expect(described_class.rules_text(account)).to include('a avaliação é a cada 10 minutos (até 6 por hora)')
    end

    it 'retorno e pós-op seguem a grade deles (10 em 10), sem teto de hora' do
      expect(free_times(modality: 'retorno')).to include('08:00', '08:30', '09:00')
    end
  end

  context 'with faixa da semana marcada "os robôs seguem este bloco"' do
    it 'segue o bloco da faixa; sem a marca, o ritmo geral', :aggregate_failures do
      configure('windows' => [henrique.merge('dow' => 1, 'block' => 10, 'own_pace' => true)])
      expect(free_times.first(3)).to eq(%w[08:00 08:10 08:20])
      expect(described_class.rules_text(account)).to include('RITMO PRÓPRIO')

      configure('windows' => [henrique.merge('dow' => 1, 'block' => 10)])
      expect(free_times.first(3)).to eq(%w[08:00 08:15 08:30])
      expect(described_class.rules_text(account)).not_to include('RITMO PRÓPRIO')
    end

    it 'faixa sem encaixe continua agenda única (a marca não vale junto)' do
      configure('windows' => [henrique.merge('dow' => 1, 'block' => 20, 'own_pace' => true, 'solo' => true)])
      expect(described_class.paced?(described_class.windows(account).first)).to be(false)
    end
  end

  describe '.day_state' do
    before { configure('windows' => [henrique.merge('dow' => 1, 'block' => 15)]) }

    it 'separa dia lotado de dia fechado e de dia sem atendimento', :aggregate_failures do
      expect(described_class.day_state(account, monday)).to eq(:lotado) # tem médico atendendo
      expect(described_class.day_state(account, monday, unit: 'tatuape')).to eq(:sem_atendimento)
      expect(described_class.day_state(account, monday + 1)).to eq(:sem_atendimento)

      setting = CrmSetting.find_by(account: account)
      setting.update!(agenda_config: setting.agenda_config.merge('blocked_days' => [{ 'date' => monday.to_s, 'doctor' => 'Dr. Henrique Gemelli' }]))
      expect(described_class.day_state(account, monday)).to eq(:fechado)
      setting.update!(agenda_config: setting.agenda_config.merge('blocked_days' => [monday.to_s]))
      expect(described_class.day_state(account, monday)).to eq(:fechado)
    end
  end
end
