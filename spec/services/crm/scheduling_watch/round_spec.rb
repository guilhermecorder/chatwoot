require 'rails_helper'

# 🔎 item 433: a rodada do vigia do agendamento — registra sem duplicar, no
# modo lista não envia nada, no modo ativo retoma uma vez só (dentro da janela
# de 24 h e do horário), abre uma tarefa por caso e fecha quando a consulta entra.
RSpec.describe Crm::SchedulingWatch::Round do
  include ActiveJob::TestHelper

  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let!(:admin) { create(:user, account: account, role: :administrator, name: 'Guilherme') }
  let(:vaneide) { create(:user, account: account, role: :agent, name: 'Vaneide') }
  let(:agent_cfg) { { 'enabled' => true, 'mode' => 'live', 'inbox_ids' => [inbox.id], 'no_card' => true } }
  let(:watch_cfg) { { 'enabled' => true, 'mode' => 'ativo' } }
  let!(:settings) do
    CrmSetting.create!(account: account, ai_config: { 'agents' => { 'atendente_agendamento' => agent_cfg }, 'scheduling_watch' => watch_cfg })
  end
  let(:slot_taken) { Crm::ResponderAgentJob::SLOT_TAKEN_TEXT }
  let(:offer) { CrmSchedulingWatchHelpers::SLOT_OFFER }

  # segunda-feira 30/11/2026, 12:00 em São Paulo (15:00 UTC): dentro do horário da retomada
  around { |example| travel_to(Time.zone.parse('2026-11-30 15:00:00')) { example.run } }

  before do
    Rails.cache.clear
    stub_const('Crm::ResponderAgentJob::LIVE_ENABLED', true)
  end

  def patient(name = 'Ana Souza')
    contact = create(:contact, account: account, name: name, phone_number: "+55119#{rand(10_000_000..99_999_999)}")
    create(:conversation, account: account, inbox: inbox, contact: contact)
  end

  # caso 'sistema': o sistema recusou o horário e o paciente não respondeu
  def refused_case(minutes_ago: 190)
    conversation = patient
    watch_talk(conversation, [[:paciente, 'Quero agendar a avaliação', minutes_ago + 10], [:ia, offer, minutes_ago + 9],
                              [:paciente, 'Pode ser segunda às 08:00', minutes_ago], [:ia, slot_taken, minutes_ago - 1]])
    conversation
  end

  # caso 'equipe': a IA negou a unidade e o paciente sumiu
  def denied_case
    conversation = patient('Bruno Lima')
    watch_talk(conversation, [[:paciente, 'Quero marcar no Tatuapé essa semana', 200],
                              [:ia, 'Essa semana o Tatuapé está sem vaga. Na Paulista tenho segunda às 08:00.', 199]])
    conversation
  end

  def round!
    described_class.new(settings.reload).call
  end

  def events(type)
    Array(settings.reload.ai_config.dig('scheduling_watch_state', 'events')).select { |e| e['type'] == type }
  end

  def tasks_for(conversation)
    account.tasks.where(contact_id: conversation.contact_id, task_type: Crm::HandoffTask::TASK_TYPE)
  end

  describe 'com o vigia desligado' do
    let(:watch_cfg) { { 'enabled' => false, 'mode' => 'ativo' } }

    it 'não registra, não envia e não abre tarefa', :aggregate_failures do
      conversation = refused_case
      expect { round! }.not_to have_enqueued_job(Crm::ResponderAgentJob)
      expect(watch_stamp(conversation)).to be_blank
      expect(account.tasks.count).to eq(0)
    end
  end

  describe 'no modo lista' do
    let(:watch_cfg) { { 'enabled' => true, 'mode' => 'lista' } }

    it 'registra o caso e NÃO envia nada: nenhuma mensagem, nenhum job, nenhuma tarefa', :aggregate_failures do
      system_case = refused_case
      team_case = denied_case
      before_count = Message.count

      expect { round! }.not_to have_enqueued_job(Crm::ResponderAgentJob)
      expect(Message.count).to eq(before_count)
      expect(account.tasks.count).to eq(0)
      expect(watch_stamp(system_case)).to include('motivo' => 'horario_recusado', 'tipo' => 'sistema', 'status' => 'aberto', 'acao' => 'aguardando')
      expect(watch_stamp(team_case)).to include('motivo' => 'negado', 'tipo' => 'equipe', 'status' => 'aberto', 'acao' => 'aguardando')
    end

    it 'rodar duas vezes não duplica o caso nem a linha do registro', :aggregate_failures do
      conversation = refused_case
      first = round!
      detected_at = watch_stamp(conversation)['detectado_at']
      travel 15.minutes
      second = round!

      expect([first['novos'], second['novos']]).to eq([1, 0])
      expect(watch_stamp(conversation)['detectado_at']).to eq(detected_at)
      expect(events('vigia_caso').size).to eq(1)
      # a mesma linha aparece no registro do Atendente de Agendamento (card do agente)
      expect(settings.reload.ai_config.dig('atendente_agendamento_state', 'events').first).to include('type' => 'vigia_caso')
    end
  end

  describe 'no modo ativo, caso do tipo sistema' do
    it 'devolve a conversa ao Atendente de Agendamento UMA vez só, com nota e registro', :aggregate_failures do
      conversation = refused_case
      trigger = conversation.messages.where(message_type: :incoming).maximum(:id)
      floor = conversation.messages.maximum(:id)

      expect do
        round!
        travel 15.minutes
        round!
      end.to have_enqueued_job(Crm::ResponderAgentJob).with(conversation.id, trigger, 'atendente_agendamento').exactly(:once)

      stamp = watch_stamp(conversation)
      expect(stamp).to include('acao' => 'retomou', 'status' => 'aberto', 'msg' => trigger, 'floor' => floor)
      expect(conversation.messages.where(message_type: :activity).last.content).to include('Vigia do agendamento', 'Devolvi a conversa')
      expect(events('vigia_retomada').size).to eq(1)
      expect(settings.reload.ai_config.dig('scheduling_watch_state', 'days').values.last).to include('retomadas' => 1)
      # o gancho do atendente libera a resposta da retomada (a IA tinha falado por último)
      expect(Crm::ResponderAgentJob.already_replied?(conversation, trigger)).to be(false)
      expect(account.tasks.count).to eq(0)
    end

    it 'fora da janela de 24 h do WhatsApp não envia: fica "precisa de mensagem modelo"', :aggregate_failures do
      conversation = refused_case(minutes_ago: 30 * 60)

      expect { 2.times { round! } }.not_to have_enqueued_job(Crm::ResponderAgentJob)
      expect(watch_stamp(conversation)).to include('acao' => 'modelo', 'status' => 'aberto')
      expect(events('vigia_modelo').size).to eq(1)
      expect(account.tasks.count).to eq(0)
    end

    it 'de madrugada espera: a retomada só sai entre 8h e 21h de São Paulo', :aggregate_failures do
      conversation = refused_case(minutes_ago: 60)
      travel_to Time.zone.parse('2026-12-01 03:00:00') # 00:00 em São Paulo
      expect { round! }.not_to have_enqueued_job(Crm::ResponderAgentJob)
      expect(watch_stamp(conversation)).to include('acao' => 'aguardando')

      travel_to Time.zone.parse('2026-12-01 11:30:00') # 08:30 em São Paulo, ainda dentro das 24 h
      expect { round! }.to have_enqueued_job(Crm::ResponderAgentJob).exactly(:once)
    end

    it 'respeita o teto diário de retomadas (o resto fica aguardando)', :aggregate_failures do
      Cevico::SettingMerge.merge_key!(settings, :ai_config, 'scheduling_watch') { |cfg| cfg.merge('daily_cap' => 1) }
      2.times { refused_case }

      expect { 2.times { round! } }.to have_enqueued_job(Crm::ResponderAgentJob).exactly(:once)
      actions = account.conversations.map { |c| Crm::SchedulingWatch.stamp(c)['acao'] }
      expect(actions).to contain_exactly('retomou', 'aguardando')
    end

    it 'com o atendente fora do ar (sombra) não retoma: fica aguardando' do
      Cevico::SettingMerge.merge!(settings, :ai_config) do |cfg|
        cfg['agents']['atendente_agendamento']['mode'] = 'shadow'
        cfg
      end
      conversation = refused_case
      expect { round! }.not_to have_enqueued_job(Crm::ResponderAgentJob)
      expect(watch_stamp(conversation)).to include('acao' => 'aguardando')
    end

    it 'com a IA desligada na conversa (chavinha) não retoma: abre tarefa para a equipe', :aggregate_failures do
      conversation = refused_case
      Cevico::AttributeMerge.merge!(conversation) do |attrs|
        attrs.merge(Crm::ResponderAgentJob::STATE_KEY => { 'paused' => true, 'reason' => 'botao', 'at' => 3.hours.ago.iso8601 })
      end

      expect { round! }.not_to have_enqueued_job(Crm::ResponderAgentJob)
      expect(watch_stamp(conversation)).to include('acao' => 'tarefa')
      expect(tasks_for(conversation).count).to eq(1)
    end

    it 'não empilha em cima de mensagem que acabou de sair (espera a próxima rodada)' do
      conversation = refused_case
      watch_talk(conversation, [[:lembrete, 'Oi! Ainda quer agendar?', 5]])
      expect { round! }.not_to have_enqueued_job(Crm::ResponderAgentJob)
      expect(watch_stamp(conversation)).to include('acao' => 'aguardando')
    end

    it 'a IA não escreveu 30 min depois da retomada: o caso vira tarefa (ninguém fica sem ser visto)', :aggregate_failures do
      conversation = refused_case
      round!
      travel 45.minutes
      round!

      expect(watch_stamp(conversation)).to include('acao' => 'tarefa')
      expect(tasks_for(conversation).first.description).to include('A IA foi chamada para retomar e não escreveu')
    end

    it 'a IA respondeu à retomada: o caso segue como "retomou", sem tarefa', :aggregate_failures do
      conversation = refused_case
      round!
      watch_talk(conversation, [[:ia, 'Oi Ana! Tenho terça às 09:30, pode ser?', 0]])
      travel 45.minutes
      round!

      expect(watch_stamp(conversation)).to include('acao' => 'retomou', 'status' => 'aberto')
      expect(account.tasks.count).to eq(0)
    end
  end

  describe 'no modo ativo, caso do tipo equipe' do
    it 'abre UMA tarefa com motivo claro (duas rodadas, uma tarefa) e nunca chama a IA', :aggregate_failures do
      Cevico::SettingMerge.merge!(settings, :agenda_config) { |cfg| cfg.merge('attendance_owners' => { 'consulta_user_id' => vaneide.id }) }
      conversation = denied_case

      expect do
        round!
        travel 15.minutes
        round!
      end.not_to have_enqueued_job(Crm::ResponderAgentJob)

      tasks = tasks_for(conversation)
      expect(tasks.count).to eq(1)
      expect(tasks.first.title).to include('Bruno Lima', 'Quase agendou: Dia, horário ou unidade negados')
      expect(tasks.first.assignee).to eq(vaneide)
      expect(tasks.first.description.scan('Quase agendou').size).to eq(1)
      expect(watch_stamp(conversation)).to include('acao' => 'tarefa', 'task_id' => tasks.first.id)
      expect(conversation.messages.where(message_type: :activity).last.content).to include('Vigia do agendamento abriu a tarefa')
      expect(events('vigia_tarefa').size).to eq(1)
    end
  end

  describe 'o caso fecha sozinho' do
    let(:watch_cfg) { { 'enabled' => true, 'mode' => 'lista' } }

    it 'quando a consulta é gravada na Agenda', :aggregate_failures do
      conversation = refused_case
      round!
      account.tasks.create!(title: 'Consulta: Ana Souza', task_type: 'consulta', unit: 'paulista', creator: admin,
                            contact: conversation.contact, phone: conversation.contact.phone_number, due_at: 2.days.from_now)
      travel 15.minutes
      round!

      expect(watch_stamp(conversation)).to include('status' => 'agendou', 'fechado_motivo' => 'consulta gravada na Agenda')
      expect(events('vigia_agendou').size).to eq(1)
    end

    it 'quando alguém da equipe escreve na conversa' do
      conversation = refused_case
      round!
      travel 15.minutes
      watch_talk(conversation, [[:equipe, 'Oi Ana, aqui é a Vaneide', 0]], user: vaneide)
      round!
      expect(watch_stamp(conversation)).to include('status' => 'resolvido', 'fechado_motivo' => 'alguém da equipe assumiu a conversa')
    end

    it 'quando o paciente volta a conversar (e reabre como caso novo se ficar sem resposta)', :aggregate_failures do
      conversation = refused_case
      round!
      travel 15.minutes
      newer = watch_talk(conversation, [[:paciente, 'Oi, tem outro horário na terça?', 0]])
      round!
      expect(watch_stamp(conversation)).to include('status' => 'resolvido', 'fechado_motivo' => 'o paciente voltou a conversar')

      travel 40.minutes
      round!
      expect(watch_stamp(conversation)).to include('status' => 'aberto', 'motivo' => 'sem_resposta', 'msg' => newer.id)
    end

    it 'caso descartado não reabre enquanto o paciente não escrever de novo' do
      conversation = refused_case
      round!
      Crm::SchedulingWatch.mark!(conversation.reload, 'descartado', user: vaneide)
      travel 15.minutes
      round!
      expect(watch_stamp(conversation)).to include('status' => 'descartado')
    end

    it 'estava sem resposta, a IA respondeu e o sistema recusou o horário: reabre com o motivo novo', :aggregate_failures do
      conversation = patient
      watch_talk(conversation, [[:paciente, 'Quero agendar segunda às 08:00', 60]])
      round!
      expect(watch_stamp(conversation)).to include('status' => 'aberto', 'motivo' => 'sem_resposta')

      watch_talk(conversation, [[:ia, slot_taken, 0]]) # o resgate devolveu ao agente e o horário não validou
      travel 15.minutes
      round!
      expect(watch_stamp(conversation)).to include('status' => 'resolvido', 'fechado_motivo' => 'a conversa andou')

      travel 45.minutes
      round!
      expect(watch_stamp(conversation)).to include('status' => 'aberto', 'motivo' => 'horario_recusado')
    end

    it 'sai do alcance sem ninguém ver: fica na lista como expirado' do
      conversation = refused_case
      round!
      travel 73.hours
      round!
      expect(watch_stamp(conversation)).to include('status' => 'expirado')
    end
  end

  it 'conta "agendou depois da retomada" quando o paciente responde à retomada e depois marca', :aggregate_failures do
    conversation = refused_case
    round!
    watch_talk(conversation, [[:ia, 'Oi Ana! Tenho terça às 09:30, pode ser?', 0]])
    travel 10.minutes
    watch_talk(conversation, [[:paciente, 'Pode ser!', 0]])
    round!
    expect(watch_stamp(conversation)).to include('status' => 'resolvido')

    account.tasks.create!(title: 'Consulta: Ana Souza', task_type: 'consulta', unit: 'paulista', creator: admin,
                          contact: conversation.contact, phone: conversation.contact.phone_number, due_at: 1.day.from_now)
    travel 15.minutes
    round!
    rows = [Crm::SchedulingWatch.row(conversation.reload)]
    expect(Crm::SchedulingWatch.counts(rows)).to include(retomados: 1, agendaram_retomada: 1)
  end

  it 'nada para a caixa dos parceiros (Oftalmofácil) nem para o simulador', :aggregate_failures do
    Cevico::SettingMerge.merge!(settings, :agenda_config) { |cfg| cfg.merge('oftalmofacil' => { 'partner_inbox_ids' => [inbox.id] }) }
    conversation = refused_case
    expect { round! }.not_to have_enqueued_job(Crm::ResponderAgentJob)
    expect(watch_stamp(conversation)).to be_blank
    expect(Crm::SchedulingWatch.inbox_ids(account, settings.reload.ai_config)).to be_empty
  end
end
