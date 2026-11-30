require 'rails_helper'

# 🧹 item 432 (30/11): dois defeitos nas regras que a IA recebe da agenda, provados em
# produção em 28–29/11. (1) a linha "ABERTURA EXTRA" listava dia FECHADO (recesso) e
# dizia "pode oferecer e marcar esses horários normalmente" — a IA oferecia horário
# tirado do texto e o sistema recusava ao gravar. (2) dia aberto em cima da faixa da
# semana do mesmo médico e unidade repetia horário e misturava as duas grades
# ("quinta 10/12 · Dr. Gustavo Bittar: 09:30, 10:00, 10:15, 10:00, 11:15, 12:15").
RSpec.describe Crm::AgendaSlots do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:tz) { described_class::TZ }
  # uma quinta com folga (a faixa da semana do Dr. Gustavo na Av. Paulista é quinta 08:30–11:00)
  let(:thursday) { (tz.now.to_date + 7).then { |d| d + ((4 - d.wday) % 7) } }
  let(:gustavo) { { 'unit' => 'paulista', 'doctor' => 'Dr. Gustavo Bittar' } }
  let(:weekly) { gustavo.merge('dow' => 4, 'start' => '08:30', 'end' => '11:00', 'block' => 15) }

  def configure(extra)
    CrmSetting.find_or_initialize_by(account: account).update!(agenda_config: { 'windows' => [weekly] }.merge(extra))
  end

  def open_day(day, start, finish, block: 15, **extra)
    gustavo.merge('date' => day.to_s, 'start' => start, 'end' => finish, 'block' => block).merge(extra.stringify_keys)
  end

  def times_on(day, **)
    described_class.free_slots_on(account, day, **).map { |s| s[:time] }
  end

  def book(time, day = thursday)
    account.tasks.create!(title: "Consulta #{time}", task_type: 'consulta', modality: 'avaliacao', unit: 'paulista', creator: user,
                          due_at: tz.parse("#{day} #{time}"))
  end

  describe 'a linha ABERTURA EXTRA das regras' do
    let(:line) { "ABERTURA EXTRA em quinta #{thursday.strftime('%d/%m')}" }

    before { configure('open_days' => [open_day(thursday, '13:00', '16:00')]) }

    it 'não garante vaga: manda oferecer só o que a lista e a ferramenta mostram', :aggregate_failures do
      rules = described_class.rules_text(account)
      expect(rules).to include("#{line} · Av. Paulista · Dr. Gustavo Bittar: atende das 13:00 às 16:00 SÓ neste dia")
      expect(rules).to include('os horários livres deste período são SÓ os que aparecem na lista HORÁRIOS DISPONÍVEIS')
      expect(rules).to include('nunca ofereça horário tirado desta linha')
      expect(rules).not_to include('Pode oferecer e marcar')
      expect(rules).not_to include('como em qualquer dia de atendimento')
    end

    it 'some quando o dia inteiro está fechado (recesso)' do
      configure('open_days' => [open_day(thursday, '13:00', '16:00')], 'blocked_days' => [thursday.to_s])
      expect(described_class.rules_text(account)).not_to include('ABERTURA EXTRA')
    end

    it 'some quando o dia está fechado para a unidade ou para o médico; fechar OUTRA unidade não tira', :aggregate_failures do
      opening = { 'open_days' => [open_day(thursday, '13:00', '16:00')] }
      configure(opening.merge('blocked_days' => [{ 'date' => thursday.to_s, 'unit' => 'paulista' }]))
      expect(described_class.rules_text(account)).not_to include('ABERTURA EXTRA')

      configure(opening.merge('blocked_days' => [{ 'date' => thursday.to_s, 'doctor' => 'Dr. Gustavo Bittar' }]))
      expect(described_class.rules_text(account)).not_to include('ABERTURA EXTRA')

      configure(opening.merge('blocked_days' => [{ 'date' => thursday.to_s, 'unit' => 'tatuape' }]))
      expect(described_class.rules_text(account)).to include(line)
    end

    it 'entre duas aberturas, só a do dia fechado sai', :aggregate_failures do
      other = thursday + 7
      configure('open_days' => [open_day(thursday, '13:00', '16:00'), open_day(other, '13:00', '16:00')],
                'blocked_days' => [other.to_s])
      rules = described_class.rules_text(account)
      expect(rules).to include(line)
      expect(rules).not_to include("ABERTURA EXTRA em quinta #{other.strftime('%d/%m')}")
    end

    it 'some quando o dia já passou e, no próprio dia, quando o período já terminou', :aggregate_failures do
      travel_to tz.parse("#{thursday} 12:00") do
        expect(described_class.rules_text(account)).to include(line)
      end
      travel_to tz.parse("#{thursday} 16:00") do
        expect(described_class.rules_text(account)).not_to include('ABERTURA EXTRA')
      end
      travel_to tz.parse("#{thursday + 1} 09:00") do
        expect(described_class.rules_text(account)).not_to include('ABERTURA EXTRA')
      end
    end

    it 'o ritmo próprio do dia aberto continua escrito na linha (item 431)' do
      configure('open_days' => [open_day(thursday, '13:00', '16:00', block: 10)])
      expect(described_class.rules_text(account))
        .to include('nunca ofereça horário tirado desta linha. Neste período a avaliação é a cada 10 minutos')
    end
  end

  describe 'dia aberto em cima da faixa da semana do mesmo médico e unidade' do
    it 'não repete horário e sai na ordem do relógio (o caso da quinta 10/12)', :aggregate_failures do
      configure('open_days' => [open_day(thursday, '10:00', '13:00')])
      times = times_on(thursday)
      expect(times).to eq(times.uniq)
      expect(times).to eq(times.sort)
      expect(times.first).to eq('08:30')
      expect(times.last).to eq('12:45')
      expect(times.count('10:00')).to eq(1)
    end

    it 'no trecho coberto vale só a grade do dia aberto (sem misturar 15 em 15 com 10 em 10)', :aggregate_failures do
      configure('open_days' => [open_day(thursday, '10:00', '12:00', block: 10)])
      times = times_on(thursday)
      expect(times.select { |t| t < '10:00' }).to eq(%w[08:30 08:45 09:00 09:15 09:30 09:45])
      expect(times.select { |t| t >= '10:00' }).to eq(%w[10:00 10:10 10:20 10:30 10:40 10:50 11:00 11:10 11:20 11:30 11:40 11:50])
      expect(times).not_to include('10:15', '10:45')
    end

    it 'dia aberto no meio da faixa: sobram o pedaço de antes e o de depois, na grade da faixa', :aggregate_failures do
      configure('open_days' => [open_day(thursday, '09:10', '10:10', block: 10)])
      times = times_on(thursday)
      expect(times.select { |t| t < '09:10' }).to eq(%w[08:30 08:45 09:00])
      expect(times.select { |t| t >= '09:10' && t < '10:10' }).to eq(%w[09:10 09:20 09:30 09:40 09:50 10:00])
      # depois das 10:10 a faixa da semana recomeça no próximo horário da grade dela (10:15)
      expect(times.select { |t| t >= '10:10' }).to eq(%w[10:15 10:30 10:45])
    end

    it 'a lista do prompt traz uma linha só do médico, sem repetição', :aggregate_failures do
      configure('open_days' => [open_day(thursday, '10:00', '13:00')])
      text = described_class.free_slots_text(account, days: 14, per_window: 3)
      lines = text.lines.grep(/quinta #{thursday.strftime('%d/%m')} · Av\. Paulista · Dr\. Gustavo Bittar/)
      expect(lines.size).to eq(1)
      listed = lines.first.split(': ', 2).last.strip.split(', ')
      expect(listed).to eq(listed.uniq)
      expect(listed).to eq(listed.sort)
    end

    it 'o paciente do trecho coberto conta uma vez só na carga (no período do dia aberto)', :aggregate_failures do
      configure('open_days' => [open_day(thursday, '10:00', '13:00')])
      book('10:15')
      loads = described_class.day_loads(account, thursday)
      expect(loads.map { |l| [l[:start], l[:end], l[:load]] }).to eq([['08:30', '10:00', 0], ['10:00', '13:00', 8]])
      expect(times_on(thursday)).not_to include('10:15')
    end

    it 'duas aberturas uma em cima da outra também não repetem horário' do
      configure('open_days' => [open_day(thursday, '13:00', '15:00'), open_day(thursday, '14:00', '16:00')])
      times = times_on(thursday)
      expect(times.select { |t| t >= '13:00' }).to eq(%w[13:00 13:15 13:30 13:45 14:00 14:15 14:30 14:45 15:00 15:15 15:30 15:45])
    end
  end

  describe 'o que NÃO muda' do
    it 'dia sem sobreposição: a faixa da semana inteira, mesma carga de antes', :aggregate_failures do
      configure('open_days' => [open_day(thursday, '10:00', '13:00')])
      next_week = thursday + 7
      book('09:00', next_week)
      expect(times_on(next_week)).to eq(%w[08:30 08:45 09:15 09:30 09:45 10:00 10:15 10:30 10:45])
      expect(described_class.day_loads(account, next_week)).to eq(
        [{ unit: 'paulista', doctor: 'Dr. Gustavo Bittar', start: '08:30', end: '11:00', load: 10 }]
      )
    end

    it 'turno a mais que só encosta na faixa (11:00 em diante) não corta nada', :aggregate_failures do
      configure('open_days' => [open_day(thursday, '11:00', '12:00')])
      expect(times_on(thursday)).to eq(%w[08:30 08:45 09:00 09:15 09:30 09:45 10:00 10:15 10:30 10:45 11:00 11:15 11:30 11:45])
      expect(described_class.day_loads(account, thursday).map { |l| [l[:start], l[:end]] }).to eq([%w[08:30 11:00], %w[11:00 12:00]])
    end

    it 'dia aberto de OUTRO médico ou em OUTRA unidade não mexe na faixa da semana', :aggregate_failures do
      configure('open_days' => [
                  open_day(thursday, '09:00', '10:00', doctor: 'Dr. Henrique Gemelli'),
                  open_day(thursday, '09:00', '10:00', unit: 'tatuape')
                ])
      slots = described_class.free_slots_on(account, thursday)
      gustavo_paulista = slots.select { |s| s[:doctor] == 'Dr. Gustavo Bittar' && s[:unit] == 'paulista' }.map { |s| s[:time] }
      expect(gustavo_paulista).to eq(%w[08:30 08:45 09:00 09:15 09:30 09:45 10:00 10:15 10:30 10:45])
      expect(slots.count { |s| s[:doctor] == 'Dr. Henrique Gemelli' }).to eq(4)
      expect(slots.count { |s| s[:unit] == 'tatuape' }).to eq(4)
    end
  end
end
