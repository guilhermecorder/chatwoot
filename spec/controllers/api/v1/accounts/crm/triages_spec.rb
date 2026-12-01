require 'rails_helper'

# 🚦 item 439: Conversas 2.0 — a triagem pela API (tela, lista filtrada e "Visto")
RSpec.describe 'CRM triage', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Guilherme') }
  let(:agent_user) { create(:user, account: account, role: :agent, name: 'Vaneide') }
  let(:inbox) { create(:inbox, account: account, name: 'GOOGLE') }
  let(:base) { "/api/v1/accounts/#{account.id}/crm/triage" }
  let!(:settings) do
    CrmSetting.create!(account: account, ai_config: { 'agents' => { 'atendente_agendamento' => { 'enabled' => true, 'inbox_ids' => [inbox.id] } } })
  end

  before { Rails.cache.clear }

  def waiting_conversation(minutes_ago = 30)
    contact = create(:contact, account: account, name: 'Ana Souza', phone_number: "+55119#{rand(10_000_000..99_999_999)}")
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
    watch_talk(conversation, [[:paciente, 'Quero agendar a avaliação', minutes_ago]])
    conversation
  end

  def perms!(tree)
    settings.update!(agent_permissions: { 'tree' => { agent_user.id.to_s => tree } })
  end

  # ajuste 442: a lista não tem período; os números seguem a régua (só CEVICO)
  it 'GET sem parte devolve a LISTA, sem período (o preset é ignorado)', :aggregate_failures do
    conversation = waiting_conversation

    get base, params: { preset: 'today' }, headers: admin.create_new_auth_token
    expect(response).to have_http_status(:ok)
    body = response.parsed_body
    expect(body.keys).to contain_exactly('modo', 'janela', 'gerado_em', 'total', 'filas', 'etapas', 'rows', 'config')
    expect(body['modo']).to eq('lista')
    expect(body['janela']['dias']).to eq(31)
    expect(body['total']).to eq(1)
    expect(body['filas'].pluck('key')).to eq(%w[sem_atendimento para_voce ia_cuidando follow_up encerrada agendou])
    expect(body['etapas'].pluck('key')).to eq(%w[novo_contato orcamento agendou])
    expect(body['config'].keys).to contain_exactly('ia_ligada', 'vigia', 'radar')
    expect(body['rows'].first).to include('conversation_id' => conversation.display_id, 'fila' => 'sem_atendimento', 'status' => 'aberto',
                                          'name' => 'Ana Souza', 'inbox' => 'GOOGLE', 'rotulo' => 'Ninguém respondeu')
  end

  it 'GET parte=numeros devolve os números no período da régua (inválido cai em 7 dias)', :aggregate_failures do
    waiting_conversation

    get base, params: { parte: 'numeros', preset: 'year' }, headers: admin.create_new_auth_token
    expect(response).to have_http_status(:ok)
    body = response.parsed_body
    expect(body.keys).to contain_exactly('modo', 'periodo', 'gerado_em', 'total', 'fora', 'resumo', 'agendaram', 'filas', 'etapas', 'config')
    expect(body['modo']).to eq('numeros')
    expect(body['periodo']['preset']).to eq('year')
    expect(body['total']).to eq(1)
    expect(body['resumo'].keys).to contain_exactly('atendidas', 'esperando', 'sem_atendimento', 'pct_atendido', 'so_ia', 'com_pessoa', 'pct_so_ia')
    expect(body['agendaram'].keys).to contain_exactly('total', 'so_ia', 'com_pessoa', 'pct_so_ia')

    get base, params: { parte: 'numeros', preset: 'semana_que_vem' }, headers: admin.create_new_auth_token
    expect(response.parsed_body['periodo']['preset']).to eq('last7')

    get base, params: { parte: 'numeros', preset: 'custom', from: 3.days.ago.to_date.iso8601, to: Time.zone.today.iso8601 },
              headers: admin.create_new_auth_token
    expect(response.parsed_body['periodo']['preset']).to eq('custom')
    expect(response.parsed_body['total']).to eq(1)
  end

  it 'lista filtrada por fila, com o total', :aggregate_failures do
    waiting_conversation
    waiting_conversation(60)

    get "#{base}/rows", params: { fila: 'sem_atendimento', limit: 1 }, headers: admin.create_new_auth_token
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['total']).to eq(2)
    expect(response.parsed_body['rows'].size).to eq(1)

    get "#{base}/rows", params: { fila: 'agendou' }, headers: admin.create_new_auth_token
    expect(response.parsed_body).to eq('rows' => [], 'total' => 0)
  end

  it '"Visto" grava quem marcou e devolve a linha; situação inválida é recusada', :aggregate_failures do
    conversation = waiting_conversation

    post "#{base}/mark", params: { conversation_id: conversation.display_id, status: 'visto' }, headers: agent_user.create_new_auth_token
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('conversation_id' => conversation.display_id, 'status' => 'visto', 'visto_por' => 'Vaneide')

    get base, headers: agent_user.create_new_auth_token
    expect(response.parsed_body['rows'].first['status']).to eq('visto') # o cache da conta foi apagado

    post "#{base}/mark", params: { conversation_id: conversation.display_id, status: 'descartado' }, headers: agent_user.create_new_auth_token
    expect(response).to have_http_status(:unprocessable_entity)
  end

  # 🤖 retorno dele de 30/11: a IA no atendimento
  it 'GET ia devolve os quatro blocos, o anterior e a série (régua, 30 dias e de/até)', :aggregate_failures do
    waiting_conversation

    get "#{base}/ia", params: { preset: 'last30' }, headers: admin.create_new_auth_token
    expect(response).to have_http_status(:ok)
    body = response.parsed_body
    expect(body.keys).to contain_exactly('periodo', 'gerado_em', 'cuidou', 'acertou', 'agendamentos', 'mensagens', 'serie')
    expect(body['periodo']['dias']).to eq(30)
    expect(body['cuidou'].keys).to contain_exactly('atual', 'anterior')
    expect(body['cuidou']['atual'].keys).to contain_exactly('respondidas', 'so_ia', 'ia_pessoa', 'so_pessoa', 'pct_so_ia')
    expect(body['acertou'].keys).to contain_exactly('atual', 'anterior', 'definicao')
    expect(body['agendamentos']['atual'].keys).to contain_exactly('total', 'ia', 'equipe', 'so_ia_sem_pessoa', 'pct_ia')
    expect(body['mensagens']['atual'].keys).to contain_exactly('total', 'agendamento', 'outro', 'pct_agendamento', 'atendentes')
    expect(body['mensagens']['anterior']).not_to have_key('atendentes')
    expect(body['serie'].size).to eq(30)

    get "#{base}/ia", params: { from: 3.days.ago.to_date.iso8601, to: Time.zone.today.iso8601 }, headers: admin.create_new_auth_token
    expect(response.parsed_body['periodo']['dias']).to be_between(3, 5)

    get "#{base}/ia", params: { preset: 'year' }, headers: admin.create_new_auth_token
    expect(response.parsed_body['periodo']['dias']).to be <= 92 # a régua inteira vale; mais de 92 dias é cortado

    get "#{base}/ia", params: { preset: 'custom', from: 3.days.ago.to_date.iso8601, to: Time.zone.today.iso8601 },
                      headers: admin.create_new_auth_token
    expect(response.parsed_body['periodo']['dias']).to be_between(3, 5)

    get "#{base}/ia", params: { preset: 'semana_que_vem' }, headers: admin.create_new_auth_token
    expect(response.parsed_body['periodo']['dias']).to eq(7) # período inválido cai em 7 dias
  end

  it 'GET ia: quem não tem Conversas não vê; quem só vê, vê', :aggregate_failures do
    perms!('conversas' => 'none')
    get "#{base}/ia", headers: agent_user.create_new_auth_token
    expect(response).to have_http_status(:forbidden)

    perms!('conversas' => 'view')
    get "#{base}/ia", headers: agent_user.create_new_auth_token
    expect(response).to have_http_status(:ok)
  end

  it 'quem não tem Conversas não vê; quem só vê não marca', :aggregate_failures do
    conversation = waiting_conversation

    perms!('conversas' => 'none')
    get base, headers: agent_user.create_new_auth_token
    expect(response).to have_http_status(:forbidden)

    perms!('conversas' => 'view')
    get base, headers: agent_user.create_new_auth_token
    expect(response).to have_http_status(:ok)
    get "#{base}/rows", headers: agent_user.create_new_auth_token
    expect(response).to have_http_status(:ok)
    post "#{base}/mark", params: { conversation_id: conversation.display_id, status: 'visto' }, headers: agent_user.create_new_auth_token
    expect(response).to have_http_status(:forbidden)
  end
end
