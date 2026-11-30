require 'rails_helper'

# 🌡️ item 438: temperatura dos casos do "Quase agendou" (quente → frio). Regra
# pelo motivo e pelo tempo parado; a leitura recente do radar (IA) manda, mas
# caso parado há 72 h ou mais nunca é quente.
RSpec.describe Crm::SchedulingWatch::Temperature do
  let(:now) { Time.zone.parse('2026-11-30 14:05:00') }

  def stamp(motivo, hours_ago)
    { 'motivo' => motivo, 'desde' => (now - hours_ago.hours).utc.iso8601, 'detectado_at' => now.utc.iso8601 }
  end

  def temp(motivo, hours_ago, radar: nil)
    described_class.of(stamp: stamp(motivo, hours_ago), radar: radar, now: now)
  end

  def radar(temperatura, read_hours_ago: 1, motivo: '')
    { 'veredito' => 'retomar', 'lido_at' => (now - read_hours_ago.hours).utc.iso8601,
      'detalhe' => { 'temperatura' => temperatura, 'motivo' => motivo } }
  end

  describe 'pela regra' do
    it 'motivos quentes por natureza: quente até 24 h, morno até 72 h, depois frio', :aggregate_failures do
      %w[reservou_sem_gravar a_um_passo agendar_agora horario_recusado pediu_humano].each do |motivo|
        expect(temp(motivo, 2)[:temperatura]).to eq('quente'), motivo
        expect(temp(motivo, 23.9)[:temperatura]).to eq('quente'), motivo
        expect(temp(motivo, 24)[:temperatura]).to eq('morno'), motivo
        expect(temp(motivo, 71.9)[:temperatura]).to eq('morno'), motivo
        expect(temp(motivo, 72)[:temperatura]).to eq('frio'), motivo
      end
      expect(temp('a_um_passo', 2)).to eq(temperatura: 'quente', motivo: 'Escolheu horário há 2 h', fonte: 'regra')
    end

    it 'sem resposta: quente até 6 h, morno até 48 h, depois frio', :aggregate_failures do
      expect(temp('sem_resposta', 5)).to eq(temperatura: 'quente', motivo: 'Esperando resposta há 5 h', fonte: 'regra')
      expect(temp('sem_resposta', 6)[:temperatura]).to eq('morno')
      expect(temp('sem_resposta', 47.9)[:temperatura]).to eq('morno')
      expect(temp('sem_resposta', 48)[:temperatura]).to eq('frio')
    end

    it 'os demais motivos (e motivo desconhecido): morno até 48 h, depois frio; nunca quentes', :aggregate_failures do
      %w[retomar negado nao_atende equipe inventado].each do |motivo|
        expect(temp(motivo, 0.5)[:temperatura]).to eq('morno'), motivo
        expect(temp(motivo, 47.9)[:temperatura]).to eq('morno'), motivo
        expect(temp(motivo, 48)[:temperatura]).to eq('frio'), motivo
      end
      expect(temp('retomar', 96)).to eq(temperatura: 'frio', motivo: 'Parado há 4 dias', fonte: 'regra')
    end

    it 'o motivo diz o tempo em minutos, horas ou dias', :aggregate_failures do
      expect(temp('sem_resposta', 35.0 / 60)[:motivo]).to eq('Esperando resposta há 35 min')
      expect(temp('horario_recusado', 30)[:motivo]).to eq('Horário recusado há 30 h')
      expect(temp('pediu_humano', 50)[:motivo]).to eq('Pediu uma pessoa há 2 dias')
      expect(temp('reservou_sem_gravar', 1)[:motivo]).to eq('Reserva prometida há 1 h')
    end

    it 'sem "desde" usa "detectado_at"; sem nenhum dos dois (ou lixo) conta como agora', :aggregate_failures do
      only_detected = { 'motivo' => 'sem_resposta', 'detectado_at' => (now - 10.hours).utc.iso8601 }
      expect(described_class.of(stamp: only_detected, now: now)[:temperatura]).to eq('morno')
      garbage = { 'motivo' => 'sem_resposta', 'desde' => 'ontem à tarde', 'detectado_at' => '2026-99-99' }
      expect(described_class.of(stamp: garbage, now: now)).to eq(temperatura: 'quente', motivo: 'Esperando resposta há 0 min', fonte: 'regra')
      expect(described_class.of(stamp: nil, now: now)).to include(temperatura: 'morno', fonte: 'regra')
      expect(described_class.of(stamp: 'texto', radar: 'texto', now: now)).to include(fonte: 'regra')
    end
  end

  describe 'pela leitura da IA (radar)' do
    it 'leitura de menos de 24 h manda, com o motivo curto da IA ou "Leitura da IA"', :aggregate_failures do
      expect(temp('retomar', 30, radar: radar('quente'))).to eq(temperatura: 'quente', motivo: 'Leitura da IA', fonte: 'ia')
      expect(temp('a_um_passo', 1, radar: radar('frio', motivo: 'Já operou em outro lugar')))
        .to eq(temperatura: 'frio', motivo: 'Já operou em outro lugar', fonte: 'ia')
      long = 'Perguntou sobre convênio, reembolso e nota fiscal e ninguém respondeu ainda nesta conversa'
      expect(temp('equipe', 1, radar: radar('morno', motivo: long))[:motivo]).to eq('Leitura da IA')
    end

    it 'leitura velha (24 h ou mais) ou temperatura fora das três opções: volta a regra', :aggregate_failures do
      expect(temp('a_um_passo', 2, radar: radar('frio', read_hours_ago: 24))).to include(temperatura: 'quente', fonte: 'regra')
      expect(temp('a_um_passo', 2, radar: radar('fervendo'))).to include(temperatura: 'quente', fonte: 'regra')
      expect(temp('a_um_passo', 2, radar: radar(nil))).to include(fonte: 'regra')
      expect(temp('a_um_passo', 2, radar: radar('frio').merge('lido_at' => nil))).to include(fonte: 'regra')
      expect(temp('a_um_passo', 2, radar: { 'lido_at' => now.utc.iso8601, 'detalhe' => 'quente' })).to include(fonte: 'regra')
      expect(temp('a_um_passo', 2, radar: {})).to include(fonte: 'regra')
    end

    it 'caso parado há 72 h ou mais nunca é quente, nem pela IA', :aggregate_failures do
      expect(temp('retomar', 71, radar: radar('quente'))).to include(temperatura: 'quente', fonte: 'ia')
      expect(temp('retomar', 72, radar: radar('quente'))).to include(temperatura: 'morno', fonte: 'ia')
      expect(temp('retomar', 100, radar: radar('frio'))).to include(temperatura: 'frio', fonte: 'ia')
    end
  end
end
