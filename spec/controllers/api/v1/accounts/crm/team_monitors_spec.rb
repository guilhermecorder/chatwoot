require 'rails_helper'

# 🎧 item 455 — a porta do Dashboard dos Agentes 2.0: o mesmo acesso do Dashboard dos Agentes (relatorios.agentes)
# e a marca de presença do dia (1º e último acesso) em toda chamada da tela.
RSpec.describe 'Dashboard dos Agentes 2.0 API', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:url) { "/api/v1/accounts/#{account.id}/crm/team_monitor" }

  before do
    travel_to Time.current.in_time_zone('America/Sao_Paulo').change(hour: 12)
    Rails.cache.clear
    CrmSetting.create!(account: account, agenda_config: {})
  end

  it 'pede login' do
    get url

    expect(response).to have_http_status(:unauthorized)
  end

  it 'devolve a equipe do período para quem vê o relatório', :aggregate_failures do
    get url, params: { preset: 'last7' }, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
    body = response.parsed_body
    expect(body).to include('period' => 'last7', 'hours' => 'seg a sex, 8h às 17h', 'people' => [])
    expect(body['team']).to include('messages' => 0, 'moved' => 0)
    expect(body['days'].size).to eq(7)
  end

  it 'quem não vê o relatório dos agentes não vê esta tela' do
    get url, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:forbidden)
  end

  describe 'período longo ainda não guardado (item 456)' do
    let(:memoria) { ActiveSupport::Cache::MemoryStore.new }

    before { allow(Rails).to receive(:cache).and_return(memoria) }

    it 'responde "calculando" na hora, pede o cálculo uma vez só e depois entrega pronto', :aggregate_failures do
      get url, params: { preset: 'last_month' }, headers: admin.create_new_auth_token, as: :json
      expect(response.parsed_body).to include('calculando' => true, 'period' => 'last_month')
      expect(Crm::TeamMonitorJob).to have_been_enqueued.once

      get url, params: { preset: 'last_month' }, headers: admin.create_new_auth_token, as: :json
      expect(Crm::TeamMonitorJob).to have_been_enqueued.once # já está calculando

      perform_enqueued_jobs
      get url, params: { preset: 'last_month' }, headers: admin.create_new_auth_token, as: :json
      expect(response.parsed_body).to include('period' => 'last_month', 'people' => [])
      expect(response.parsed_body).not_to have_key('calculando')
    end

    it 'o trabalho de fundo deixa prontos mês passado, este mês e últimos 7 dias' do
      Crm::TeamMonitorWarmJob.perform_now

      %w[last_month month last7].each do |preset|
        since, until_at = Crm::TeamMonitorCache.clamp(*Crm::TeamMonitorCache.preset_range(preset))
        expect(Crm::TeamMonitorCache.read(account, since, until_at, false)).to include(:people)
      end
    end
  end

  # 🔧 10/12: na produção WEB e SIDEKIQ são contêineres separados; o guardado precisa estar no Redis que os dois veem
  it 'guarda no Redis compartilhado: o que um processo grava o outro lê, e a trava do cálculo vale uma vez só',
     :aggregate_failures do
    web = Crm::TeamMonitorCache.redis_store
    sidekiq = Crm::TeamMonitorCache.redis_store
    chave = ['cevico_team_monitor_teste', account.id]

    sidekiq.write(chave, { people: [{ id: 1 }] }, expires_in: 1.hour)
    expect(web.read(chave)).to eq(people: [{ id: 1 }])
    expect(web.write([*chave, 'calculando'], true, unless_exist: true, expires_in: 3.minutes)).to be_truthy
    expect(sidekiq.write([*chave, 'calculando'], true, unless_exist: true, expires_in: 3.minutes)).to be_falsey
  ensure
    web&.delete(chave)
    web&.delete([*chave, 'calculando'])
  end

  it 'marca a entrada no sistema do dia (uma linha por pessoa por dia)', :aggregate_failures do
    get url, headers: admin.create_new_auth_token, as: :json
    get url, headers: admin.create_new_auth_token, as: :json

    days = Crm::UserDay.where(account_id: account.id, user_id: admin.id)
    expect(days.count).to eq(1)
    expect(days.first.day).to eq(Time.current.in_time_zone('America/Sao_Paulo').to_date)
  end
end
