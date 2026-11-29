require 'rails_helper'

# 📊 27/11/2026 (LIFE): custos e retorno no Meu Painel — custos lançados (rateados) × medidos, retorno das vendas,
# ROAS, custo por etapa e tempos; e a equipe no horário comercial (só mensagem escrita por gente).
RSpec.describe Crm::SalesEconomics do
  let(:tz) { ActiveSupport::TimeZone['America/Sao_Paulo'] }
  let(:now) { tz.parse('2026-11-27 17:00') } # sexta
  let(:account) { create(:account) }
  let!(:fernando) { create(:user, account: account, role: :administrator, name: 'Fernando Srair') }
  let(:inbox) { create(:inbox, account: account) }
  let(:pipeline) { Crm::Pipeline.create!(account: account, name: 'Life', position: 0) }
  let!(:stages) do
    ['Novos Contatos', 'Solicitação da Conta', 'Orçamento a fazer', 'Orçamento Enviado', 'Negociação',
     'Contrato Assinado'].each_with_index.to_h { |name, i| [name, Crm::Stage.create!(pipeline: pipeline, name: name, position: i)] }
  end
  let(:costs) { Crm::SalesCosts.new(account) }

  before do
    travel_to now
    allow(Crm::UsdRateService).to receive_messages(rates_for: {}, last_known: { rate: 5.0 })
  end

  def report(since: tz.parse('2026-11-01 00:00'), until_at: now)
    described_class.new(account, since: since, until_at: until_at).call
  end

  describe 'custos' do
    it 'rateia o lançado pelos dias e o lançado vence o medido', :aggregate_failures do
      costs.create!(category: 'trafego', amount: '3.000,00', date: '2026-11-15', span: 'mes')
      costs.create!(category: 'ia', amount: '700', date: '2026-11-23', span: 'semana', note: 'Anthropic')
      Crm::AiUsage.create!(account: account, agent_key: 'atendente', model: 'x', cost_usd: 10, created_at: now - 1.day)

      week = report(since: tz.parse('2026-11-23 00:00'), until_at: tz.parse('2026-11-29 23:59'))[:costs]
      rows = week[:rows].index_by { |r| r[:key] }
      expect(rows['trafego'][:valor]).to eq(555.56) # mês correndo: 3.000 ÷ 27 dias até hoje × 5 dias (23 a 27/11)
      expect(rows['trafego'][:fonte]).to eq('lancado')
      expect(rows['ia'][:valor]).to eq(700.0)
      expect(rows['ia'][:medido]).to be_positive
      expect(week[:total]).to eq(rows.values.sum { |r| r[:valor].to_f }.round(2))
    end

    it 'o mês que ainda está correndo conta inteiro em "este mês" (é o gasto até hoje)' do
      costs.create!(category: 'trafego', amount: '3.014,93', date: '2026-11-01', span: 'mes')
      row = report[:costs][:rows].find { |r| r[:key] == 'trafego' }
      expect(row[:valor]).to eq(3014.93)
    end

    it 'sem lançamento cobrindo o período, usa o medido' do
      Crm::AiUsage.create!(account: account, agent_key: 'atendente', model: 'x', cost_usd: 2, created_at: now - 1.day)
      row = report[:costs][:rows].find { |r| r[:key] == 'ia' }
      expect(row).to include(fonte: 'medido')
      expect(row[:valor]).to be_positive
    end

    it 'recusa categoria ou período desconhecido' do
      expect { costs.create!(category: 'aluguel', amount: 10, date: '2026-11-01', span: 'mes') }.to raise_error(ArgumentError)
      expect { costs.create!(category: 'ia', amount: 10, date: '2026-11-01', span: 'ano') }.to raise_error(ArgumentError)
    end
  end

  describe 'retorno e ROAS' do
    it 'conta a venda quando o cartão entra em Contrato Assinado no período, uma vez só', :aggregate_failures do
      costs.create!(category: 'trafego', amount: '1000', date: '2026-11-01', span: 'mes')
      contact = create(:contact, account: account, name: 'Paulo')
      card = Crm::Contact.create!(contact: contact, pipeline: pipeline, stage: stages['Novos Contatos'], created_at: now - 10.days)
      card.update!(value: 15_000)
      card.update!(stage: stages['Contrato Assinado'])
      card.update!(stage: stages['Negociação'])
      card.update!(stage: stages['Contrato Assinado'])

      out = report
      expect(out[:revenue]).to include(total: 15_000.0, sales: 1)
      expect(out[:roas]).to eq((15_000.0 / out[:costs][:total]).round(2))
      expect(out[:times][:ate_fechar][:n]).to eq(1)
    end

    it 'sem valor no cartão, usa o último orçamento enviado' do
      contact = create(:contact, account: account, name: 'Rita')
      Crm::Quote.create!(account: account, contact: contact, price: 12_340, sent_at: now - 3.days, payload: {})
      card = Crm::Contact.create!(contact: contact, pipeline: pipeline, stage: stages['Orçamento Enviado'])
      card.update!(stage: stages['Contrato Assinado'])
      expect(report[:revenue][:total]).to eq(12_340.0)
    end
  end

  describe 'equipe (Crm::TeamResponse)' do
    let(:contact) { create(:contact, account: account, name: 'Cliente') }
    let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }

    def msg(at, type: :outgoing, sender: fernando, attrs: {}, content: 'oi')
      create(:message, account: account, inbox: inbox, conversation: conversation, message_type: type,
                       sender: type == :incoming ? contact : sender, content: content, created_at: at,
                       additional_attributes: attrs)
    end

    it 'ignora o que o robô manda em nome do Fernando e mede resposta e intervalos', :aggregate_failures do
      Crm::Contact.create!(contact: contact, pipeline: pipeline, stage: stages['Orçamento Enviado'], assignee: fernando)
      msg(tz.parse('2026-11-27 08:00'), attrs: { 'cevico_followup_bot_id' => 1 }, content: 'Bom dia! robô')
      msg(tz.parse('2026-11-27 09:00'), type: :incoming)
      msg(tz.parse('2026-11-27 10:30'), attrs: { 'cevico_wa_billing' => { 'pricing_type' => 'regular' } })
      msg(tz.parse('2026-11-27 14:00'))

      team = described_class.new(account, since: tz.parse('2026-11-27 00:00'), until_at: now).call[:team]
      person = team[:people].find { |p| p[:name] == 'Fernando Srair' }
      expect(person[:messages]).to eq(2)
      expect(person[:owner]).to be(true)
      expect(person[:reply][:mediana_min]).to eq(90)
      expect(person[:gaps].first).to include(from: '10:30', to: '14:00', minutes: 210)
      expect(person[:presence].find { |s| s[:hour] == 8 }[:days]).to eq(0)
      expect(person[:days_absent]).to eq(0)
    end

    it 'mede o pedido de atendimento humano em horário comercial e lista quem espera', :aggregate_failures do
      create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :activity,
                       content: '🙋 Atendente pediu ATENDIMENTO HUMANO nesta conversa (preço)', created_at: tz.parse('2026-11-26 17:30'))
      msg(tz.parse('2026-11-27 08:30'))
      other = create(:conversation, account: account, inbox: inbox, contact: create(:contact, account: account, name: 'Zé'))
      create(:message, account: account, inbox: inbox, conversation: other, message_type: :activity,
                       content: '🙋 Atendente pediu ATENDIMENTO HUMANO nesta conversa (CPF)', created_at: tz.parse('2026-11-27 15:00'))

      req = described_class.new(account, since: tz.parse('2026-11-26 00:00'), until_at: now).call[:team][:human_requests]
      expect(req).to include(total: 2, answered: 1, mediana_min: 60, sem_resposta: 1) # 17h30–18h + 8h–8h30
      expect(req[:sem_resposta_lista].first).to include(name: 'Zé', minutes: 120)
    end

    it 'mostra os horários em que trabalhou: blocos, mapa da semana e o dia a dia', :aggregate_failures do
      ['09:00', '09:10', '09:25', '14:00', '19:30'].each { |h| msg(tz.parse("2026-11-26 #{h}")) }
      msg(tz.parse('2026-11-26 10:00'), type: :incoming)

      team = described_class.new(account, since: tz.parse('2026-11-23 00:00'), until_at: now).call[:team]
      person = team[:people].find { |p| p[:name] == 'Fernando Srair' }
      day = person[:days_detail].find { |d| d[:day] == '2026-11-26' }
      expect(person[:days_detail].size).to eq(5) # 23 a 27/11
      expect(day).to include(msgs: 5, in_hours: 4, first: '09:00', last: '19:30')
      expect(day[:sessions].first).to include(from: '09:00', to: '09:25', n: 3, minutes: 30)
      expect(day[:active_min]).to eq(30 + 5 + 5)
      expect(day[:by_hour][9]).to eq(3)
      expect(day[:max_gap]).to include(from: '09:25', to: '14:00')
      expect(person[:heat][4][9]).to eq(3) # quinta, 9h
      expect(person[:reply][:by_hour]).to eq([{ hour: 10, n: 1, mediana_min: 240 }])
    end

    it 'conta o que sai do celular (eco do app do WhatsApp) à parte' do
      create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing, sender: nil,
                       content: 'respondi pelo celular', created_at: tz.parse('2026-11-27 11:00'),
                       content_attributes: { external_echo: true })
        .update_columns(sender_type: nil, sender_id: nil) # rubocop:disable Rails/SkipsModelValidations -- a fábrica sempre põe um remetente; o eco não tem
      people = described_class.new(account, since: tz.parse('2026-11-27 00:00'), until_at: now).call[:team][:people]
      expect(people.find { |p| p[:phone] }).to include(name: 'Celular (app do WhatsApp)', messages: 1)
    end

    it 'diz por que a IA pediu gente: motivo da tarefa, fala do cliente, coluna e assunto', :aggregate_failures do
      Crm::Contact.create!(contact: contact, pipeline: pipeline, stage: stages['Negociação'])
      msg(tz.parse('2026-11-27 09:58'), type: :incoming, content: 'Dá para fazer em 48x?')
      create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :activity, private: true,
                       content: '🩺 Atendente abriu a tarefa #12 para Fernando Srair: Cliente quer simular financiamento ' \
                                'em 48x. [Ver tarefas](/app/accounts/1/tasks)', created_at: tz.parse('2026-11-27 10:00'))
      create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :activity,
                       content: '🙋 Atendente pediu ATENDIMENTO HUMANO nesta conversa (tarefa aberta no Meu Painel).',
                       created_at: tz.parse('2026-11-27 10:00:05'))

      req = described_class.new(account, since: tz.parse('2026-11-27 00:00'), until_at: now).call[:team][:human_requests]
      waiting = req[:sem_resposta_lista].first
      expect(waiting).to include(motivo: 'Cliente quer simular financiamento em 48x', topic: 'pagamento',
                                 cliente_disse: 'Dá para fazer em 48x?', etapa: 'Negociação', cliente_esperando: true)
      expect(req[:motivos]).to eq([{ key: 'pagamento', label: 'Pagamento, financiamento ou crédito', total: 1, sem_resposta: 1 }])
    end

    it 'acha o motivo quando a IA complementa uma tarefa já aberta e separa os assuntos', :aggregate_failures do
      create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :activity, private: true,
                       content: '🩺 Atendente complementou a tarefa aberta #136 para Fernando Srair: Objeção no fechamento: ' \
                                'valor pesou um pouco. [Ver tarefas](/app/accounts/1/tasks)', created_at: tz.parse('2026-11-27 10:00'))
      create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :activity,
                       content: '🙋 Atendente pediu ATENDIMENTO HUMANO nesta conversa (tarefa aberta no Meu Painel).',
                       created_at: tz.parse('2026-11-27 10:00:08'))

      req = described_class.new(account, since: tz.parse('2026-11-27 00:00'), until_at: now).call[:team][:human_requests]
      expect(req[:sem_resposta_lista].first).to include(motivo: 'Objeção no fechamento: valor pesou um pouco', topic: 'preco')
      expect(Crm::TeamResponse.topic_for('Cliente quer montar usina solar para vender energia à CPFL').first).to eq('tecnico')
    end
  end

  it 'custo por etapa vai até a instalação (as 11 etapas da Jornada)' do
    steps = described_class.new(account, since: tz.parse('2026-11-01 00:00'), until_at: now).call[:per_step]
    expect(steps.pluck(:key)).to eq(%w[leads sondagem conta enviado investimento pagamento credito proposta vistoria fechado instalado])
  end

  it 'minutos comerciais pulam a noite, o domingo e os feriados', :aggregate_failures do
    # 27/11 (2º): sábado saiu do horário comercial → só conta segunda 8h–9h
    expect(Crm::TeamResponse.business_minutes(tz.parse('2026-11-28 11:00'), tz.parse('2026-11-30 09:00'))).to eq(60)
    expect(Crm::TeamResponse.window(Date.new(2026, 11, 28))).to be_nil # sábado
    expect(Crm::TeamResponse.window(Date.new(2026, 11, 20))).to be_nil # Consciência Negra
  end

  describe '27/11 (2º pedido): conversões, equipe comercial e entrada no sistema' do
    it 'conversões de uma etapa para outra (proposta ÷ contatos, proposta → contrato…)', :aggregate_failures do
      out = report
      keys = out[:conversions].map { |c| [c[:from], c[:to]] }
      expect(keys).to include(%w[leads proposta], %w[enviado proposta], %w[credito proposta], %w[proposta fechado])
      expect(out[:per_step].first).to include(key: 'leads', of_prev: nil)
    end

    it 'os donos da conta ficam fora da equipe comercial e a entrada no sistema aparece no dia', :aggregate_failures do
      dono = create(:user, account: account, role: :administrator, name: 'Guilherme Dono')
      CrmSetting.find_or_create_by!(account: account).update!(agent_permissions: { 'owner_ids' => [dono.id] })
      inbox = create(:inbox, account: account)
      contact = create(:contact, account: account, name: 'Cliente')
      conv = create(:conversation, account: account, inbox: inbox, contact: contact)
      [[dono, '2026-11-27 09:00'], [fernando, '2026-11-27 10:00'], [fernando, '2026-11-27 15:00']].each do |user, at|
        create(:message, account: account, inbox: inbox, conversation: conv, message_type: :outgoing, sender: user,
                         content: 'oi', created_at: tz.parse(at))
      end
      Crm::PresenceTracker.touch!(account, fernando, at: tz.parse('2026-11-27 08:47'))
      Rails.cache.clear
      Crm::PresenceTracker.touch!(account, fernando, at: tz.parse('2026-11-27 16:10'))

      team = described_class.new(account, since: tz.parse('2026-11-27 00:00'), until_at: now).call[:team]
      expect(team[:people].pluck(:name)).to eq(['Fernando Srair'])
      person = team[:people].first
      expect(person[:login_median]).to eq('08:47')
      expect(person[:first_reply_median]).to eq('10:00')
      expect(person[:avg_max_gap_24h]).to eq(300)
      dia = person[:days_detail].find { |d| d[:day] == '2026-11-27' }
      expect(dia).to include(entrou: '08:47', saiu: '16:10')
      expect(Crm::UserDay.find_by(user_id: fernando.id).hits).to eq(2)
    end
  end

  describe '27/11 (3º): com quem conversou, em que etapa e quem andou depois' do
    it 'etapa na hora da resposta, cartão que andou até 48 h depois e a 1ª conversa do dia', :aggregate_failures do
      inbox = create(:inbox, account: account)
      ana = create(:contact, account: account, name: 'Ana')
      bia = create(:contact, account: account, name: 'Bia')
      conv_ana = create(:conversation, account: account, inbox: inbox, contact: ana)
      conv_bia = create(:conversation, account: account, inbox: inbox, contact: bia)
      travel_to(tz.parse('2026-11-26 08:00')) do
        Crm::Contact.create!(contact: ana, pipeline: pipeline, stage: stages['Orçamento Enviado'], assignee: fernando)
        Crm::Contact.create!(contact: bia, pipeline: pipeline, stage: stages['Novos Contatos'])
      end
      { conv_ana => '2026-11-27 09:00', conv_bia => '2026-11-27 11:00' }.each do |conv, at|
        create(:message, account: account, inbox: inbox, conversation: conv, message_type: :outgoing, sender: fernando,
                         content: 'oi', created_at: tz.parse(at))
      end
      travel_to(tz.parse('2026-11-27 10:00')) { Crm::Contact.find_by(contact: ana).update!(stage: stages['Negociação']) }

      person = described_class.new(account, since: tz.parse('2026-11-27 00:00'), until_at: now).call[:team][:people].first
      expect(person[:moved_count]).to eq(1)
      expect(person[:moves].first[:moved]).to include(from: 'Orçamento Enviado', to: 'Negociação')
      expect(person[:stage_mix].pluck(:label)).to contain_exactly('Orçamento Enviado', 'Novos Contatos')
      expect(person[:firsts]).to eq([{ key: 'enviado', label: 'Orçamento Enviado', n: 1 }])
      dia = person[:days_detail].find { |d| d[:day] == '2026-11-27' }
      expect(dia[:conversas].pluck(:name)).to eq(%w[Ana Bia])
      expect(dia[:conversas].first[:moved]).to be(true)
    end
  end
end
