require 'rails_helper'

# 🤖 item 439 (retorno dele de 30/11): a IA no atendimento. Quanto a IA cuidou
# sozinha, se acertou, quem agendou (IA × equipe, e "só com a IA") e as mensagens
# que a equipe digitou (agendamento × outro assunto), com o período anterior.
RSpec.describe Crm::Triage::AiShare do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account, name: 'GOOGLE') }
  let(:user) { create(:user, account: account, role: :agent, name: 'Vaneide') }
  let(:other_user) { create(:user, account: account, role: :agent, name: 'Elisângela') }
  let(:pipeline) { Crm::Pipeline.create!(account: account, name: 'Funil CEVICO') }
  let!(:novos) { Crm::Stage.create!(pipeline: pipeline, name: 'Novos contatos', position: 0) }
  let!(:orcamento) { Crm::Stage.create!(pipeline: pipeline, name: 'Envio de Orçamento', position: 1) }
  let!(:agendamento) { Crm::Stage.create!(pipeline: pipeline, name: 'Agendamento', position: 2) }
  let!(:settings) do
    CrmSetting.create!(account: account, ai_config: { 'agents' => { 'atendente_agendamento' => {
                         'enabled' => true, 'inbox_ids' => [inbox.id], 'no_card' => true, 'stage_ids' => [novos.id, orcamento.id]
                       } } })
  end

  before { Rails.cache.clear }

  # período = ontem 00h até agora; o anterior = os dois dias antes, até a mesma hora
  def share(**opts)
    described_class.new(account: account, since: 1.day.ago.in_time_zone(described_class::TZ).beginning_of_day,
                        until_at: Time.current.in_time_zone(described_class::TZ).end_of_day, **opts)
  end

  def new_contact(name = 'Ana Souza')
    create(:contact, account: account, name: name, phone_number: "+55119#{rand(10_000_000..99_999_999)}")
  end

  # conversa nova com as falas [[quem, texto, minutos atrás], …] (CrmSchedulingWatchHelpers)
  def talk(lines, contact: new_contact, by: user)
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
    watch_talk(conversation, lines, user: by)
    conversation
  end

  def merge_attrs(record, values)
    Cevico::AttributeMerge.merge!(record) { |attrs| attrs.merge(values) }
  end

  def message(conversation, minutes_ago, **attrs)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                     created_at: minutes_ago.minutes.ago, **attrs)
  end

  def consultation(contact, description: nil, canceled: false)
    account.tasks.create!(title: "Consulta: #{contact.name}", task_type: 'consulta', unit: 'paulista', creator: user, contact: contact,
                          phone: contact.phone_number, due_at: 2.days.from_now, description: description,
                          canceled_at: canceled ? Time.current : nil)
  end

  describe 'quanto a IA cuidou e se acertou' do
    it 'só a IA, IA + pessoa, só pessoa; nota privada, cutucada do robô e simulador não contam como pessoa', :aggregate_failures do
      talk([[:paciente, 'Quanto custa?', 60], [:ia, 'R$ 150', 59]]) # só a IA, acertou
      talk([[:paciente, 'Quero agendar', 60], [:ia, 'Qual dia?', 59], [:equipe, 'Oi, aqui é a Vaneide', 30]]) # IA + pessoa, precisou
      talk([[:paciente, 'Oi', 60], [:equipe, 'Oi, tudo bem?', 50]]) # só pessoa (IA não atuou)
      talk([[:paciente, 'Oi', 30]]) # ninguém respondeu: fora das respondidas
      noted = talk([[:paciente, 'Oi', 60], [:ia, 'Olá!', 59]]) # só a IA: a nota interna não conta
      message(noted, 50, sender: user, private: true, content: 'Ligar amanhã')
      nudged = talk([[:paciente, 'Oi', 600]]) # cutucada do follow-up em nome de usuário = robô
      message(nudged, 300, sender: user, content: 'Oi! Ainda quer agendar?', additional_attributes: { 'cevico_followup_bot_id' => 7 })
      called = talk([[:paciente, 'Quero falar com alguém', 60], [:ia, 'Vou chamar a equipe', 59]]) # a IA chamou: precisou
      merge_attrs(called, 'cevico_atendente_wa' => { 'paused' => true, 'reason' => 'chamou_humano', 'at' => 58.minutes.ago.iso8601 })
      simulated = talk([[:paciente, 'oi', 60], [:ia, 'Olá', 59]])
      merge_attrs(simulated, 'cevico_simulado' => true)

      payload = share.payload
      expect(payload[:cuidou][:atual]).to eq(respondidas: 6, so_ia: 4, ia_pessoa: 1, so_pessoa: 1, pct_so_ia: 67)
      expect(payload[:acertou][:atual]).to eq(ia_atuou: 4, resolveu: 2, precisou_gente: 2, pct: 50)
      expect(payload[:acertou][:definicao]).to start_with('Das conversas em que a IA respondeu')
    end

    it 'caso do vigia de equipe e radar "equipe" no período: a IA precisou de gente; carimbo antigo não pesa', :aggregate_failures do
      watched = talk([[:paciente, 'Quero sábado', 60], [:ia, 'Não temos sábado', 59]])
      Crm::SchedulingWatch.write_stamp!(watched) do |_old|
        { 'motivo' => 'negado', 'tipo' => 'equipe', 'status' => 'aberto', 'desde' => 50.minutes.ago.utc.iso8601,
          'detectado_at' => 40.minutes.ago.utc.iso8601 }
      end
      radar = talk([[:paciente, 'Tenho uma dúvida clínica', 60], [:ia, 'Entendi', 59]])
      Crm::SchedulingRadar.write_stamp!(radar) { |_old| { 'veredito' => 'equipe', 'lido_at' => 30.minutes.ago.utc.iso8601 } }
      old = talk([[:paciente, 'Oi', 60], [:ia, 'Olá', 59]])
      Crm::SchedulingRadar.write_stamp!(old) { |_old| { 'veredito' => 'equipe', 'lido_at' => 20.days.ago.utc.iso8601 } }

      expect(share.payload[:acertou][:atual]).to eq(ia_atuou: 3, resolveu: 1, precisou_gente: 2, pct: 33)
    end

    it 'período anterior de mesmo tamanho e a série por dia', :aggregate_failures do
      talk([[:paciente, 'Oi', 60 * 60], [:ia, 'Olá', (60 * 60) - 1]]) # 2,5 dias atrás: período anterior
      talk([[:paciente, 'Oi', 5], [:ia, 'Olá', 4]])

      payload = share.payload
      expect(payload[:cuidou][:anterior]).to include(respondidas: 1, so_ia: 1)
      expect(payload[:cuidou][:atual]).to include(respondidas: 1, so_ia: 1)
      expect(payload[:periodo][:dias]).to eq(2)
      expect(payload[:serie].size).to eq(2)
      expect(payload[:serie].last).to include(dia: Time.current.in_time_zone(described_class::TZ).to_date.iso8601, respondidas: 1,
                                              so_ia: 1, pct_so_ia: 100)
    end

    it 'sem conversas: porcentagens vazias, série com zeros', :aggregate_failures do
      payload = share.payload
      expect(payload[:cuidou][:atual]).to eq(respondidas: 0, so_ia: 0, ia_pessoa: 0, so_pessoa: 0, pct_so_ia: nil)
      expect(payload[:acertou][:atual][:pct]).to be_nil
      expect(payload[:agendamentos][:atual]).to eq(total: 0, ia: 0, equipe: 0, so_ia_sem_pessoa: 0, pct_ia: nil)
      expect(payload[:mensagens][:atual]).to include(total: 0, atendentes: [])
      expect(payload[:serie].pluck(:respondidas)).to eq([0, 0])
    end
  end

  describe 'quem agendou' do
    it 'IA × equipe pela marca, e da IA quantas sem nenhuma pessoa na conversa', :aggregate_failures do
      alone = new_contact
      talk([[:paciente, 'Quero agendar', 60], [:ia, 'Agendado!', 59]], contact: alone)
      consultation(alone, description: 'Agendado pela IA (Atendente de Agendamento)')
      helped = new_contact
      talk([[:paciente, 'Quero agendar', 60], [:equipe, 'Claro! Qual dia?', 59]], contact: helped)
      consultation(helped, description: 'Agendado pelo Atendente de Agendamento')
      team = new_contact
      talk([[:paciente, 'Quero agendar', 60], [:equipe, 'Marquei!', 59]], contact: team)
      consultation(team)
      consultation(team, canceled: true) # cancelada: fora
      consultation(new_contact, description: 'Agendado pela IA') # sem conversa nas caixas da triagem: fora

      expect(share.payload[:agendamentos][:atual]).to eq(total: 3, ia: 2, equipe: 1, so_ia_sem_pessoa: 1, pct_ia: 67)
    end
  end

  # ajuste 442: "aqui o papo é só clínica CEVICO"
  it 'só CEVICO: paciente carimbado do OftalmoFácil e consulta do parceiro não contam', :aggregate_failures do
    oftalmofacil = Crm::Sources.partner(account)
    partner = new_contact('Bia Parceira')
    Crm::Contact.create!(contact: partner, pipeline: pipeline, stage: novos) # já era da CEVICO (regra B)
    partner.update_columns(cevico_source_id: oftalmofacil.id) # rubocop:disable Rails/SkipsModelValidations
    talk([[:paciente, 'Quanto custa?', 60], [:ia, 'R$ 150', 59]], contact: partner)
    booked = new_contact('Caio')
    talk([[:paciente, 'Quero agendar', 60], [:ia, 'Agendado!', 59]], contact: booked)
    consultation(booked, description: 'Agendado pela IA').update_columns(cevico_source_id: oftalmofacil.id) # rubocop:disable Rails/SkipsModelValidations

    payload = share.payload
    expect(payload[:cuidou][:atual][:respondidas]).to eq(1)
    expect(payload[:agendamentos][:atual][:total]).to eq(0)
    expect(payload[:periodo][:cortado]).to be(false)
  end

  describe 'mensagens da equipe' do
    it 'só as digitadas, por atendente, agendamento (texto ou card) × outro assunto', :aggregate_failures do
      talk([[:paciente, 'Oi', 60], [:equipe, 'Oi, tudo bem?', 50], [:equipe, 'Posso marcar sua avaliação para dia 12?', 40]])
      in_budget = new_contact
      Crm::Contact.create!(contact: in_budget, pipeline: pipeline, stage: orcamento)
      talk([[:paciente, 'Oi', 60], [:equipe, 'Bom dia!', 50]], contact: in_budget, by: other_user)
      routine = talk([[:paciente, 'Oi', 60]])
      message(routine, 30, sender: user, content: 'Vou te pedir a gentileza de salvar meu número, pra me encontrar com mais facilidade')
      message(routine, 20, sender: user, content: 'Ainda quer agendar?', additional_attributes: { 'cevico_followup_bot_id' => 7 })
      message(routine, 10, sender: user, private: true, content: 'Agendar amanhã')

      atual = share.payload[:mensagens][:atual]
      expect(atual).to include(total: 3, agendamento: 2, outro: 1, pct_agendamento: 67)
      expect(atual[:atendentes]).to eq([{ id: user.id, nome: 'Vaneide', total: 2, agendamento: 1, outro: 1 },
                                        { id: other_user.id, nome: 'Elisângela', total: 1, agendamento: 1, outro: 0 }])
    end

    it 'a regra do texto: palavras de agenda, datas e horas' do
      yes = ['Podemos agendar?', 'Tem vaga amanhã', 'Remarquei para 05/12', 'Pode ser às 14h30?', 'às 9h', 'Fica 14:00',
             'Confirmado!', 'Sua avaliação é no dia 3', 'Qual o melhor horário?', 'A marcação está feita']
      no = ['Tudo bem?', 'Obrigada pelo contato', 'Atendemos 24horas', 'Qual o seu nome completo?']
      expect(yes.reject { |t| described_class.agenda_text?(t) }).to be_empty
      expect(no.select { |t| described_class.agenda_text?(t) }).to be_empty
    end
  end

  it 'período mais longo que 92 dias é cortado' do
    result = described_class.new(account: account, since: 200.days.ago, until_at: Time.current)
    expect(result.since).to be >= 93.days.ago
    expect(result.payload[:periodo][:cortado]).to be(true)
  end
end
