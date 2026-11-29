require 'rails_helper'

# rubocop:disable RSpec/MultipleDescribes -- serviço, quem vê o aviso e o relógio: um arquivo só do item 427

# 📡 Item 427: Radar da Jornada — o segundo Radar de Oportunidades (consulta
# marcada → pós-op), com interruptor, vigias e memória próprios, avisando na
# MESMA lista do Meu Painel. A mesma coluna em duas vigias avisa as duas pessoas.
RSpec.describe Crm::JourneyRadarService do
  let(:account) { create(:account) }
  let(:natalia) { create(:user, account: account, name: 'Natália') }
  let(:vaneide) { create(:user, account: account, name: 'Vaneide') }
  let(:elizangela) { create(:user, account: account, name: 'Elizângela') }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account, name: 'Maria Silva', phone_number: '+5511999990000') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:watchers) do
    [{ 'stage_id' => 3, 'user_id' => natalia.id, 'lookback_hours' => 24 },
     { 'stage_id' => 3, 'user_id' => vaneide.id, 'lookback_hours' => 24 },
     { 'stage_id' => 43, 'user_id' => elizangela.id, 'lookback_hours' => 48 }]
  end
  let(:ai_config) do
    { 'api_key' => 'sk-teste',
      'agents' => { 'journey_radar' => { 'enabled' => true, 'watchers' => watchers },
                    'opportunity' => { 'enabled' => true, 'watchers' => [{ 'stage_id' => 1 }] } },
      'opportunity_state' => { 'alerts' => [], 'checked' => { '999' => Time.current.iso8601 },
                               'last_run' => { 'mode' => 'auto', 'candidates' => 9 } } }
  end
  let!(:settings) { CrmSetting.create!(account: account, ai_config: ai_config) }
  let(:service) { described_class.new(account: account) }

  def saved_state
    settings.reload.ai_config['opportunity_state']
  end

  before do
    conversation.update!(waiting_since: 30.minutes.ago, status: :open)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming,
                     content: 'posso remarcar a consulta?')
    allow(service).to receive(:candidate_conversations) do |watcher|
      watcher[:stage_id] == 3 ? [conversation] : []
    end
    allow(service).to receive(:analyze).and_return(
      { 'oportunidade' => true, 'motivo' => 'Pediu para remarcar', 'acao' => 'Ofereça duas datas' }
    )
  end

  it 'avisa as DUAS pessoas da mesma coluna, marcado como Radar da Jornada', :aggregate_failures do
    result = service.call

    expect(result[:new]).to eq(1)
    alert = saved_state['alerts'].last
    expect(alert['radar']).to eq('jornada')
    expect(alert['user_ids']).to contain_exactly(natalia.id, vaneide.id)
    expect(alert['user_id']).to eq(natalia.id)
    expect(alert['user_name']).to eq("#{natalia.available_name} e #{vaneide.available_name}")
    expect(alert['conversation_id']).to eq(conversation.display_id)
  end

  it 'guarda a própria memória e a própria rodada, sem mexer nas do Radar da entrada', :aggregate_failures do
    service.call

    state = saved_state
    expect(state['journey_checked'].keys).to eq([conversation.display_id.to_s])
    expect(state['checked'].keys).to eq(['999'])
    expect(state['journey_last_run']).to include('analyzed' => 1, 'new_alerts' => 1)
    expect(state['journey_last_run_at']).to be_present
    expect(state['last_run']).to eq({ 'mode' => 'auto', 'candidates' => 9 })
  end

  it 'não roda com o interruptor desligado, mesmo com o Radar da entrada ligado' do
    ai_config['agents']['journey_radar']['enabled'] = false
    settings.update!(ai_config: ai_config)

    expect(described_class.new(account: account).call).to eq({ skipped: 'pausado' })
  end

  it 'usa o prompt e o modelo recomendado próprios', :aggregate_failures do
    expect(service.send(:system_prompt)).to include('Radar da Jornada')
    expect(service.send(:model)).to eq('claude-haiku-4-5')
    expect(service.send(:wait_minutes)).to eq(15)
  end

  it 'uma pessoa só na coluna = aviso só para ela, sem lista de pessoas', :aggregate_failures do
    allow(service).to receive(:candidate_conversations) do |watcher|
      watcher[:stage_id] == 43 ? [conversation] : []
    end

    service.call

    alert = saved_state['alerts'].last
    expect(alert['user_id']).to eq(elizangela.id)
    expect(alert).not_to have_key('user_ids')
    expect(alert).not_to have_key('backup_user_id')
  end

  it 'vigia com "passa para": o aviso nasce da Natália com a Vaneide de reserva e o prazo marcado', :aggregate_failures do
    ai_config['agents']['journey_radar']['watchers'] = [
      { 'stage_id' => 3, 'user_id' => natalia.id, 'lookback_hours' => 24,
        'backup_user_id' => vaneide.id, 'backup_after_minutes' => 30 }
    ]
    settings.update!(ai_config: ai_config)
    radar = described_class.new(account: account)
    allow(radar).to receive(:candidate_conversations).and_return([conversation])
    allow(radar).to receive(:analyze).and_return({ 'oportunidade' => true, 'motivo' => 'Quer remarcar', 'acao' => 'Ofereça datas' })

    freeze_time do
      radar.call

      alert = saved_state['alerts'].last
      expect(alert['user_id']).to eq(natalia.id)
      expect(alert['backup_user_id']).to eq(vaneide.id)
      expect(alert['backup_user_name']).to eq(vaneide.available_name)
      expect(Time.zone.parse(alert['escalate_at'])).to eq(30.minutes.from_now)
    end
  end
end

