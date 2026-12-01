require 'rails_helper'

# 🚦 item 439: Conversas 2.0 — cada conversa recente da 1ª fase em UMA fila,
# a ordem das regras (a primeira que casa vence), a etapa, o "Visto" e os números.
RSpec.describe Crm::Triage do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account, name: 'GOOGLE') }
  let(:user) { create(:user, account: account, role: :agent, name: 'Vaneide') }
  let(:pipeline) { Crm::Pipeline.create!(account: account, name: 'Funil CEVICO') }
  let!(:novos) { Crm::Stage.create!(pipeline: pipeline, name: 'Novos contatos', position: 0) }
  let!(:orcamento) { Crm::Stage.create!(pipeline: pipeline, name: 'Envio de Orçamento', position: 1) }
  let!(:agendamento) { Crm::Stage.create!(pipeline: pipeline, name: 'Agendamento', position: 2) }
  let!(:depois) { Crm::Stage.create!(pipeline: pipeline, name: 'Consulta realizada', position: 3) }
  let(:agent_cfg) do
    { 'enabled' => true, 'mode' => 'live', 'inbox_ids' => [inbox.id], 'no_card' => true, 'stage_ids' => [novos.id, orcamento.id] }
  end
  let(:extra_config) { {} }
  let!(:settings) { CrmSetting.create!(account: account, ai_config: { 'agents' => { 'atendente_agendamento' => agent_cfg } }.merge(extra_config)) }
  let(:live) { false }
  let(:routine) { 'Vou te pedir a gentileza de salvar meu número, pra me encontrar com mais facilidade' }

  before do
    Rails.cache.clear
    allow(Crm::ResponderAgentJob).to receive(:live_mode?).and_return(live)
  end

  def triage
    described_class.new(account: account, since: 7.days.ago, until_at: 1.minute.from_now)
  end

  # ajuste 442: os números (resumo, agendaram, mapa) vêm do modo 'numeros' (régua + só CEVICO)
  def numbers(since: 7.days.ago)
    described_class.new(account: account, since: since, until_at: 1.minute.from_now, preset: 'last7', modo: 'numeros')
  end

  def new_contact(name = 'Ana Souza')
    create(:contact, account: account, name: name, phone_number: "+55119#{rand(10_000_000..99_999_999)}")
  end

  # conversa nova com as falas [[quem, texto, minutos atrás], …] (CrmSchedulingWatchHelpers)
  def talk(lines, contact: new_contact)
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
    watch_talk(conversation, lines, user: user)
    conversation
  end

  def row_of(conversation)
    triage.rows_for_ids([conversation.id]).first
  end

  def merge_attrs(record, values)
    Cevico::AttributeMerge.merge!(record) { |attrs| attrs.merge(values) }
  end

  def future_consultation(contact)
    account.tasks.create!(title: "Consulta: #{contact.name}", task_type: 'consulta', unit: 'paulista', creator: user, contact: contact,
                          phone: contact.phone_number, due_at: 2.days.from_now)
  end

  def watch_case(conversation, motivo:, tipo:, status: 'aberto')
    Crm::SchedulingWatch.write_stamp!(conversation) do |_old|
      { 'motivo' => motivo, 'tipo' => tipo, 'resumo' => 'A IA negou o dia pedido.', 'status' => status, 'acao' => 'aguardando',
        'desde' => 2.hours.ago.utc.iso8601, 'detectado_at' => 1.hour.ago.utc.iso8601 }
    end
  end

  def card!(contact, stage)
    Crm::Contact.create!(contact: contact, pipeline: stage.pipeline, stage: stage)
  end

  describe 'sem atendimento' do
    it 'o paciente falou por último, a IA não está ativa e ninguém respondeu', :aggregate_failures do
      row = row_of(talk([[:paciente, 'Quero agendar a avaliação', 30]]))
      expect(row).to include(fila: 'sem_atendimento', sub: nil, etapa: 'novo_contato', status: 'aberto', motivo: 'ninguem_respondeu',
                             rotulo: 'Ninguém respondeu', tipo: 'equipe', precisa_gente: true, quem_falou: 'paciente',
                             ultima_msg: 'Quero agendar a avaliação', ia_ativa: false, caso_vigia: false,
                             temperatura: 'quente', temperatura_motivo: 'Esperando resposta há 30 min', temperatura_fonte: 'regra')
      expect(row.keys).to include(:conversation_id, :contact_id, :name, :inbox, :inbox_id, :channel_type, :resumo, :desde, :ultima_at,
                                  :teve_pessoa, :proximo_toque, :visto_por, :visto_at)
    end

    it 'temperatura pela regra: morno até 48 h, depois frio', :aggregate_failures do
      expect(row_of(talk([[:paciente, 'oi', 10 * 60]]))).to include(temperatura: 'morno')
      expect(row_of(talk([[:paciente, 'oi', 60 * 60]]))).to include(temperatura: 'frio')
    end
  end

  describe 'IA cuidando' do
    context 'com a IA ao vivo' do
      let(:live) { true }

      it 'paciente acabou de escrever: a IA ainda vai responder', :aggregate_failures do
        row = row_of(talk([[:paciente, 'Oi', 5]]))
        expect(row).to include(fila: 'ia_cuidando', sub: 'ia_conversando', rotulo: 'IA conversando', ia_ativa: true, status: 'ia_cuidando')
      end

      it 'paciente esperando há 15 min ou mais com a IA ligada = a IA falhou: sem atendimento' do
        expect(row_of(talk([[:paciente, 'Oi', 30]]))).to include(fila: 'sem_atendimento')
      end

      it 'card numa coluna que a IA não cobre: a IA não está ativa' do
        contact = new_contact
        card!(contact, agendamento)
        expect(row_of(talk([[:paciente, 'Oi', 5]], contact: contact))).to include(fila: 'sem_atendimento', ia_ativa: false)
      end
    end

    it 'uma pessoa da equipe falou há pouco: equipe conversando (atendida)', :aggregate_failures do
      row = row_of(talk([[:paciente, 'Oi', 60], [:equipe, 'Oi, aqui é a Vaneide. Como posso ajudar?', 30]]))
      expect(row).to include(fila: 'ia_cuidando', sub: 'equipe_conversando', rotulo: 'Equipe conversando', teve_pessoa: true,
                             quem_falou: 'equipe')
    end
  end

  describe 'em follow-up' do
    it 'mensagem da IA sem remetente conta como a clínica falando: sem resposta depois de 3 h', :aggregate_failures do
      row = row_of(talk([[:paciente, 'Quanto custa?', 300], [:ia, 'A avaliação custa R$ 150. Quer agendar?', 240]]))
      expect(row).to include(fila: 'follow_up', sub: 'sem_resposta', rotulo: 'Sem resposta', quem_falou: 'ia', teve_pessoa: false,
                             precisa_gente: false, temperatura: nil)
    end

    it '"salvar meu número" por último: salvou o contato (e não conta como pessoa)', :aggregate_failures do
      row = row_of(talk([[:paciente, 'Oi', 20], [:equipe, routine, 10]]))
      expect(row).to include(fila: 'follow_up', sub: 'salvou_contato', rotulo: 'Salvou o contato', teve_pessoa: false)
    end

    it 'leitura VÁLIDA "adiada": pediu um tempo, com a data da chamada de volta', :aggregate_failures do
      conversation = talk([[:paciente, 'Oi', 600], [:ia, 'Posso ajudar?', 590], [:paciente, 'Me chama mês que vem', 580]])
      last_ia = watch_talk(conversation, [[:ia, 'Combinado!', 570]])
      when_back = 10.days.from_now.change(usec: 0)
      Crm::FollowupClosure.record!(conversation, 'key' => last_ia.id, 'situacao' => 'adiada', 'reativar_em' => when_back.iso8601,
                                                 'at' => 9.hours.ago.iso8601)
      row = row_of(conversation)
      expect(row).to include(fila: 'follow_up', sub: 'adiou', rotulo: 'Pediu um tempo', proximo_toque: when_back.utc.iso8601)
    end

    it 'leitura de outro silêncio (key antiga) não vale' do
      conversation = talk([[:paciente, 'Oi', 600], [:ia, 'Combinado!', 570]])
      Crm::FollowupClosure.record!(conversation, 'key' => 1, 'situacao' => 'adiada')
      expect(row_of(conversation)).to include(fila: 'follow_up', sub: 'sem_resposta')
    end

    it 'etiqueta perda_momento_futuro: pediu um tempo' do
      contact = new_contact
      contact.add_labels(['perda_momento_futuro'])
      expect(row_of(talk([[:paciente, 'Depois eu vejo', 600], [:ia, 'Combinado!', 590]], contact: contact))).to include(sub: 'adiou')
    end
  end

  describe 'encerradas pela IA' do
    it 'etiqueta de recusa: não quis', :aggregate_failures do
      contact = new_contact
      contact.add_labels([Crm::FollowupClosure::REFUSAL_LABEL])
      row = row_of(talk([[:paciente, 'Não quero', 60]], contact: contact))
      expect(row).to include(fila: 'encerrada', sub: 'recusou', rotulo: 'Não quis', status: 'encerrada')
    end

    it 'etiqueta nao_perturbe na conversa e leitura "encerrada": conversa encerrada', :aggregate_failures do
      labeled = talk([[:paciente, 'PARE', 60]])
      labeled.add_labels(['nao_perturbe'])
      expect(row_of(labeled)).to include(fila: 'encerrada', sub: 'encerrada')

      conversation = talk([[:paciente, 'Já resolvi em outro lugar', 600]])
      last_ia = watch_talk(conversation, [[:ia, 'Tudo bem, qualquer coisa estamos aqui.', 590]])
      Crm::FollowupClosure.record!(conversation, 'key' => last_ia.id, 'situacao' => 'encerrada')
      expect(row_of(conversation)).to include(fila: 'encerrada', sub: 'encerrada', rotulo: 'Conversa encerrada')
    end

    it 'radar leu "encerrar" e nada mudou: encerrada; o paciente escreveu de novo: a leitura perde a validade', :aggregate_failures do
      conversation = talk([[:paciente, 'Não tenho interesse', 600]])
      last_in = conversation.messages.where(message_type: :incoming).last
      last_ia = watch_talk(conversation, [[:ia, 'Entendi!', 590]])
      Crm::SchedulingRadar.write_stamp!(conversation) do |_old|
        { 'veredito' => 'encerrar', 'fp' => "#{last_in.id}:#{last_ia.id}", 'msg' => last_in.id, 'lido_at' => 1.hour.ago.utc.iso8601 }
      end
      expect(row_of(conversation)).to include(fila: 'encerrada', sub: 'encerrada')

      watch_talk(conversation, [[:paciente, 'Na verdade quero sim', 30]])
      expect(row_of(conversation)).to include(fila: 'sem_atendimento')
    end
  end

  describe 'agendaram' do
    it 'consulta futura e só a IA falou: só com a IA', :aggregate_failures do
      contact = new_contact
      future_consultation(contact)
      row = row_of(talk([[:paciente, 'Quero agendar', 60], [:ia, 'Agendado!', 59]], contact: contact))
      expect(row).to include(fila: 'agendou', sub: 'so_ia', etapa: 'agendou', rotulo: 'Só com a IA', status: 'agendou', teve_pessoa: false)
    end

    it 'a IA agendou no período e uma pessoa falou: com uma pessoa' do
      conversation = talk([[:paciente, 'Quero agendar', 60], [:equipe, 'Claro! Qual dia?', 59]])
      merge_attrs(conversation, 'cevico_ia_uso' => { 'agendou_at' => 30.minutes.ago.iso8601 })
      expect(row_of(conversation)).to include(fila: 'agendou', sub: 'com_pessoa', teve_pessoa: true)
    end

    it 'caso do vigia "agendou" também conta' do
      conversation = talk([[:paciente, 'Quero agendar', 60]])
      watch_case(conversation, motivo: 'a_um_passo', tipo: 'sistema', status: 'agendou')
      expect(row_of(conversation)).to include(fila: 'agendou')
    end

    it 'a primeira regra vence: paciente com consulta e etiqueta de recusa é "agendou"' do
      contact = new_contact
      contact.add_labels([Crm::FollowupClosure::REFUSAL_LABEL])
      future_consultation(contact)
      expect(row_of(talk([[:paciente, 'oi', 60]], contact: contact))).to include(fila: 'agendou')
    end
  end

  describe 'para você' do
    it 'caso do vigia do tipo equipe: motivo, tipo, resumo e desde do caso, com rótulo curto', :aggregate_failures do
      conversation = talk([[:paciente, 'Quero sábado', 120], [:ia, 'Não temos sábado', 119]])
      watch_case(conversation, motivo: 'negado', tipo: 'equipe')
      row = row_of(conversation)
      expect(row).to include(fila: 'para_voce', motivo: 'negado', rotulo: 'Horário negado', tipo: 'equipe', caso_vigia: true,
                             resumo: 'A IA negou o dia pedido.', status: 'aberto', temperatura: 'morno', temperatura_fonte: 'regra')
      expect(Time.zone.parse(row[:desde])).to be_within(5.seconds).of(2.hours.ago)
    end

    it 'caso do tipo sistema com o vigia em "só lista" e o radar desligado: é da atendente' do
      conversation = talk([[:paciente, 'Pode ser segunda', 120], [:ia, 'Esse horário não está mais livre', 119]])
      watch_case(conversation, motivo: 'horario_recusado', tipo: 'sistema')
      expect(row_of(conversation)).to include(fila: 'para_voce', rotulo: 'Horário recusado')
    end

    context 'com o radar ligado em modo ativo' do
      let(:extra_config) { { 'scheduling_radar' => { 'enabled' => true, 'mode' => 'ativo' } } }

      it 'o caso do tipo sistema fica com a automação: IA cuidando' do
        conversation = talk([[:paciente, 'Pode ser segunda', 120], [:ia, 'Esse horário não está mais livre', 119]])
        watch_case(conversation, motivo: 'horario_recusado', tipo: 'sistema')
        expect(row_of(conversation)).to include(fila: 'ia_cuidando', sub: 'ia_conversando', caso_vigia: true)
      end
    end

    it 'a IA chamou a equipe e o paciente escreveu depois (pausa ainda valendo): A IA chamou você', :aggregate_failures do
      conversation = talk([[:paciente, 'Quero falar com alguém', 5], [:ia, 'Vou chamar a equipe', 4], [:paciente, 'Ok', 1]])
      merge_attrs(conversation, 'cevico_atendente_wa' => { 'paused' => true, 'reason' => 'chamou_humano', 'at' => 3.minutes.ago.iso8601 })
      expect(row_of(conversation)).to include(fila: 'para_voce', motivo: 'ia_chamou', rotulo: 'A IA chamou você', caso_vigia: false)
    end

    it 'chavinha desligou a IA na conversa e o paciente espera: com a equipe' do
      conversation = talk([[:paciente, 'Oi?', 60]])
      merge_attrs(conversation, 'cevico_atendente_wa' => { 'paused' => true, 'reason' => 'botao', 'at' => 2.hours.ago.iso8601 })
      expect(row_of(conversation)).to include(fila: 'para_voce', motivo: 'com_a_equipe', rotulo: 'Com a equipe')
    end

    it 'IA desligada de vez NÃO sai da triagem: é da equipe', :aggregate_failures do
      contact = new_contact
      Crm::AiBlock.block!(contact, user: user, reason: 'pediu')
      conversation = talk([[:paciente, 'Oi?', 60]], contact: contact.reload)
      expect(row_of(conversation)).to include(fila: 'para_voce', motivo: 'ia_desligada', rotulo: 'IA desligada')
      expect(numbers.payload[:fora][:excluidas]).to eq(0)
    end
  end

  describe 'etapa e outra fase' do
    it 'card na coluna de orçamento, ou que já passou por ela: orçamento; sem card: novo contato', :aggregate_failures do
      in_budget = new_contact
      card!(in_budget, orcamento)
      expect(row_of(talk([[:paciente, 'oi', 30]], contact: in_budget))).to include(etapa: 'orcamento')

      passed = new_contact
      card = card!(passed, novos)
      Crm::StageLog.create!(crm_contact: card, stage_id: orcamento.id, stage_name: orcamento.name, event_type: 'entered', entered_at: 1.day.ago)
      expect(row_of(talk([[:paciente, 'oi', 30]], contact: passed))).to include(etapa: 'orcamento')

      expect(row_of(talk([[:paciente, 'oi', 30]]))).to include(etapa: 'novo_contato')
    end

    it 'card depois da coluna de agendamento ou em funil que a IA não cobre: outra fase (só no "fora")', :aggregate_failures do
      later = new_contact
      card!(later, depois)
      conversation = talk([[:paciente, 'oi', 30]], contact: later)
      expect(row_of(conversation)).to be_nil

      other_pipeline = Crm::Pipeline.create!(account: account, name: 'Cirurgias', position: 1)
      other = new_contact
      card!(other, Crm::Stage.create!(pipeline: other_pipeline, name: 'Pré-operatório', position: 0))
      talk([[:paciente, 'oi', 30]], contact: other)

      at_booking = new_contact
      card!(at_booking, agendamento)
      talk([[:paciente, 'oi', 30]], contact: at_booking)

      payload = numbers.payload
      expect(payload[:fora]).to eq(outra_fase: 2, excluidas: 0)
      expect(payload[:total]).to eq(1)
    end

    it 'fora: simulador e celular de teste da equipe', :aggregate_failures do
      simulated = talk([[:paciente, 'oi', 30]])
      merge_attrs(simulated, 'cevico_simulado' => true)
      tester = new_contact
      merge_attrs(tester, Crm::Journey::TestContact::KEY => user.id)
      talk([[:paciente, 'oi', 30]], contact: tester.reload)
      talk([[:paciente, 'oi', 30]])

      payload = numbers.payload
      expect(payload[:fora]).to eq(outra_fase: 0, excluidas: 2)
      expect(payload[:total]).to eq(1)
    end
  end

  describe '"Visto"' do
    it 'vale enquanto a última mensagem é a mesma; mensagem nova do paciente reabre', :aggregate_failures do
      conversation = talk([[:paciente, 'Oi', 30]])
      row = described_class.mark!(account: account, conversation: conversation, status: 'visto', user: user)
      expect(row).to include(status: 'visto', visto_por: 'Vaneide')
      expect(conversation.reload.additional_attributes['cevico_triagem']).to include('visto_por_id' => user.id)

      watch_talk(conversation, [[:paciente, 'Alguém aí?', 1]])
      expect(row_of(conversation)).to include(status: 'aberto', visto_por: nil)
    end

    it '"aberto" apaga o carimbo; com caso do vigia, as duas telas ficam iguais', :aggregate_failures do
      conversation = talk([[:paciente, 'Quero sábado', 120], [:ia, 'Não temos sábado', 119]])
      watch_case(conversation, motivo: 'negado', tipo: 'equipe')

      described_class.mark!(account: account, conversation: conversation, status: 'visto', user: user)
      expect(Crm::SchedulingWatch.stamp(conversation.reload)).to include('status' => 'visto', 'visto_por' => 'Vaneide')

      row = described_class.mark!(account: account, conversation: conversation, status: 'aberto', user: user)
      expect(row).to include(status: 'aberto')
      expect(Crm::SchedulingWatch.stamp(conversation.reload)['status']).to eq('aberto')
      expect(conversation.additional_attributes).not_to have_key('cevico_triagem')
    end

    it 'conversa fora das caixas da triagem devolve nil' do
      conversation = create(:conversation, account: account, inbox: create(:inbox, account: account))
      expect(described_class.mark!(account: account, conversation: conversation, status: 'visto', user: user)).to be_nil
    end
  end

  describe 'os números' do
    it 'atendidas, % atendido, só com a IA × com pessoa (cutucada do robô em nome de usuário não é pessoa)', :aggregate_failures do
      talk([[:paciente, 'Oi', 30]]) # sem atendimento
      paused = talk([[:paciente, 'Oi?', 60]]) # para você
      merge_attrs(paused, 'cevico_atendente_wa' => { 'paused' => true, 'reason' => 'botao', 'at' => 2.hours.ago.iso8601 })
      nudged = talk([[:paciente, 'Quanto custa?', 600], [:ia, 'R$ 150', 590]])
      create(:message, account: account, inbox: inbox, conversation: nudged, message_type: :outgoing, sender: user,
                       content: 'Oi! Ainda quer agendar?', created_at: 300.minutes.ago,
                       additional_attributes: { 'cevico_followup_bot_id' => 7 }) # follow-up, sem pessoa
      talk([[:paciente, 'Oi', 60], [:equipe, 'Oi, aqui é a Vaneide', 30]]) # equipe conversando (com pessoa)
      booked = new_contact
      future_consultation(booked)
      talk([[:paciente, 'Quero agendar', 60], [:ia, 'Agendado!', 59]], contact: booked) # agendou só com a IA

      payload = numbers.payload
      expect(payload[:total]).to eq(5)
      expect(payload[:resumo]).to eq(atendidas: 3, esperando: 1, sem_atendimento: 1, pct_atendido: 60, so_ia: 2, com_pessoa: 1, pct_so_ia: 67)
      expect(payload[:agendaram]).to eq(total: 1, so_ia: 1, com_pessoa: 0, pct_so_ia: 100)
      expect(payload[:config]).to include(ia_ligada: false, vigia: { enabled: false, mode: 'lista' }, radar: { enabled: false, mode: 'sombra' })
    end

    it 'sem conversas: porcentagens vazias e as seis filas e três etapas sempre presentes, na ordem', :aggregate_failures do
      payload = numbers.payload
      expect(payload[:resumo]).to include(pct_atendido: nil, pct_so_ia: nil)
      expect(payload[:filas].pluck(:key)).to eq(%w[sem_atendimento para_voce ia_cuidando follow_up encerrada agendou])
      expect(payload[:filas][1].keys).to include(:quentes, :mornos, :frios, :vistos)
      expect(payload[:filas][3][:sub].pluck(:key)).to eq(%w[sem_resposta adiou salvou_contato])
      expect(payload[:etapas].pluck(:key)).to eq(%w[novo_contato orcamento agendou])
      expect(payload[:etapas][0][:filas].keys).to eq(%i[sem_atendimento para_voce ia_cuidando follow_up encerrada])
      expect(payload[:etapas][2]).to include(filas: { agendou: 0 }, sub: { so_ia: 0, com_pessoa: 0 })
    end
  end

  # ajuste 442 (retorno dele de 30/11 noite)
  describe 'lista sem período × números na régua' do
    it 'a lista mostra o que está em cada fila agora (31 dias de atividade); os números só o período', :aggregate_failures do
      old = talk([[:paciente, 'Oi, ainda tem horário?', 20 * 24 * 60]])
      old.update_columns(last_activity_at: 20.days.ago) # rubocop:disable Rails/SkipsModelValidations
      talk([[:paciente, 'Quero agendar', 30]])

      list = described_class.list(account: account).payload
      expect(list[:modo]).to eq('lista')
      expect(list.keys).not_to include(:resumo, :agendaram, :periodo)
      expect(list[:janela][:dias]).to eq(31)
      expect(list[:total]).to eq(2)
      expect(list[:rows].pluck(:conversation_id)).to include(old.display_id)

      nums = numbers(since: 1.day.ago).payload
      expect(nums[:modo]).to eq('numeros')
      expect(nums.keys).not_to include(:rows)
      expect(nums[:total]).to eq(1)
      expect(nums[:periodo]).to include(preset: 'last7', cortado: false)
    end

    it 'números: período mais longo que 92 dias é cortado (e avisa); a lista nunca passa de 31 dias', :aggregate_failures do
      nums = described_class.new(account: account, since: 200.days.ago, until_at: Time.current, modo: 'numeros')
      expect(nums.since).to be_within(1.minute).of(92.days.ago)
      expect(nums.payload[:periodo][:cortado]).to be(true)
      list = described_class.list(account: account)
      expect(list.until_at - list.since).to be_within(1.day).of(31.days)
    end

    it 'só CEVICO nos números: paciente carimbado do OftalmoFácil e consulta do parceiro ficam fora; a lista não muda', :aggregate_failures do
      oftalmofacil = Crm::Sources.partner(account)
      # já era da CEVICO (card da casa) e depois foi carimbado do OftalmoFácil: a cerca deixa passar (regra B)
      partner = new_contact('Bia Parceira')
      card!(partner, novos)
      partner.update_columns(cevico_source_id: oftalmofacil.id) # rubocop:disable Rails/SkipsModelValidations
      talk([[:paciente, 'Oi', 30]], contact: partner)
      # consulta futura carimbada do parceiro
      booked = new_contact('Caio')
      future_consultation(booked).update_columns(cevico_source_id: oftalmofacil.id) # rubocop:disable Rails/SkipsModelValidations
      talk([[:paciente, 'Quero agendar', 60], [:ia, 'Agendado!', 59]], contact: booked)
      talk([[:paciente, 'Oi', 30]])

      list = described_class.list(account: account).payload
      expect(list[:total]).to eq(3)
      expect(list[:filas].find { |f| f[:key] == 'agendou' }[:total]).to eq(1)

      nums = numbers.payload
      expect(nums[:total]).to eq(2)
      expect(nums[:fora][:excluidas]).to eq(1)
      expect(nums[:agendaram][:total]).to eq(0)
    end
  end

  describe 'linhas' do
    it 'só sem atendimento e para você; quente → morno → frio, quem espera há mais tempo primeiro, até o teto', :aggregate_failures do
      stub_const('Crm::Triage::ROWS_CAP', 3)
      cold = talk([[:paciente, 'oi', 100 * 60]])
      warm = talk([[:paciente, 'oi', 10 * 60]])
      hot = talk([[:paciente, 'oi', 30]])
      paused = talk([[:paciente, 'Oi?', 20]])
      merge_attrs(paused, 'cevico_atendente_wa' => { 'paused' => true, 'reason' => 'botao', 'at' => 2.hours.ago.iso8601 })
      talk([[:paciente, 'Quanto custa?', 600], [:ia, 'R$ 150', 590]]) # follow-up: não entra nas linhas

      payload = triage.payload
      # retorno de 30/11: a temperatura vem antes da fila (o quente "para você" passa o morno sem dono)
      expect(payload[:rows].pluck(:conversation_id)).to eq([hot, paused, warm].map(&:display_id))
      expect(payload[:filas][1]).to include(total: 1, quentes: 1, mornos: 0, frios: 0, vistos: 0)

      list = triage.rows(fila: 'para_voce')
      expect(list[:total]).to eq(1)
      expect(list[:rows].first[:conversation_id]).to eq(paused.display_id)
      expect(triage.rows(fila: 'follow_up', sub: 'sem_resposta')[:total]).to eq(1)
    end
  end

  # 🧭 item 445: a linha leva a coluna do CRM e o responsável pela conversa
  describe 'coluna do CRM e responsável na linha' do
    it 'traz funil, coluna e cor do card e o nome de quem cuida', :aggregate_failures do
      contact = new_contact('Bia Lima')
      Crm::Contact.create!(contact: contact, pipeline: pipeline, stage: orcamento)
      conversation = talk([[:in, 'Oi, quero saber o valor', 30]], contact: contact)
      conversation.update!(assignee: user)
      row = row_of(conversation)
      expect(row[:crm]).to eq(etapa: 'Envio de Orçamento', funil: 'Funil CEVICO', cor: orcamento.color)
      expect(row[:responsavel]).to include(id: user.id, nome: user.available_name)
    end

    it 'sem card e sem responsável: os dois vêm vazios', :aggregate_failures do
      row = row_of(talk([[:in, 'Oi', 30]]))
      expect(row[:crm]).to be_nil
      expect(row[:responsavel]).to be_nil
    end
  end
end
