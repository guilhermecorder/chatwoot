# 📡 item 434: ajudantes dos testes do radar do agendamento
module CrmSchedulingRadarHelpers
  # veredito já conferido (o que Crm::SchedulingRadar::Reader#call devolve)
  def radar_verdict(veredito, extra = {})
    { 'veredito' => veredito, 'leitura' => "Leitura de teste (#{veredito}).", 'confianca' => 'alta', 'retomar_de' => '', 'motivo' => '',
      'custo' => 0.0004, 'modelo' => 'gpt-6-luna' }.merge(extra.stringify_keys)
  end

  # a IA do radar é simulada: { 'trecho da conversa' => veredito }. Conversa sem
  # trecho conhecido falha o teste (nenhuma leitura passa sem a gente ver).
  def radar_reads(map)
    @radar_reader_calls = []
    allow(Crm::SchedulingRadar::Reader).to receive(:new) do |**args|
      key = map.keys.find { |text| args[:transcript].include?(text) }
      raise "leitura do radar sem veredito simulado:\n#{args[:transcript]}" if key.nil?

      @radar_reader_calls << key
      result = map[key]
      instance_double(Crm::SchedulingRadar::Reader, call: result.respond_to?(:call) ? result.call : result)
    end
  end

  def radar_reader_calls
    @radar_reader_calls || []
  end

  def radar_stamp(conversation)
    Crm::SchedulingRadar.stamp(conversation.reload)
  end

  def followup_reading(conversation)
    Crm::FollowupClosure.stored(conversation.reload)
  end
end

RSpec.configure { |config| config.include CrmSchedulingRadarHelpers }
