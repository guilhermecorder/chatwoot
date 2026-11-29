require 'rails_helper'

# 🧭 12/11/2026 (LIFE): jornada da venda — quem chegou no período, até onde andou, a conversão de
# cada etapa para a seguinte e a quebra por fonte de tráfego.
# ☀️ 16/11/2026: etapas no fluxo da energia solar (novo contato → sondagem → conta → orçamento → crédito →
# proposta → contrato) e período pela régua normal do sistema.
# 🧭 18/11/2026: depois do orçamento são 6 etapas (investimento possível → forma de pagamento → CPF e crédito →
# proposta de fechamento → contrato fechado → instalação realizada); cartão e à vista passam direto pelo crédito.
# 🏠 29/11/2026: "Vistoria agendada" entre a proposta de fechamento e o contrato fechado (11 etapas).
RSpec.describe Crm::QuoteJourney do
  let(:now) { Time.zone.local(2026, 11, 12, 12, 0) }
  let(:account) { create(:account) }
  let!(:admin) { create(:user, account: account, role: :administrator, name: 'Fernando') }
  let(:inbox) { create(:inbox, account: account) }
  let(:pipeline) { Crm::Pipeline.create!(account: account, name: 'Life', position: 0) }
  let!(:stages) do
    ['Novos Contatos', 'Solicitação da Conta', 'Orçamento a fazer', 'Orçamento pronto', 'Orçamento Enviado', 'Sem Interesse',
     'Vistoria Técnica Agendada', 'Vistoria Realizada', 'Negociação', 'Contrato Assinado', 'Instalação',
     'NPS - Indicação - Pós venda'].each_with_index.to_h do |name, i|
      [name,
       Crm::Stage.create!(pipeline: pipeline, name: name,
                          position: i)]
    end
  end

  before { travel_to now }

  # um lead que chegou há `days_ago` dias, com a etiqueta de origem na conversa
  def lead(name, days_ago: 3, origin: nil)
    contact = create(:contact, account: account, name: name, created_at: now - days_ago.days)
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact, created_at: now - days_ago.days)
    conversation.add_labels(["origem-#{origin}"]) if origin
    contact
  end

  def card(contact, *stage_names)
    record = Crm::Contact.create!(contact: contact, pipeline: pipeline, stage: stages[stage_names.first])
    stage_names.drop(1).each { |name| record.update!(stage: stages[name]) }
    record
  end

  def ficha!
    CrmSetting.find_or_create_by!(account: account).update!(ai_config: { 'ficha_cliente' => { 'campos' => [
                                                              { 'chave' => 'conta', 'rotulo' => 'Conta de luz' },
                                                              { 'chave' => 'cidade', 'rotulo' => 'Cidade' },
                                                              { 'chave' => 'forma_pagamento', 'rotulo' => 'Forma de pagamento',
                                                                'etiqueta' => 'quer-fechar' },
                                                              { 'chave' => 'cpf', 'rotulo' => 'CPF do responsável' }
                                                            ] } })
  end

  def journey(days: 30)
    described_class.new(account, since: now - days.days, until_at: now).call
  end

  it 'sem ninguém no período devolve tudo zerado, sem conversão inventada', :aggregate_failures do
    result = journey
    expect(result[:steps].pluck(:count)).to eq([0] * 11)
    expect(result[:steps].pluck(:to_next)).to eq([nil] * 11)
    expect(result[:jumps].pluck(:pct)).to eq([nil, nil])
    expect(result[:sources]).to eq([])
  end

  it 'conta até onde cada pessoa andou no fluxo da energia solar e a conversão de cada etapa', :aggregate_failures do
    ficha!
    enviado = ['Novos Contatos', 'Orçamento Enviado']
    lead('Só chegou')
    card(lead('Em sondagem'), 'Novos Contatos', 'Solicitação da Conta')
    card(lead('Mandou a conta'), 'Novos Contatos', 'Solicitação da Conta', 'Orçamento a fazer')
    card(lead('Recebeu o orçamento'), 'Novos Contatos', 'Solicitação da Conta', 'Orçamento a fazer', 'Orçamento pronto', 'Orçamento Enviado')
    card(lead('Disse que é possível'), *enviado).contact.add_labels(['investimento-possivel'])
    Crm::ClientSummary.write!(card(lead('Vai financiar, falta o CPF'), *enviado).contact, { 'forma_pagamento' => 'financiamento' }, by: 'IA')
    Crm::ClientSummary.write!(card(lead('Vai no cartão'), *enviado).contact, { 'forma_pagamento' => 'cartão de crédito' }, by: 'IA')
    Crm::ClientSummary.write!(card(lead('Financia e mandou o CPF'), *enviado).contact,
                              { 'forma_pagamento' => 'financiamento', 'cpf' => '111.222.333-44' }, by: 'IA')
    card(lead('Recebeu a proposta'), *enviado, 'Negociação')
    card(lead('Fechou'), *enviado, 'Contrato Assinado') # pulou colunas: conta nas anteriores também
    card(lead('Já instalando'), 'Novos Contatos', 'Instalação')
    card(lead('Instalado'), 'Novos Contatos', 'NPS - Indicação - Pós venda')

    result = journey

    expect(result[:steps].pluck(:label)).to eq(['Novos contatos', 'Sondagem', 'Conta para orçamento', 'Orçamento enviado',
                                                'Investimento possível', 'Forma de pagamento', 'CPF e crédito',
                                                'Proposta de fechamento', 'Vistoria agendada', 'Contrato fechado',
                                                'Instalação realizada'])
    expect(result[:steps].pluck(:count)).to eq([12, 11, 10, 9, 8, 7, 6, 4, 3, 3, 1])
    expect(result[:steps].pluck(:to_next)).to eq([92, 91, 90, 89, 88, 86, 67, 75, 100, 33, nil])
    expect(result[:jumps]).to eq([
                                   { from: 'leads', to: 'enviado', from_label: 'Novos contatos', to_label: 'Orçamento enviado', count: 9, pct: 75 },
                                   { from: 'leads', to: 'fechado', from_label: 'Novos contatos', to_label: 'Contrato fechado', count: 3, pct: 25 }
                                 ])
  end

  it 'quem escolheu a forma de pagamento e foi para a coluna da vistoria conta (era o que o painel não registrava)', :aggregate_failures do
    ficha!
    card(lead('Na coluna da vistoria'), 'Novos Contatos', 'Orçamento Enviado', 'Vistoria Técnica Agendada')
    lead('Etiqueta do fechamento posta à mão').add_labels(['proposta-de-fechamento'])
    lead('Contrato pela etiqueta').add_labels(['contrato-fechado'])
    lead('Instalado pela etiqueta').add_labels(['instalacao-realizada'])

    expect(journey[:steps].pluck(:count)).to eq([4, 4, 4, 4, 4, 4, 3, 3, 2, 2, 1])
  end

  # 🏠 29/11 (Guilherme: "a gente agenda a vistoria, mas… não tem nenhum lugar aqui de vistoria agendada")
  describe 'vistoria agendada' do
    def visita!(contact, modality: 'avaliacao', canceled: false)
      account.tasks.create!(title: "Visita técnica: #{contact.name}", creator: admin, assignee: admin, contact: contact,
                            task_type: 'consulta', modality: modality, due_at: now + 2.days,
                            canceled_at: canceled ? now - 1.hour : nil)
    end

    it 'conta o botão (etiqueta), a Visita técnica da Agenda e a coluna Vistoria Realizada', :aggregate_failures do
      ficha!
      card(lead('Proposta, sem vistoria'), 'Novos Contatos', 'Orçamento Enviado', 'Negociação')
      lead('Marcou pelo botão').add_labels(['vistoria-agendada'])
      visita!(lead('Visita na Agenda'))
      card(lead('Vistoria feita'), 'Novos Contatos', 'Orçamento Enviado', 'Vistoria Técnica Agendada', 'Vistoria Realizada')

      expect(journey[:steps].pluck(:count)).to eq([4, 4, 4, 4, 4, 4, 4, 4, 3, 0, 0])
      expect(journey[:steps].find { |st| st[:key] == 'proposta' }[:to_next]).to eq(75)
    end

    it 'não conta a visita desmarcada, o Fechamento da Agenda nem quem só foi para Vistoria Técnica Agendada', :aggregate_failures do
      ficha!
      visita!(lead('Desmarcou'), canceled: true)
      visita!(lead('Fechamento marcado'), modality: 'retorno')
      card(lead('Escolheu a forma de pagamento'), 'Novos Contatos', 'Orçamento Enviado', 'Vistoria Técnica Agendada')

      vistoria = journey[:steps].find { |st| st[:key] == 'vistoria' }
      expect(vistoria[:count]).to eq(0)
      expect(described_class.new(account, since: now - 30.days, until_at: now).people('vistoria')).to eq([])
    end
  end

  it 'vale também o que não passa pelo funil: resumo do cliente, tarefa do atendente, orçamento do Gerador e etiquetas', :aggregate_failures do
    ficha!
    Crm::ClientSummary.write!(lead('Só contou a cidade'), { 'cidade' => 'Piracicaba' }, by: 'Fernando')
    Crm::ClientSummary.write!(lead('Conta anotada no resumo'), { 'conta' => 'R$ 300' }, by: 'Fernando')
    com_tarefa = lead('Tarefa do atendente')
    account.tasks.create!(title: '🙋 Atendimento · Tarefa do atendente — Orçamento: conta recebida', creator: admin, assignee: admin,
                          contact: com_tarefa)
    Crm::Quote.create!(account: account, contact: lead('Orçamento gerado, ainda não enviado'), price: 20_000)
    Crm::Quote.create!(account: account, contact: lead('Orçamento enviado pelo Gerador'), price: 30_000, sent_at: now - 1.hour)
    lead('Etiqueta posta à mão').add_labels(['orcamento-enviado'])
    aprovado = lead('Crédito aprovado, etiqueta na conversa')
    account.conversations.find_by(contact: aprovado).add_labels(['credito-pre-aprovado'])

    expect(journey[:steps].pluck(:count)).to eq([7, 6, 5, 3, 1, 1, 1, 0, 0, 0, 0])
  end

  it 'quebra por fonte de tráfego pela etiqueta de origem da conversa', :aggregate_failures do
    card(lead('Anúncio 1', origin: 'anuncio'), 'Novos Contatos', 'Orçamento Enviado')
    lead('Anúncio 2', origin: 'anuncio')
    card(lead('Site', origin: 'site'), 'Novos Contatos', 'Solicitação da Conta')
    lead('Antigo sem etiqueta')

    sources = journey[:sources]

    expect(sources.pluck(:label)).to eq(['Anúncio', 'Site', 'Sem origem'])
    expect(sources.first).to include(key: 'anuncio', counts: [2, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0], lead_to_sent: 50, lead_to_closed: 0)
    expect(sources.second).to include(counts: [1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0], lead_to_sent: 0)
    expect(sources.sum { |s| s[:counts].first }).to eq(4)
  end

  it 'só entra quem chegou no período escolhido', :aggregate_failures do
    lead('Há 3 dias', days_ago: 3)
    lead('Há 20 dias', days_ago: 20)
    lead('Há 60 dias', days_ago: 60)

    expect(journey(days: 7)[:steps].first[:count]).to eq(1)
    expect(journey(days: 30)[:steps].first[:count]).to eq(2)
    expect(journey(days: 90)[:steps].first[:count]).to eq(3)
    expect(described_class.new(account, since: now - 30.days, until_at: now - 10.days).call[:steps].first[:count]).to eq(1)
  end

  describe '24/11: mini gráfico de cada etapa e a lista de quem está nela' do
    it 'até 31 dias, um ponto por dia, contado pelo dia de chegada', :aggregate_failures do
      lead('Chegou e parou', days_ago: 2)
      card(lead('Recebeu o orçamento', days_ago: 2), 'Novos Contatos', 'Orçamento Enviado')
      card(lead('Mandou a conta', days_ago: 0), 'Novos Contatos', 'Orçamento a fazer')

      sp = now.in_time_zone('America/Sao_Paulo') # o painel manda o período no fuso de São Paulo
      series = described_class.new(account, since: (sp - 6.days).beginning_of_day, until_at: sp).call[:series]
      expect(series[:granularity]).to eq('day')
      expect(series[:labels].size).to eq(7)
      expect(series[:values]['leads']).to eq([0, 0, 0, 0, 2, 0, 1])
      expect(series[:values]['enviado']).to eq([0, 0, 0, 0, 1, 0, 0])
      expect(series[:values]['conta']).to eq([0, 0, 0, 0, 1, 0, 1])
    end

    it 'hoje: o gráfico mostra os 7 dias que terminam hoje' do
      lead('Ontem', days_ago: 1)
      journey = described_class.new(account, since: now.beginning_of_day, until_at: now)
      series = journey.call(series_since: (now - 6.days).beginning_of_day, series_until: now)[:series]
      expect(series[:values]['leads'].sum).to eq(1)
    end

    it 'acima de 120 dias, um ponto por mês' do
      expect(described_class.new(account, since: now.beginning_of_year, until_at: now).call[:series][:granularity]).to eq('month')
    end

    it 'lista quem alcançou a etapa, com a conversa e se parou ali', :aggregate_failures do
      parou = lead('Parou no orçamento', origin: 'anuncio')
      card(parou, 'Novos Contatos', 'Orçamento Enviado')
      foi = card(lead('Foi além'), 'Novos Contatos', 'Orçamento Enviado', 'Negociação').contact
      lead('Só chegou')

      people = described_class.new(account, since: now - 30.days, until_at: now).people('enviado')
      expect(people.pluck(:name)).to contain_exactly('Parou no orçamento', 'Foi além')
      row = people.find { |p| p[:name] == 'Parou no orçamento' }
      expect(row).to include(parou: true, origin: 'Anúncio', meta: 'Orçamento Enviado',
                             conversation_id: parou.conversations.first.display_id)
      expect(people.find { |p| p[:contact_id] == foi.id }).to include(parou: false, etapa: 'Proposta de fechamento')
      expect(described_class.new(account, since: now - 30.days, until_at: now).people('nao_existe')).to eq([])
    end
  end

  # 27/11: o "R$" do exemplo levava o cartão para "Orçamento a fazer" sem conta; a correção devolveu o cartão, mas a
  # passagem ficou no histórico. Conta e sondagem contam quem ESTÁ na coluna ou tem o dado anotado.
  it 'passagem falsa pela coluna da conta (cartão devolvido) não conta como conta recebida', :aggregate_failures do
    voltou = lead('Kelli')
    card(voltou, 'Novos Contatos', 'Orçamento a fazer', 'Solicitação da Conta')
    andou = lead('Rui')
    card(andou, 'Novos Contatos', 'Orçamento a fazer', 'Orçamento Enviado')

    steps = described_class.new(account, since: now - 7.days, until_at: now).call[:steps].to_h { |st| [st[:key], st[:count]] }
    expect(steps['conta']).to eq(1)    # só o Rui (andou até o orçamento)
    expect(steps['sondagem']).to eq(2) # a Kelli está em Solicitação da Conta
  end
end
