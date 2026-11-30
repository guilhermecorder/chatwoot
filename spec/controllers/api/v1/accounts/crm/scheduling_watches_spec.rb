require 'rails_helper'

# 🔎 item 433: a lista "Quase agendou" e a configuração do vigia do agendamento
RSpec.describe 'CRM scheduling watch', type: :request do
  include ActiveJob::TestHelper

  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Guilherme') }
  let(:agent_user) { create(:user, account: account, role: :agent, name: 'Vaneide') }
  let(:inbox) { create(:inbox, account: account, name: 'GOOGLE') }
  let(:base) { "/api/v1/accounts/#{account.id}/crm/scheduling_watch" }
  let(:headers) { admin.create_new_auth_token }
  let!(:settings) do
    CrmSetting.create!(account: account, ai_config: { 'agents' => { 'atendente_agendamento' => { 'inbox_ids' => [inbox.id] } } })
  end

  def case!(status: 'aberto', acao: 'aguardando', motivo: 'horario_recusado', extra: {})
    contact = create(:contact, account: account, name: 'Ana Souza', phone_number: "+55119#{rand(10_000_000..99_999_999)}")
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
    Crm::SchedulingWatch.write_stamp!(conversation) do |_old|
      { 'motivo' => motivo, 'tipo' => 'sistema', 'resumo' => 'O sistema recusou o horário.', 'status' => status, 'acao' => acao,
        'desde' => 2.hours.ago.utc.iso8601, 'detectado_at' => Time.current.utc.iso8601 }.merge(extra)
    end
    conversation
  end

  it 'mostra a lista com paciente, caixa, motivo, o que o vigia fez e os contadores', :aggregate_failures do
    open_one = case!
    case!(status: 'agendou', acao: 'retomou', extra: { 'retomada_at' => 50.minutes.ago.utc.iso8601 })
    case!(status: 'descartado')

    get base, headers: headers, as: :json
    expect(response).to have_http_status(:ok)
    body = response.parsed_body
    expect(body['config']).to include('enabled' => false, 'mode' => 'lista', 'hours' => 72)
    expect(body['can_configure']).to be(true)
    expect(body['rows'].size).to eq(2) # o descartado sai da lista
    row = body['rows'].find { |r| r['conversation_id'] == open_one.display_id }
    expect(row).to include('name' => 'Ana Souza', 'inbox' => 'GOOGLE', 'rotulo' => 'Horário recusado pelo sistema',
                           'acao_rotulo' => 'Aguardando', 'status' => 'aberto')
    expect(body['counts']).to include('abertos' => 1, 'abertos_hoje' => 1, 'retomados' => 1, 'agendaram_retomada' => 1)
  end

  # 🌡️ item 438: temperatura de cada caso (regra pelo motivo e tempo; a leitura recente do radar manda)
  it 'cada linha traz a temperatura, o motivo e a fonte; os contadores somam só os abertos', :aggregate_failures do
    by_rule = case! # horário recusado há 2 h = quente pela regra
    cold = case!(motivo: 'retomar', extra: { 'desde' => 4.days.ago.utc.iso8601 })
    by_ai = case!(motivo: 'retomar')
    Crm::SchedulingRadar.write_stamp!(by_ai) do |_old|
      { 'veredito' => 'retomar', 'lido_at' => 1.hour.ago.utc.iso8601, 'detalhe' => { 'temperatura' => 'quente', 'motivo' => '' } }
    end
    case!(status: 'visto', motivo: 'a_um_passo') # quente, mas não está aberto: fica fora dos contadores

    get base, headers: headers, as: :json
    expect(response).to have_http_status(:ok)
    rows = response.parsed_body['rows'].index_by { |r| r['conversation_id'] }
    expect(rows[by_rule.display_id]).to include('temperatura' => 'quente', 'temperatura_motivo' => 'Horário recusado há 2 h',
                                                'temperatura_fonte' => 'regra')
    expect(rows[cold.display_id]).to include('temperatura' => 'frio', 'temperatura_motivo' => 'Parado há 4 dias', 'temperatura_fonte' => 'regra')
    expect(rows[by_ai.display_id]).to include('temperatura' => 'quente', 'temperatura_motivo' => 'Leitura da IA', 'temperatura_fonte' => 'ia')
    expect(response.parsed_body['counts']).to include('abertos' => 3, 'quentes' => 2, 'mornos' => 0, 'frios' => 1)
  end

  it 'atendente vê a lista, mas não o telefone das responsáveis; e não configura nem varre', :aggregate_failures do
    Cevico::SettingMerge.merge_key!(settings, :ai_config, 'scheduling_watch') do |cfg|
      cfg.merge('notify' => { 'phases' => { 'agendamento' => { 'name' => 'Vaneide', 'phone' => '+5511900001111', 'enabled' => true } } })
    end
    agent_headers = agent_user.create_new_auth_token

    get base, headers: agent_headers, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['can_configure']).to be(false)
    expect(response.parsed_body.dig('config', 'notify', 'phases', 'agendamento')).to eq('name' => 'Vaneide', 'enabled' => true)

    put base, params: { scheduling_watch: { enabled: true } }, headers: agent_headers, as: :json
    expect(response).to have_http_status(:forbidden)
    post "#{base}/scan", headers: agent_headers, as: :json
    expect(response).to have_http_status(:forbidden)
    expect(Crm::SchedulingWatch.config(settings.reload.ai_config)['enabled']).to be(false)
  end

  it 'administrador liga, escolhe o modo e os limites; valor inválido cai no permitido', :aggregate_failures do
    put base, params: { scheduling_watch: { enabled: true, mode: 'ativo', hours: 48, daily_cap: 500 } }, headers: headers, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['config']).to include('enabled' => true, 'mode' => 'ativo', 'hours' => 48, 'daily_cap' => 100)

    put base, params: { scheduling_watch: { mode: 'lista' } }, headers: headers, as: :json
    saved = settings.reload.ai_config['scheduling_watch']
    expect(saved).to include('enabled' => true, 'mode' => 'lista', 'hours' => 48) # salvar um campo não apaga os outros
    expect(settings.ai_config['agents']).to be_present
  end

  it 'grava o aviso aos pedaços: caixa, modelo, horários e a linha de cada fase', :aggregate_failures do
    put base, params: { scheduling_watch: { notify: { enabled: true, inbox_id: inbox.id, times: ['10:30', '15:00'],
                                                      template_params: { name: 'vigia_aviso', language: 'pt_BR', category: 'UTILITY',
                                                                         processed_params: { body: { '1' => 'x' } } },
                                                      message_preview: 'Oi, {{1}}!' } } }, headers: headers, as: :json
    phase = { agendamento: { name: 'Vaneide', phone: '+55 11 90000-1111' } }
    put base, params: { scheduling_watch: { notify: { phases: phase } } }, headers: headers, as: :json
    switch = { agendamento: { enabled: true }, outra: { name: 'x' } }
    put base, params: { scheduling_watch: { notify: { phases: switch } } }, headers: headers, as: :json

    notify = response.parsed_body.dig('config', 'notify')
    expect(notify).to include('enabled' => true, 'inbox_id' => inbox.id, 'times' => ['10:30', '15:00'], 'message_preview' => 'Oi, {{1}}!')
    expect(notify['template_params']).to eq('name' => 'vigia_aviso', 'language' => 'pt_BR', 'category' => 'UTILITY')
    expect(notify['phases']['agendamento']).to eq('name' => 'Vaneide', 'phone' => '+5511900001111', 'enabled' => true)
    expect(notify['phases'].keys).to eq(%w[agendamento conducao cirurgia])
  end

  it '"Visto" e "Descartar" gravam quem marcou e deixam registro', :aggregate_failures do
    conversation = case!
    post "#{base}/mark", params: { conversation_id: conversation.display_id, status: 'visto' },
                         headers: agent_user.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('status' => 'visto', 'visto_por' => 'Vaneide')

    post "#{base}/mark", params: { conversation_id: conversation.display_id, status: 'descartado' }, headers: headers, as: :json
    expect(Crm::SchedulingWatch.stamp(conversation.reload)).to include('status' => 'descartado', 'visto_por' => 'Guilherme')
    types = settings.reload.ai_config.dig('scheduling_watch_state', 'events').map { |e| e['type'] }
    expect(types).to include('vigia_visto', 'vigia_descartado')
  end

  it 'marcar conversa sem caso (ou situação desconhecida) devolve erro' do
    conversation = create(:conversation, account: account, inbox: inbox)
    post "#{base}/mark", params: { conversation_id: conversation.display_id, status: 'visto' }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it '"Varrer agora" só com o vigia ligado', :aggregate_failures do
    post "#{base}/scan", headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)

    put base, params: { scheduling_watch: { enabled: true } }, headers: headers, as: :json
    expect { post "#{base}/scan", headers: headers, as: :json }.to have_enqueued_job(Crm::SchedulingWatchJob).with(account.id)
  end

  # 📡 item 434: o radar do agendamento na mesma tela
  describe 'radar do agendamento' do
    it 'devolve a configuração (desligado, em sombra), as colunas e o estado do modelo por caixa', :aggregate_failures do
      get base, headers: headers, as: :json
      radar = response.parsed_body['radar']
      expect(radar['config']).to include('enabled' => false, 'mode' => 'sombra', 'times' => %w[08:00 11:00 14:00 18:00])
      expect(radar['vereditos'].keys).to eq(%w[agendar_agora retomar equipe encerrar adiou nada])
      expect(radar['rows']).to be_nil # as leituras só vêm com ?audit=1
      expect(radar['passes']).to eq([])
      expect(radar.keys).to include('stages', 'inboxes', 'agent_live')
    end

    it 'só administrador liga ou muda; valor fora da faixa cai no padrão; não mexe na configuração do vigia', :aggregate_failures do
      put base, params: { scheduling_radar: { enabled: true } }, headers: agent_user.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unauthorized).or have_http_status(:forbidden)

      put base, params: { scheduling_watch: { enabled: true, mode: 'lista' } }, headers: headers, as: :json
      put base, params: { scheduling_radar: { enabled: true, mode: 'ativo', times: ['9:00', '25:00'], days: 500, segredo: 'x' } },
                headers: headers, as: :json
      expect(response).to have_http_status(:ok)
      saved = settings.reload.ai_config
      expect(saved['scheduling_radar']).to include('enabled' => true, 'mode' => 'ativo', 'times' => ['09:00'], 'days' => 30)
      expect(saved['scheduling_radar']).not_to have_key('segredo')
      expect(saved['scheduling_watch']).to include('enabled' => true, 'mode' => 'lista')
    end

    it 'com ?audit=1 devolve as leituras da IA (o que leu, decidiu e fez) e o placar das passadas', :aggregate_failures do
      conversation = create(:conversation, account: account, inbox: inbox, contact: create(:contact, account: account, name: 'Ana Souza'))
      Crm::SchedulingRadar.write_stamp!(conversation) do |_old|
        { 'fp' => '1:2', 'veredito' => 'retomar', 'leitura' => 'Recebeu duas opções e não respondeu.', 'lido_at' => Time.current.utc.iso8601,
          'passada' => '2026-11-30 11:00', 'modo' => 'sombra', 'acao' => 'retomou', 'feito' => false, 'custo' => 0.0004 }
      end
      Cevico::SettingMerge.merge_key!(settings, :ai_config, 'scheduling_radar_state') do |_state|
        { 'passes' => { '2026-11-30 11:00' => { 'status' => 'ok', 'mode' => 'sombra', 'lidas' => 1, 'started_at' => Time.current.utc.iso8601 } } }
      end

      get "#{base}?audit=1", headers: headers, as: :json
      radar = response.parsed_body['radar']
      expect(radar['rows'].first).to include('name' => 'Ana Souza', 'veredito' => 'retomar', 'rotulo' => 'Parou no meio do agendamento',
                                             'acao_rotulo' => 'Devolveu ao Atendente para retomar', 'feito' => false, 'modo' => 'sombra')
      expect(radar['passes'].first).to include('slot' => '2026-11-30 11:00', 'lidas' => 1)
    end

    it '"Passar agora" só com o radar ligado e só para administrador', :aggregate_failures do
      post "#{base}/radar_pass", headers: headers, as: :json
      expect(response).to have_http_status(:unprocessable_entity)

      put base, params: { scheduling_radar: { enabled: true } }, headers: headers, as: :json
      expect { post "#{base}/radar_pass", headers: headers, as: :json }
        .to have_enqueued_job(Crm::SchedulingRadarJob).with(account.id, a_string_ending_with('manual'))
      post "#{base}/radar_pass", headers: agent_user.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unauthorized).or have_http_status(:forbidden)
    end
  end
end