RSpec.describe Crm::OpportunityRadarService do
  let(:account) { create(:account) }
  let(:vaneide) { create(:user, account: account, name: 'Vaneide') }
  let(:inbox) { create(:inbox, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let!(:settings) do
    CrmSetting.create!(account: account, ai_config: {
                         'api_key' => 'sk-teste',
                         'agents' => { 'opportunity' => { 'enabled' => true,
                                                          'watchers' => [{ 'stage_id' => 1, 'user_id' => vaneide.id }] } }
                       })
  end
  let(:service) { described_class.new(account: account) }

  it 'o Radar da entrada continua igual: sem marca de radar e sem lista de pessoas', :aggregate_failures do
    conversation.update!(waiting_since: 30.minutes.ago, status: :open)
    allow(service).to receive_messages(candidate_conversations: [conversation],
                                       analyze: { 'oportunidade' => true, 'motivo' => 'Quer agendar', 'acao' => 'Ofereça horários' })

    service.call

    state = settings.reload.ai_config['opportunity_state']
    alert = state['alerts'].last
    expect(alert).not_to have_key('radar')
    expect(alert).not_to have_key('user_ids')
    expect(alert['user_id']).to eq(vaneide.id)
    expect(alert['user_name']).to eq(vaneide.available_name)
    expect(state['checked'].keys).to eq([conversation.display_id.to_s])
    expect(state['last_run_at']).to be_present
    expect(state).not_to have_key('journey_last_run')
  end
end

RSpec.describe Crm::RadarAudience do
  let(:both) { { 'user_id' => 7, 'user_ids' => [7, 9], 'radar' => 'jornada' } }
  let(:single) { { 'user_id' => 7 } }
  let(:everyone) { { 'user_id' => nil } }

  it 'mostra o aviso de duas pessoas para cada uma delas, e não para uma terceira', :aggregate_failures do
    expect(described_class.for_user?(both, 7)).to be(true)
    expect(described_class.for_user?(both, 9)).to be(true)
    expect(described_class.visible_to?(both, 5)).to be(false)
  end

  it 'aviso de uma pessoa e aviso geral continuam como antes', :aggregate_failures do
    expect(described_class.visible_to?(single, 7)).to be(true)
    expect(described_class.visible_to?(single, 9)).to be(false)
    expect(described_class.targeted?(everyone)).to be(false)
    expect(described_class.visible_to?(everyone, 9)).to be(true)
  end

  describe '"passa para" depois do prazo sem resposta' do
    let(:alert) do
      { 'user_id' => 7, 'user_name' => 'Natália', 'backup_user_id' => 9, 'backup_user_name' => 'Vaneide',
        'escalate_at' => 30.minutes.from_now.iso8601, 'radar' => 'jornada' }
    end

    it 'antes do prazo o aviso é só da Natália', :aggregate_failures do
      expect(described_class.for_user?(alert, 7)).to be(true)
      expect(described_class.for_user?(alert, 9)).to be(false)
      expect(described_class.present(alert)).to eq(alert)
    end

    it 'depois do prazo passa para a Vaneide e mostra de quem veio', :aggregate_failures do
      later = 31.minutes.from_now

      expect(described_class.for_user?(alert, 9, later)).to be(true)
      expect(described_class.for_user?(alert, 7, later)).to be(false)
      shown = described_class.present(alert, later)
      expect(shown['user_id']).to eq(9)
      expect(shown['user_name']).to eq('Vaneide · antes com Natália')
      expect(shown['escalated']).to be(true)
    end
  end

  it 'cada aviso obedece ao interruptor do próprio Radar', :aggregate_failures do
    cfg = { 'agents' => { 'opportunity' => { 'enabled' => false }, 'journey_radar' => { 'enabled' => true } } }

    expect(described_class.radar_enabled?(both, cfg)).to be(true)
    expect(described_class.radar_enabled?(single, cfg)).to be(false)
  end
end

RSpec.describe Crm::OpportunityRadarJob do
  let(:account) { create(:account) }
  let(:radar_service) { instance_double(Crm::OpportunityRadarService, call: {}) }
  let(:journey_service) { instance_double(Crm::JourneyRadarService, call: {}) }

  before do
    allow(Crm::OpportunityRadarService).to receive(:new).and_return(radar_service)
    allow(Crm::JourneyRadarService).to receive(:new).and_return(journey_service)
    allow_any_instance_of(described_class).to receive(:should_run_now?).and_return(true) # rubocop:disable RSpec/AnyInstance
  end

  it 'roda os dois Radares, cada um só com o próprio interruptor ligado', :aggregate_failures do
    CrmSetting.create!(account: account, ai_config: {
                         'agents' => { 'opportunity' => { 'enabled' => false, 'watchers' => [{ 'stage_id' => 1 }] },
                                       'journey_radar' => { 'enabled' => true, 'watchers' => [{ 'stage_id' => 3 }] } }
                       })

    described_class.perform_now

    expect(journey_service).to have_received(:call)
    expect(radar_service).not_to have_received(:call)
  end

  it 'um Radar com erro não impede o outro de rodar', :aggregate_failures do
    CrmSetting.create!(account: account, ai_config: {
                         'agents' => { 'opportunity' => { 'enabled' => true, 'watchers' => [{ 'stage_id' => 1 }] },
                                       'journey_radar' => { 'enabled' => true, 'watchers' => [{ 'stage_id' => 3 }] } }
                       })
    allow(radar_service).to receive(:call).and_raise(StandardError, 'falhou')
    allow(Crm::CronHealth).to receive(:failed!)

    described_class.perform_now

    expect(journey_service).to have_received(:call)
    expect(Crm::CronHealth).to have_received(:failed!).once
  end
end
# rubocop:enable RSpec/MultipleDescribes
