require 'rails_helper'

# 📡 item 434: a passada do radar do agendamento. Cada veredito e a sua ação;
# sombra não envia nem grava; a mesma passada duas vezes não repete nada;
# janela de 24 h, tetos e cercas. A leitura da IA é simulada (radar_reads).
RSpec.describe Crm::SchedulingRadar::Pass do
  include ActiveJob::TestHelper

  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let!(:admin) { create(:user, account: account, role: :administrator, name: 'Guilherme') }
  let(:vaneide) { create(:user, account: account, role: :agent, name: 'Vaneide') }
  let(:agent_cfg) { { 'enabled' => true, 'mode' => 'live', 'inbox_ids' => [inbox.id], 'no_card' => true } }
  let(:radar_cfg) { { 'enabled' => true, 'mode' => 'ativo' } }
  let!(:settings) do
    CrmSetting.create!(account: account, ai_config: { 'agents' => { 'atendente_agendamento' => agent_cfg }, 'scheduling_radar' => radar_cfg })
  end
  let(:offer) { CrmSchedulingWatchHelpers::SLOT_OFFER }
  let(:w) { Crm::SchedulingWatch }

  # segunda-feira 30/11/2026, 11:05 em São Paulo (14:05 UTC)
  around { |example| travel_to(Time.zone.parse('2026-11-30 14:05:00')) { example.run } }

  before do
    Rails.cache.clear
    stub_const('Crm::ResponderAgentJob::LIVE_ENABLED', true)
  end

  def patient(name = 'Ana Souza', box: inbox)
    contact = create(:contact, account: account, name: name, phone_number: "+55119#{rand(10_000_000..99_999_999)}")
    create(:conversation, account: account, inbox: box, contact: contact)
  end

  # parou na oferta há 4 h (dentro das 24 h do WhatsApp)
  def stalled(name = 'Ana Souza', minutes_ago: 240, text: 'Quero agendar a avaliação', box: inbox)
    conversation = patient(name, box: box)
    watch_talk(conversation, [[:paciente, text, minutes_ago + 5], [:ia, offer, minutes_ago]])
    conversation
  end

  def pass!(slot = '2026-11-30 11:00')
    described_class.new(settings.reload, slot: slot).call
  end

  def tasks_for(conversation)
    account.tasks.where(contact_id: conversation.contact_id, task_type: Crm::HandoffTask::TASK_TYPE)
  end

  def public_out(conversation)
    conversation.messages.where(message_type: :outgoing, private: false)
  end

  describe 'desligado (o padrão)' do
    let(:radar_cfg) { { 'mode' => 'ativo' } }

    it 'não lê, não registra e não age', :aggregate_failures do
      conversation = stalled
      radar_reads({})
      expect { expect(pass!).to be_nil }.not_to have_enqueued_job(Crm::ResponderAgentJob)
      expect(radar_stamp(conversation)).to be_blank
      expect(settings.reload.ai_config['scheduling_radar_state']).to be_nil
    end
  end

  describe 'modo sombra' do
    let(:radar_cfg) { { 'enabled' => true, 'mode' => 'sombra' } }

    it 'lê, decide e registra o que FARIA, sem enviar, sem gravar leitura e sem abrir tarefa', :aggregate_failures do
      resume = stalled('Ana Retoma', text: 'Quero agendar a avaliação sim')
      team = stalled('Bia Equipe', text: 'Estou com dor forte no olho')
      refused = stalled('Caio Recusa', text: 'Não tenho mais interesse, obrigado')
      later = stalled('Duda Adia', text: 'Vou pensar e depois eu vejo')
      radar_reads('agendar a avaliação sim' => radar_verdict('retomar', retomar_de: 'ofereceu dois horários e ele sumiu',
                                                                         temperatura: 'quente'),
                  'dor forte' => radar_verdict('equipe', motivo: 'dor no olho: avaliar', temperatura: 'fervendo'),
                  'mais interesse' => radar_verdict('encerrar', motivo: 'sem interesse', recusa_clara: true),
                  'Vou pensar' => radar_verdict('adiou'))
      before_messages = Message.count

      score = nil
      expect { score = pass! }.not_to have_enqueued_job(Crm::ResponderAgentJob)

      expect(score).to include('lidas' => 4, 'retomadas' => 1, 'equipe' => 1, 'encerradas' => 1, 'adiadas' => 1)
      expect(Message.count).to eq(before_messages)
      expect(account.tasks.count).to eq(0)
      expect([resume, team, refused, later].map { |c| followup_reading(c) }).to all(be_blank)
      expect(refused.contact.reload.label_list).to be_empty
      # a auditoria guarda o que leu, o que decidiu e o que faria
      expect(radar_stamp(resume)).to include('veredito' => 'retomar', 'acao' => 'retomou', 'feito' => false, 'modo' => 'sombra',
                                             'passada' => '2026-11-30 11:00', 'custo' => 0.0004)
      expect(radar_stamp(refused)).to include('veredito' => 'encerrar', 'acao' => 'encerrou', 'feito' => false)
      # 🌡️ item 438: a temperatura da leitura fica no detalhe; fora das três opções (ou ausente) = nil
      expect(radar_stamp(resume)['detalhe']).to include('temperatura' => 'quente')
      expect(radar_stamp(team)['detalhe']).to include('temperatura' => nil)
      expect(radar_stamp(refused)['detalhe']).to include('temperatura' => nil)
      # a lista "Quase agendou" mostra os casos que pedem ação e o que o radar faria
      expect(watch_stamp(resume)).to include('fonte' => 'radar', 'motivo' => 'retomar', 'status' => 'aberto', 'acao' => 'aguardando')
      expect(watch_stamp(resume)['faria']).to include('Devolveu ao Atendente para retomar')
      expect(watch_stamp(team)).to include('motivo' => 'equipe', 'tipo' => 'equipe')
      expect(watch_stamp(refused)).to be_blank
      # placar da passada
      entry = settings.reload.ai_config.dig('scheduling_radar_state', 'passes', '2026-11-30 11:00')
      expect(entry).to include('status' => 'ok', 'mode' => 'sombra', 'lidas' => 4, 'custo' => 0.0016)
    end

    it 'passada seguinte não lê de novo a conversa que não mudou nem conta de novo', :aggregate_failures do
      stalled
      radar_reads('Quero agendar' => radar_verdict('retomar', retomar_de: 'x'))
      pass!
      second = pass!('2026-11-30 14:00')
      expect(radar_reader_calls.size).to eq(1)
      expect(second).to include('lidas' => 0, 'retomadas' => 0)
      expect(second['puladas']).to include('ja_tratada' => 1)
    end

    it 'ao passar para o ativo, age com o veredito guardado (sem pagar outra leitura)', :aggregate_failures do
      conversation = stalled
      radar_reads('Quero agendar' => radar_verdict('retomar', retomar_de: 'x'))
      pass!
      Cevico::SettingMerge.merge_key!(settings, :ai_config, 'scheduling_radar') { |cfg| cfg.merge('mode' => 'ativo') }
      expect { pass!('2026-11-30 14:00') }.to have_enqueued_job(Crm::ResponderAgentJob).once
      expect(radar_reader_calls.size).to eq(1)
      expect(radar_stamp(conversation)).to include('acao' => 'retomou', 'feito' => true)
    end
  end

  describe 'retomar (modo ativo)' do
    it 'dentro das 24 h devolve a conversa ao Atendente com o aviso de onde retomar, uma vez só', :aggregate_failures do
      conversation = stalled
      last_in = conversation.messages.where(message_type: :incoming).last
      radar_reads('Quero agendar' => radar_verdict('retomar', retomar_de: 'ofereceu 30/11 08:00 e 01/12 09:30 na Paulista e ele não respondeu'))

      expect { pass! }.to have_enqueued_job(Crm::ResponderAgentJob).with(conversation.id, last_in.id, 'atendente_agendamento').once

      expect(public_out(conversation).count).to eq(1) # o radar não escreve ao paciente: quem escreve é o Atendente
      expect(watch_stamp(conversation)).to include('fonte' => 'radar', 'acao' => 'retomou', 'msg' => last_in.id)
      expect(w.resume_pending?(conversation.reload)).to be(true)
      line = w.resume_line(conversation)
      expect(line).to include('radar do agendamento', 'ofereceu 30/11 08:00 e 01/12 09:30 na Paulista', 'Nunca diga que está reservado')
      # o "já respondi" do Atendente não conta o balão antigo dele (piso da retomada)
      expect(Crm::ResponderAgentJob.already_replied?(conversation, last_in.id)).to be(false)
      # a leitura do radar vale para os robôs de follow-up
      expect(followup_reading(conversation)).to include('situacao' => 'aberta', 'fonte' => 'radar')
      expect(conversation.messages.where(message_type: :activity).last.content).to include('Radar do agendamento', 'Devolvi a conversa')
      expect(radar_stamp(conversation)).to include('acao' => 'retomou', 'feito' => true)
    end

    it 'rodar a MESMA passada duas vezes, ou outra logo depois, não devolve a conversa de novo', :aggregate_failures do
      stalled
      radar_reads('Quero agendar' => radar_verdict('retomar', retomar_de: 'x'))
      expect { pass! }.to have_enqueued_job(Crm::ResponderAgentJob).once
      expect { expect(pass!).to be_nil }.not_to have_enqueued_job(Crm::ResponderAgentJob) # mesmo horário: não roda
      expect { pass!('2026-11-30 14:00') }.not_to have_enqueued_job(Crm::ResponderAgentJob) # outra passada: já tratada
      expect(radar_reader_calls.size).to eq(1)
    end

    it 'a IA retomou, o paciente não respondeu: não insiste dentro das 24 h (espera a mensagem modelo)', :aggregate_failures do
      # (2 retomadas por dia liberadas: quem segura aqui é a regra "uma por silêncio do paciente")
      Cevico::SettingMerge.merge_key!(settings, :ai_config, 'scheduling_radar') { |cfg| cfg.merge('resumes_per_day' => 2) }
      conversation = stalled
      radar_reads('Quero agendar' => radar_verdict('retomar', retomar_de: 'x'))
      pass!
      create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing, sender: nil,
                       content: 'Oi Ana, ainda tenho os dois horários. Qual prefere?',
                       additional_attributes: { 'cevico_ia_agent' => 'atendente_agendamento' })

      travel_to(Time.zone.parse('2026-11-30 21:05:00')) # 18:05 do mesmo dia: a conversa mudou (a IA falou), lê de novo
      expect { pass!('2026-11-30 18:00') }.not_to have_enqueued_job(Crm::ResponderAgentJob)
      expect(radar_stamp(conversation)).to include('veredito' => 'retomar', 'acao' => 'aguardando', 'feito' => false)
      expect(radar_stamp(conversation)['nota']).to include('a IA já retomou')
      expect(radar_reader_calls.size).to eq(2)
    end

    it 'no máximo N retomadas por conversa por dia (padrão 1)', :aggregate_failures do
      conversation = stalled
      radar_reads('Quero agendar' => radar_verdict('retomar', retomar_de: 'x'), 'mudei de ideia' => radar_verdict('retomar', retomar_de: 'y'))
      expect { pass! }.to have_enqueued_job(Crm::ResponderAgentJob).once
      # o paciente responde e some de novo, no mesmo dia
      watch_talk(conversation, [[:paciente, 'mudei de ideia, pode ser à tarde?', -120], [:ia, 'Claro! Tenho 15:00 ou 16:10.', -121]])
      travel_to(Time.zone.parse('2026-11-30 21:05:00')) # 18:05
      expect { pass!('2026-11-30 18:00') }.not_to have_enqueued_job(Crm::ResponderAgentJob)
      expect(radar_stamp(conversation)).to include('acao' => 'aguardando', 'nota' => 'já retomou esta conversa hoje')
    end

    it 'IA pausada nesta conversa (chavinha): vira UMA tarefa para a equipe', :aggregate_failures do
      conversation = stalled
      Cevico::AttributeMerge.merge!(conversation) do |attrs|
        attrs.merge('cevico_atendente_wa' => { 'paused' => true, 'reason' => 'botao', 'at' => 5.hours.ago.iso8601 })
      end
      radar_reads('Quero agendar' => radar_verdict('retomar', retomar_de: 'x'))

      expect { pass! }.not_to have_enqueued_job(Crm::ResponderAgentJob)
      pass!('2026-11-30 14:00')
      expect(tasks_for(conversation).count).to eq(1)
      expect(watch_stamp(conversation)).to include('acao' => 'tarefa', 'tipo' => 'equipe')
    end

    it 'Atendente fora do ar: espera, sem marcar como tratada (a próxima passada tenta)', :aggregate_failures do
      conversation = stalled
      Cevico::SettingMerge.merge!(settings, :ai_config) { |cfg| cfg.deep_merge('agents' => { 'atendente_agendamento' => { 'mode' => 'shadow' } }) }
      radar_reads('Quero agendar' => radar_verdict('retomar', retomar_de: 'x'))
      expect { pass! }.not_to have_enqueued_job(Crm::ResponderAgentJob)
      expect(radar_stamp(conversation)).to include('acao' => 'aguardando', 'feito' => false)

      Cevico::SettingMerge.merge!(settings, :ai_config) { |cfg| cfg.deep_merge('agents' => { 'atendente_agendamento' => { 'mode' => 'live' } }) }
      expect { pass!('2026-11-30 14:00') }.to have_enqueued_job(Crm::ResponderAgentJob).once
    end
  end

  describe 'horário permitido (8h às 20h)' do
    it 'passada pedida fora do horário: no ativo espera; na sombra registra o que faria', :aggregate_failures do
      conversation = stalled
      radar_reads('Quero agendar' => radar_verdict('retomar', retomar_de: 'x'))
      travel_to(Time.zone.parse('2026-11-30 23:30:00')) # 20:30 em São Paulo
      expect { pass!('2026-11-30 20:30 manual') }.not_to have_enqueued_job(Crm::ResponderAgentJob)
      expect(radar_stamp(conversation)).to include('acao' => 'aguardando', 'nota' => 'fora do horário do radar (8h às 20h)')

      Cevico::SettingMerge.merge_key!(settings, :ai_config, 'scheduling_radar') { |cfg| cfg.merge('mode' => 'sombra') }
      expect { pass!('2026-11-30 20:31 manual') }.not_to have_enqueued_job(Crm::ResponderAgentJob)
      expect(radar_stamp(conversation)).to include('acao' => 'retomou', 'feito' => false)
    end
  end

  describe 'retomar fora das 24 h do WhatsApp (mensagem modelo)' do
    let(:channel) { create(:channel_whatsapp, account: account, sync_templates: false, validate_provider_config: false) }
    let(:whatsapp) { channel.inbox }
    let(:agent_cfg) { { 'enabled' => true, 'mode' => 'live', 'inbox_ids' => [whatsapp.id], 'no_card' => true } }
    let(:template) do
      { 'name' => 'retomar_agendamento', 'status' => 'APPROVED', 'language' => 'pt_BR', 'category' => 'MARKETING',
        'components' => [{ 'type' => 'HEADER', 'format' => 'TEXT', 'text' => 'Faltou só escolher o dia' },
                         { 'type' => 'BODY', 'text' => 'Oi, {{1}}! Aqui é o Guilherme, da CEVICO. Quer que eu te mande os próximos horários?' },
                         { 'type' => 'BUTTONS', 'buttons' => [{ 'type' => 'QUICK_REPLY', 'text' => 'Quero ver os horários' }] }] }
    end

    def old_stalled(name = 'Maria Clara Dias')
      stalled(name, minutes_ago: 30 * 60, box: whatsapp)
    end

    it 'envia o modelo da caixa com o nome do paciente, uma vez só, e marca a mensagem', :aggregate_failures do
      channel.update!(message_templates: [template])
      conversation = old_stalled
      radar_reads('Quero agendar' => radar_verdict('retomar', retomar_de: 'x'))

      expect { pass! }.not_to have_enqueued_job(Crm::ResponderAgentJob)
      pass!('2026-11-30 14:00')

      sent = conversation.messages.where("additional_attributes ->> 'cevico_radar_agendamento' = 'true'")
      expect(sent.count).to eq(1)
      expect(sent.first.content).to eq('Oi, Maria! Aqui é o Guilherme, da CEVICO. Quer que eu te mande os próximos horários?')
      expect(sent.first.additional_attributes['template_params']).to eq(
        'name' => 'retomar_agendamento', 'language' => 'pt_BR', 'category' => 'MARKETING', 'processed_params' => { 'body' => { '1' => 'Maria' } }
      )
      expect(radar_stamp(conversation)).to include('acao' => 'modelo', 'feito' => true)
      expect(watch_stamp(conversation)).to include('acao' => 'modelo_enviado')
      # a mensagem modelo do radar não vira "a clínica falou" para a leitura nem reinicia a cadência do follow-up
      expect(Crm::FollowupClosure.last_clinic(conversation).first).not_to eq(sent.first.id)
      expect(Crm::FollowupBotJob.new.send(:silence_anchor, conversation)).to be < sent.first.created_at
    end

    it 'sem modelo aprovado na caixa não envia nada e deixa o caso para a equipe ("precisa de mensagem modelo")', :aggregate_failures do
      conversation = old_stalled
      radar_reads('Quero agendar' => radar_verdict('retomar', retomar_de: 'x'))
      score = pass!
      expect(public_out(conversation).count).to eq(1)
      expect(score).to include('aguardando' => 1, 'modelos' => 0)
      expect(radar_stamp(conversation)).to include('acao' => 'precisa_modelo', 'feito' => false)
      expect(watch_stamp(conversation)).to include('acao' => 'modelo')
      expect(w.needs_team?(watch_stamp(conversation))).to be(true)
    end

    it 'respeita o ritmo: N modelos por caixa em cada passada; o resto sai na seguinte', :aggregate_failures do
      channel.update!(message_templates: [template])
      Cevico::SettingMerge.merge_key!(settings, :ai_config, 'scheduling_radar') { |cfg| cfg.merge('templates_per_pass' => 1) }
      first = old_stalled('Ana Um')
      second = old_stalled('Bia Dois')
      radar_reads('Quero agendar' => radar_verdict('retomar', retomar_de: 'x'))
      score = pass!
      marked = "additional_attributes ->> 'cevico_radar_agendamento' = 'true'"
      expect(score).to include('modelos' => 1, 'aguardando' => 1)
      expect(Message.where(conversation_id: [first.id, second.id]).where(marked).count).to eq(1)
      pass!('2026-11-30 14:00')
      expect(Message.where(conversation_id: [first.id, second.id]).where(marked).count).to eq(2)
    end

    it 'modelo com variável que o radar não sabe preencher não é enviado' do
      channel.update!(message_templates: [template.merge('components' => [{ 'type' => 'BODY', 'text' => 'Oi {{1}}, seu horário é {{2}}' }])])
      conversation = old_stalled
      radar_reads('Quero agendar' => radar_verdict('retomar', retomar_de: 'x'))
      pass!
      expect(radar_stamp(conversation)['nota']).to include('não sabe preencher')
    end
  end

  describe 'agendar_agora (modo ativo)' do
    let(:chosen) do
      { dia: '2026-12-03', hora: '09:45', unidade: 'paulista', evidencia: 'pode ser quinta 9:45 na Paulista', retomar_de: 'falta só gravar' }
    end

    def chose
      conversation = patient('Cris Machado')
      watch_talk(conversation, [[:paciente, 'Quero agendar', 300], [:ia, 'Tenho quinta 03/12 às 09:45 na Paulista. Pode ser?', 299],
                                [:paciente, 'pode ser quinta 9:45 na Paulista', 280], [:ia, 'Perfeito! Qual o seu nome completo?', 279]])
      conversation
    end

    it 'horário livre: devolve ao Atendente com o dia, a hora e a unidade escolhidos (quem grava é o caminho de sempre)', :aggregate_failures do
      conversation = chose
      allow(Crm::AgendaSlots).to receive(:slot_available?).and_return(true)
      radar_reads('pode ser quinta 9:45' => radar_verdict('agendar_agora', chosen))

      score = nil
      expect { score = pass! }.to have_enqueued_job(Crm::ResponderAgentJob).once
      expect(score).to include('agendar' => 1, 'retomadas' => 0)
      expect(account.tasks.where(task_type: 'consulta').count).to eq(0) # o radar não grava consulta sozinho
      line = w.resume_line(conversation.reload)
      expect(line).to include('JÁ ESCOLHEU 03/12 às 09:45 · Av. Paulista', 'pode ser quinta 9:45 na Paulista', 'O horário está LIVRE', 'AGENDE AGORA')
      expect(radar_stamp(conversation)).to include('acao' => 'agendar', 'feito' => true)
      expect(settings.reload.ai_config.dig('scheduling_radar_state', 'days', '2026-11-30')).to include('agendar' => 1)
    end

    it 'horário já ocupado: o aviso manda dizer a verdade e oferecer os 2 mais próximos' do
      conversation = chose
      allow(Crm::AgendaSlots).to receive(:slot_available?).and_return(false)
      radar_reads('pode ser quinta 9:45' => radar_verdict('agendar_agora', chosen))
      pass!
      expect(w.resume_line(conversation.reload)).to include('NÃO está mais livre', 'ofereça os 2 horários livres mais próximos')
    end

    it 'de ponta a ponta: o Atendente grava pela Agenda (trava, conferência e registro) e o vigia fecha o caso como agendou', :aggregate_failures do
      conversation = chose
      allow(Crm::AgendaSlots).to receive_messages(slot_available?: true, doctor_at: nil)
      radar_reads('pode ser quinta 9:45' => radar_verdict('agendar_agora', chosen))
      service = instance_double(Crm::ResponderAgentService, spent_usd: 0.0, script_version: 'v2', call: {
                                  mensagens: ['Deu certo, Cris! Sua avaliação ficou para quinta, 03/12, às 09:45 na Paulista.'], etapa: 'agendamento',
                                  agendar: true, leitura: 'gravar o horário escolhido',
                                  agendamento: { nome: 'Cris Machado', dia: '2026-12-03', hora: '09:45', unidade: 'paulista' }
                                })
      allow(Crm::ResponderAgentService).to receive(:new).and_return(service)
      allow_any_instance_of(Crm::ResponderAgentJob).to receive(:sleep) # rubocop:disable RSpec/AnyInstance

      perform_enqueued_jobs(only: Crm::ResponderAgentJob) { pass! }

      appointment = account.tasks.find_by(task_type: 'consulta', contact_id: conversation.contact_id)
      expect(appointment).to be_present
      expect(appointment.due_at.in_time_zone('America/Sao_Paulo').strftime('%d/%m %H:%M')).to eq('03/12 09:45')
      expect(public_out(conversation).last.content).to start_with('Deu certo, Cris!')

      Crm::SchedulingWatch::Round.new(settings.reload).call
      expect(watch_stamp(conversation)).to include('status' => 'agendou')
      # e o radar não olha mais para quem já tem consulta
      expect(pass!('2026-11-30 14:00')['puladas']).to include('ja_tem_consulta' => 1)
    end

    it 'teto diário de agendamentos pelo radar: o excedente vira tarefa para a equipe gravar à mão', :aggregate_failures do
      Cevico::SettingMerge.merge_key!(settings, :ai_config, 'scheduling_radar') { |cfg| cfg.merge('bookings_per_day' => 1) }
      allow(Crm::AgendaSlots).to receive(:slot_available?).and_return(true)
      first = chose
      second = chose
      radar_reads('pode ser quinta 9:45' => radar_verdict('agendar_agora', chosen))
      expect { pass! }.to have_enqueued_job(Crm::ResponderAgentJob).once
      expect(tasks_for(first).count + tasks_for(second).count).to eq(1)
    end
  end

  describe 'encerrar (modo ativo)' do
    it 'recusa clara: leitura "recusou" + etiqueta de perda no contato; nenhuma mensagem ao paciente', :aggregate_failures do
      conversation = stalled(text: 'Já fiz em outra clínica, não tenho interesse')
      radar_reads('outra clínica' => radar_verdict('encerrar', motivo: 'operou em outro lugar', recusa_clara: true))
      expect { pass! }.not_to have_enqueued_job(Crm::ResponderAgentJob)
      expect(public_out(conversation).count).to eq(1)
      expect(followup_reading(conversation)).to include('situacao' => 'recusou', 'fonte' => 'radar', 'motivo' => 'operou em outro lugar')
      expect(conversation.contact.reload.label_list).to include('perda_sem_interesse')
      expect(watch_stamp(conversation)).to be_blank
      expect(radar_stamp(conversation)).to include('acao' => 'encerrou', 'feito' => true)
      # o robô de follow-up obedece à leitura do radar
      plan = Crm::FollowupBotJob.new.send(:closure_check, instance_double(Crm::FollowupBot, account: account), conversation.reload, 4.hours.ago)
      expect(plan[:reason]).to eq('conversa_recusou')
    end

    it 'sem recusa clara: leitura "encerrada", SEM etiqueta', :aggregate_failures do
      conversation = stalled(text: 'Era só curiosidade mesmo, obrigada')
      radar_reads('curiosidade' => radar_verdict('encerrar', motivo: 'só queria saber o preço', recusa_clara: false))
      pass!
      expect(followup_reading(conversation)).to include('situacao' => 'encerrada')
      expect(conversation.contact.reload.label_list).to be_empty
    end
  end

  describe 'adiou (modo ativo)' do
    it 'com a data que o paciente deu: anota a chamada de volta para aquele dia, sem mensagem agora', :aggregate_failures do
      conversation = stalled(text: 'Só consigo depois do dia 15')
      radar_reads('depois do dia 15' => radar_verdict('adiou', voltar_em: '2026-12-16'))
      expect { pass! }.not_to have_enqueued_job(Crm::ResponderAgentJob)
      reading = followup_reading(conversation)
      expect(reading).to include('situacao' => 'adiada', 'fonte' => 'radar')
      expect(Time.zone.parse(reading['reativar_em']).in_time_zone('America/Sao_Paulo').strftime('%d/%m %H:%M')).to eq('16/12 09:00')
      expect(reading).not_to have_key('reativacao')
      expect(public_out(conversation).count).to eq(1)
    end

    it 'sem data: o prazo padrão (7 dias) contado da última fala do paciente', :aggregate_failures do
      conversation = stalled(text: 'Vou pensar', minutes_ago: 3 * 24 * 60)
      radar_reads('Vou pensar' => radar_verdict('adiou'))
      pass!
      at = Time.zone.parse(followup_reading(conversation)['reativar_em'])
      expect(at).to be_within(10.minutes).of(4.days.from_now)
    end

    it 'adiamento que o follow-up já tinha anotado: a data dele continua (nada de segunda chamada)', :aggregate_failures do
      conversation = stalled(text: 'Vou pensar')
      Crm::FollowupClosure.record!(conversation, 'key' => Crm::FollowupClosure.last_clinic(conversation).first, 'situacao' => 'adiada',
                                                 'at' => 3.hours.ago.iso8601, 'reativar_em' => 5.days.from_now.iso8601, 'fonte' => 'ia')
      radar_reads('Vou pensar' => radar_verdict('adiou', voltar_em: '2026-12-20'))
      pass!
      expect(Time.zone.parse(followup_reading(conversation)['reativar_em'])).to be_within(1.minute).of(5.days.from_now)
      expect(followup_reading(conversation)['fonte']).to eq('ia')
    end
  end

  describe 'equipe (modo ativo)' do
    it 'abre UMA tarefa com o resumo e não repete nas passadas seguintes', :aggregate_failures do
      conversation = stalled(text: 'Tenho ceratocone, vocês fazem encaixe no sábado?')
      radar_reads('ceratocone' => radar_verdict('equipe', motivo: 'ceratocone e pedido de sábado: avaliar encaixe'))
      pass!
      pass!('2026-11-30 14:00')
      travel_to(Time.zone.parse('2026-12-01 11:05:00'))
      pass!('2026-12-01 08:00')
      task = tasks_for(conversation).first
      expect(tasks_for(conversation).count).to eq(1)
      expect(task.title).to include('Radar: ceratocone e pedido de sábado')
      expect(task.description.scan('Radar do agendamento').size).to eq(1) # não complementou a mesma tarefa de novo
      expect(watch_stamp(conversation)).to include('acao' => 'tarefa', 'task_id' => task.id, 'tipo' => 'equipe')
      expect(radar_reader_calls.size).to eq(1)
    end
  end

  describe 'nada' do
    it 'não faz nada e fecha o caso que estava aberto', :aggregate_failures do
      conversation = stalled
      w.write_stamp!(conversation) { { 'motivo' => 'a_um_passo', 'tipo' => 'sistema', 'status' => 'aberto', 'acao' => 'aguardando', 'msg' => 1 } }
      radar_reads('Quero agendar' => radar_verdict('nada'))
      score = nil
      expect { score = pass! }.not_to have_enqueued_job(Crm::ResponderAgentJob)
      expect(score).to include('sem_acao' => 1)
      expect(watch_stamp(conversation)).to include('status' => 'resolvido')
      expect(followup_reading(conversation)).to be_blank
    end
  end

  describe 'cercas: quem não entra (e não gasta leitura)' do
    it 'IA desligada de vez, etiqueta de parada, consulta marcada, conversa andando e equipe conduzindo', :aggregate_failures do
      blocked = stalled('Bloqueado')
      Crm::AiBlock.block!(blocked.contact, user: admin, reason: 'pediu')
      labeled = stalled('Etiquetado')
      labeled.contact.add_labels(['perda_sem_interesse'])
      booked = stalled('Com Consulta')
      account.tasks.create!(title: 'Consulta: Com Consulta', task_type: 'consulta', status: :todo, due_at: 2.days.from_now,
                            contact: booked.contact, creator: admin)
      moving = stalled('Andando', minutes_ago: 10)
      team = patient('Com a Equipe')
      watch_talk(team, [[:paciente, 'Quero agendar', 200], [:equipe, 'Oi! Vou ver um encaixe e já te falo.', 60]], user: vaneide)
      radar_reads({})

      score = pass!
      expect(radar_reader_calls).to be_empty
      expect(score['puladas']).to include('fora_do_radar' => 1, 'etiqueta_de_parada' => 1, 'ja_tem_consulta' => 1, 'conversa_andando' => 1,
                                          'equipe_conduzindo' => 1)
      expect([blocked, labeled, booked, moving, team].map { |c| radar_stamp(c) }).to all(be_blank)
    end

    it 'mensagem de rotina da equipe ("salvar meu número") não conta como equipe conduzindo nem como conversa andando', :aggregate_failures do
      conversation = patient('Rotina')
      watch_talk(conversation, [[:paciente, 'Quero agendar', 200], [:ia, offer, 199],
                                [:equipe, 'Vou te pedir a gentileza de salvar meu número, pra me encontrar com mais facilidade.', 20]], user: vaneide)
      radar_reads('Quero agendar' => radar_verdict('retomar', retomar_de: 'x'))
      expect { pass! }.to have_enqueued_job(Crm::ResponderAgentJob).once
      expect(Crm::SchedulingRadar.transcript(Crm::SchedulingRadar.view(conversation))).to include('EQUIPE (mensagem padrão, sem conteúdo)')
    end

    it '"me chama mais pra frente" (perda_momento_futuro) não barra a leitura' do
      conversation = stalled(text: 'Me chama mais pra frente')
      conversation.contact.add_labels(['perda_momento_futuro'])
      radar_reads('mais pra frente' => radar_verdict('adiou'))
      pass!
      expect(followup_reading(conversation)).to include('situacao' => 'adiada')
    end

    it 'caixa de parceiro e do simulador, coluna fora do radar e fala fora do alcance não entram', :aggregate_failures do
      pipeline = Crm::Pipeline.create!(account: account, name: 'Funil')
      mine = Crm::Stage.create!(pipeline: pipeline, name: 'Envio de Orçamento', position: 1)
      other = Crm::Stage.create!(pipeline: pipeline, name: 'Consulta Realizada', position: 5)
      Cevico::SettingMerge.merge!(settings, :ai_config) do |cfg|
        cfg.deep_merge('agents' => { 'atendente_agendamento' => { 'stage_ids' => [mine.id] } })
      end
      inside = stalled('Na Coluna')
      Crm::Contact.create!(pipeline: pipeline, stage: mine, contact: inside.contact)
      outside = stalled('Outra Coluna')
      Crm::Contact.create!(pipeline: pipeline, stage: other, contact: outside.contact)
      elsewhere = stalled('Outra Caixa', box: create(:inbox, account: account))
      old = stalled('Antigo', minutes_ago: 9 * 24 * 60)
      radar_reads('Quero agendar' => radar_verdict('nada'))

      score = pass!
      expect(score).to include('candidatas' => 1, 'lidas' => 1)
      expect(radar_stamp(inside)).to be_present
      expect([outside, elsewhere, old].map { |c| radar_stamp(c) }).to all(be_blank)
    end
  end

  describe 'tetos e falhas' do
    it 'teto diário de mensagens por caixa: o excedente espera', :aggregate_failures do
      Cevico::SettingMerge.merge_key!(settings, :ai_config, 'scheduling_radar') { |cfg| cfg.merge('messages_per_inbox' => 1) }
      stalled('Ana Um')
      stalled('Bia Dois')
      radar_reads('Quero agendar' => radar_verdict('retomar', retomar_de: 'x'))
      score = nil
      expect { score = pass! }.to have_enqueued_job(Crm::ResponderAgentJob).once
      expect(score).to include('retomadas' => 1, 'aguardando' => 1)
    end

    it 'teto de leituras por passada: o resto fica para a seguinte', :aggregate_failures do
      Cevico::SettingMerge.merge_key!(settings, :ai_config, 'scheduling_radar') { |cfg| cfg.merge('reads_per_pass' => 20) }
      stub_const('Crm::SchedulingRadar::LIMITS', Crm::SchedulingRadar::LIMITS.merge('reads_per_pass' => [1, 1, 600]))
      Cevico::SettingMerge.merge_key!(settings, :ai_config, 'scheduling_radar') { |cfg| cfg.merge('reads_per_pass' => 1) }
      stalled('Ana Um')
      stalled('Bia Dois')
      radar_reads('Quero agendar' => radar_verdict('nada'))
      expect(pass!).to include('lidas' => 1)
      expect(pass!('2026-11-30 14:00')).to include('lidas' => 1)
    end

    it 'a IA falhou: nada acontece nesta conversa e a passada seguinte tenta de novo (sem regra de texto de reserva)', :aggregate_failures do
      conversation = stalled
      answers = [{ error: 'timeout' }, { error: 'timeout' }, radar_verdict('retomar', retomar_de: 'x')] # falha, nova tentativa falha, depois lê
      radar_reads('Quero agendar' => -> { answers.shift })
      score = nil
      expect { score = pass! }.not_to have_enqueued_job(Crm::ResponderAgentJob)
      expect(score).to include('erros' => 1, 'lidas' => 0)
      expect(radar_stamp(conversation)).to be_blank
      expect { pass!('2026-11-30 14:00') }.to have_enqueued_job(Crm::ResponderAgentJob).once
    end

    it 'falha passageira da IA: tenta mais uma vez na mesma passada; sem chave não repete', :aggregate_failures do
      stalled
      answers = [{ error: 'A IA não devolveu conteúdo (resposta vazia). Tente de novo.' }, radar_verdict('retomar', retomar_de: 'x')]
      radar_reads('Quero agendar' => -> { answers.shift })
      expect(pass!).to include('lidas' => 1, 'erros' => 0)
      expect(radar_reader_calls.size).to eq(2)

      stalled('Sem Chave', text: 'Queria marcar consulta')
      radar_reads('Queria marcar' => { error: 'sem chave da API para o motor do radar' }, 'Quero agendar' => radar_verdict('nada'))
      expect(pass!('2026-11-30 14:00')).to include('erros' => 1)
      expect(radar_reader_calls.count('Queria marcar')).to eq(1)
    end

    it 'caso marcado como "Visto" pela equipe: o radar não age', :aggregate_failures do
      conversation = stalled
      radar_reads('Quero agendar' => radar_verdict('retomar', retomar_de: 'x'))
      Cevico::SettingMerge.merge_key!(settings, :ai_config, 'scheduling_radar') { |cfg| cfg.merge('mode' => 'sombra') }
      pass!
      w.mark!(conversation.reload, 'visto', user: vaneide)
      Cevico::SettingMerge.merge_key!(settings, :ai_config, 'scheduling_radar') { |cfg| cfg.merge('mode' => 'ativo') }
      expect { pass!('2026-11-30 14:00') }.not_to have_enqueued_job(Crm::ResponderAgentJob)
      expect(radar_stamp(conversation)['nota']).to include('visto')
    end
  end
end
