require 'rails_helper'

# 📡 item 434: configuração, horários das passadas e a convivência do radar do
# agendamento com o vigia (rodada de 15 min), o aviso às responsáveis e o job.
RSpec.describe Crm::SchedulingRadar do
  include ActiveJob::TestHelper

  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let!(:admin) { create(:user, account: account, role: :administrator, name: 'Guilherme') }
  let(:vaneide) { create(:user, account: account, role: :agent, name: 'Vaneide') }
  let(:agent_cfg) { { 'enabled' => true, 'mode' => 'live', 'inbox_ids' => [inbox.id], 'no_card' => true } }
  let(:radar_cfg) { { 'enabled' => true, 'mode' => 'ativo' } }
  let(:watch_cfg) { { 'enabled' => true, 'mode' => 'ativo' } }
  let!(:settings) do
    CrmSetting.create!(account: account, ai_config: { 'agents' => { 'atendente_agendamento' => agent_cfg }, 'scheduling_radar' => radar_cfg,
                                                      'scheduling_watch' => watch_cfg })
  end
  let(:offer) { CrmSchedulingWatchHelpers::SLOT_OFFER }
  let(:w) { Crm::SchedulingWatch }

  before do
    Rails.cache.clear
    stub_const('Crm::ResponderAgentJob::LIVE_ENABLED', true)
  end

  # horário de São Paulo → UTC (30/11/2026 é segunda-feira)
  def at(text)
    described_class::TZ.parse(text).utc
  end

  def stalled(name = 'Ana Souza', minutes_ago: 240)
    contact = create(:contact, account: account, name: name, phone_number: "+55119#{rand(10_000_000..99_999_999)}")
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
    watch_talk(conversation, [[:paciente, 'Quero agendar a avaliação', minutes_ago + 5], [:ia, offer, minutes_ago]])
    conversation
  end

  describe 'configuração' do
    it 'desligado por padrão, em sombra, com as 4 passadas, dias úteis, 7 dias de alcance e o motor barato', :aggregate_failures do
      cfg = described_class.config({})
      expect(cfg).to include('enabled' => false, 'mode' => 'sombra', 'times' => %w[08:00 11:00 14:00 18:00], 'weekend' => false,
                             'stage_ids' => nil, 'no_card' => true, 'model' => 'gpt-6-luna', 'template' => 'retomar_agendamento',
                             'days' => 7, 'resumes_per_day' => 1, 'messages_per_inbox' => 30, 'bookings_per_day' => 15)
    end

    it 'só aceita valor válido: modo conhecido, horário entre 8h e 20h, limites dentro da faixa', :aggregate_failures do
      cfg = described_class.config('scheduling_radar' => { 'enabled' => 'sim', 'mode' => 'turbo', 'times' => ['7:30', '9:15', '21:00', 'x', '9:15'],
                                                           'days' => 90, 'resumes_per_day' => -3, 'model' => 'modelo inventado',
                                                           'template' => 'Meu Modelo!', 'stage_ids' => %w[2 x] })
      expect(cfg).to include('enabled' => false, 'mode' => 'sombra', 'times' => ['09:15'], 'days' => 30, 'resumes_per_day' => 0,
                             'model' => 'gpt-6-luna', 'template' => 'meumodelo', 'stage_ids' => [2])
    end
  end

  describe 'horários das passadas' do
    let(:cfg) { described_class.config('scheduling_radar' => radar_cfg) }

    it 'a passada fica na vez do horário marcado até 1h30 depois, só em dia útil', :aggregate_failures do
      expect(described_class.due_slot(cfg, at('2026-11-30 07:59'))).to be_nil
      expect(described_class.due_slot(cfg, at('2026-11-30 08:00'))).to eq('2026-11-30 08:00')
      expect(described_class.due_slot(cfg, at('2026-11-30 09:29'))).to eq('2026-11-30 08:00')
      expect(described_class.due_slot(cfg, at('2026-11-30 09:31'))).to be_nil
      expect(described_class.due_slot(cfg, at('2026-11-30 18:15'))).to eq('2026-11-30 18:00')
      expect(described_class.due_slot(cfg, at('2026-11-28 11:00'))).to be_nil # sábado
      expect(described_class.due_slot(cfg.merge('weekend' => true), at('2026-11-28 11:00'))).to eq('2026-11-28 11:00')
    end

    it 'a última passada marcada antes de agora (na segunda cedo é a de sexta às 18h)', :aggregate_failures do
      expect(described_class.last_scheduled(cfg, at('2026-11-30 12:10')).last).to eq('2026-11-30 11:00')
      expect(described_class.last_scheduled(cfg, at('2026-11-30 07:30')).last).to eq('2026-11-27 18:00')
    end
  end

  describe 'a rodada de 15 min do vigia com o radar ligado' do
    it 'as regras de texto ficam em repouso: nenhum caso novo nasce delas e o vigia não inicia ação', :aggregate_failures do
      contact = create(:contact, account: account, name: 'Regra', phone_number: '+5511977776666')
      conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
      watch_talk(conversation, [[:paciente, 'Quero agendar a avaliação', 200], [:ia, offer, 199],
                                [:paciente, 'Pode ser segunda às 08:00', 190], [:ia, Crm::ResponderAgentJob::SLOT_TAKEN_TEXT, 189]])
      travel_to(at('2026-11-30 12:00')) do
        expect { Crm::SchedulingWatch::Round.new(settings.reload).call }.not_to have_enqueued_job(Crm::ResponderAgentJob)
        expect(watch_stamp(conversation)).to be_blank
      end
    end

    it 'fecha o caso do radar quando a equipe assume ou o paciente volta, e conta quem agendou depois da retomada', :aggregate_failures do
      travel_to(at('2026-11-30 11:05')) do
        taken = stalled('Equipe Assumiu')
        back = stalled('Paciente Voltou')
        radar_reads('Quero agendar' => radar_verdict('retomar', retomar_de: 'x'))
        Crm::SchedulingRadar::Pass.new(settings.reload, slot: '2026-11-30 11:00').call
        watch_talk(taken, [[:equipe, 'Oi! Aqui é a Vaneide, vou te ajudar a marcar.', -10]], user: vaneide)
        watch_talk(back, [[:paciente, 'Oi, pode ser amanhã cedo', -10]])
      end
      travel_to(at('2026-11-30 11:20')) do
        taken = Conversation.joins(:contact).find_by(contacts: { name: 'Equipe Assumiu' })
        back = Conversation.joins(:contact).find_by(contacts: { name: 'Paciente Voltou' })
        Crm::SchedulingWatch::Round.new(settings.reload).call
        expect(watch_stamp(taken)).to include('status' => 'resolvido', 'fechado_motivo' => 'alguém da equipe assumiu a conversa')
        expect(watch_stamp(back)).to include('status' => 'resolvido', 'fechado_motivo' => 'o paciente voltou a conversar')

        account.tasks.create!(title: 'Consulta: Paciente Voltou', task_type: 'consulta', status: :todo, due_at: 2.days.from_now,
                              contact: back.contact, creator: admin)
        Crm::SchedulingWatch::Round.new(settings.reload).call
        expect(watch_stamp(back)).to include('status' => 'agendou', 'fechado_motivo' => 'agendou depois da retomada')
      end
    end

    it 'a retomada pedida pelo radar não saiu em 30 min: vira tarefa para a equipe', :aggregate_failures do
      travel_to(at('2026-11-30 11:05')) do
        stalled
        radar_reads('Quero agendar' => radar_verdict('retomar', retomar_de: 'x'))
        Crm::SchedulingRadar::Pass.new(settings.reload, slot: '2026-11-30 11:00').call
      end
      travel_to(at('2026-11-30 11:45')) do
        conversation = account.conversations.last
        Crm::SchedulingWatch::Round.new(settings.reload).call
        expect(watch_stamp(conversation)).to include('acao' => 'tarefa')
        expect(account.tasks.where(contact_id: conversation.contact_id, task_type: Crm::HandoffTask::TASK_TYPE).count).to eq(1)
      end
    end

    it 'caso do radar em sombra fica só na lista (o vigia ativo não age nele)', :aggregate_failures do
      Cevico::SettingMerge.merge_key!(settings, :ai_config, 'scheduling_radar') { |cfg| cfg.merge('mode' => 'sombra') }
      travel_to(at('2026-11-30 11:05')) do
        stalled
        radar_reads('Quero agendar' => radar_verdict('retomar', retomar_de: 'x'))
        Crm::SchedulingRadar::Pass.new(settings.reload, slot: '2026-11-30 11:00').call
      end
      travel_to(at('2026-11-30 11:45')) do
        conversation = account.conversations.last
        expect { Crm::SchedulingWatch::Round.new(settings.reload).call }.not_to have_enqueued_job(Crm::ResponderAgentJob)
        expect(watch_stamp(conversation)).to include('status' => 'aberto', 'acao' => 'aguardando')
        expect(account.tasks.count).to eq(0)
      end
    end
  end

  describe 'os jobs' do
    it 'a rodada de 15 min pede a passada quando chega o horário, uma vez por horário, e nunca com o radar desligado', :aggregate_failures do
      allow(Crm::CronHealth).to receive(:ran!)
      travel_to(at('2026-11-30 11:00')) do
        expect { Crm::SchedulingWatchJob.perform_now }.to have_enqueued_job(Crm::SchedulingRadarJob).with(account.id, '2026-11-30 11:00')
      end
      travel_to(at('2026-11-30 10:45')) { expect { Crm::SchedulingWatchJob.perform_now }.not_to have_enqueued_job(Crm::SchedulingRadarJob) }
      travel_to(at('2026-11-28 11:00')) { expect { Crm::SchedulingWatchJob.perform_now }.not_to have_enqueued_job(Crm::SchedulingRadarJob) }

      Cevico::SettingMerge.merge_key!(settings, :ai_config, 'scheduling_radar_state') do |state|
        state.merge('passes' => { '2026-11-30 14:00' => { 'status' => 'ok', 'mode' => 'ativo' } })
      end
      travel_to(at('2026-11-30 14:15')) { expect { Crm::SchedulingWatchJob.perform_now }.not_to have_enqueued_job(Crm::SchedulingRadarJob) }

      Cevico::SettingMerge.merge_key!(settings, :ai_config, 'scheduling_radar') { |cfg| cfg.merge('enabled' => false) }
      travel_to(at('2026-11-30 18:00')) { expect { Crm::SchedulingWatchJob.perform_now }.not_to have_enqueued_job(Crm::SchedulingRadarJob) }
    end

    it 'o job da passada roda a passada e, logo depois, o aviso às responsáveis', :aggregate_failures do
      pass = instance_double(Crm::SchedulingRadar::Pass, call: { 'lidas' => 0 })
      notifier = instance_double(Crm::SchedulingWatch::Notifier, call: [])
      allow(Crm::SchedulingRadar::Pass).to receive(:new).and_return(pass)
      allow(Crm::SchedulingWatch::Notifier).to receive(:new).and_return(notifier)

      Crm::SchedulingRadarJob.perform_now(account.id, '2026-11-30 11:00')

      expect(Crm::SchedulingRadar::Pass).to have_received(:new).with(an_instance_of(CrmSetting), slot: '2026-11-30 11:00')
      expect(pass).to have_received(:call)
      expect(notifier).to have_received(:call).with(after_pass: true)
    end

    it 'com o radar desligado o job da passada não faz nada' do
      Cevico::SettingMerge.merge_key!(settings, :ai_config, 'scheduling_radar') { |cfg| cfg.merge('enabled' => false) }
      allow(Crm::SchedulingRadar::Pass).to receive(:new)
      Crm::SchedulingRadarJob.perform_now(account.id, '2026-11-30 11:00')
      expect(Crm::SchedulingRadar::Pass).not_to have_received(:new)
    end
  end

  describe 'aviso às responsáveis' do
    let(:notice_inbox) do
      create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false).inbox
    end
    let(:watch_cfg) do
      { 'enabled' => true, 'mode' => 'lista',
        'notify' => { 'enabled' => true, 'inbox_id' => notice_inbox.id, 'message_preview' => w::SUGGESTED_TEMPLATE['body'],
                      'template_params' => w::SUGGESTED_TEMPLATE.slice('name', 'language', 'category'),
                      'phases' => { 'agendamento' => { 'name' => 'Vaneide', 'phone' => '+5511900001111', 'enabled' => true } } } }
    end

    def open_case!(motivo, tipo, acao = 'aguardando')
      contact = create(:contact, account: account, name: 'Paciente', phone_number: "+55119#{rand(10_000_000..99_999_999)}")
      conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
      w.write_stamp!(conversation) do |_old|
        { 'fonte' => 'radar', 'motivo' => motivo, 'tipo' => tipo, 'fase' => 'agendamento', 'status' => 'aberto', 'acao' => acao,
          'detectado_at' => Time.current.utc.iso8601 }
      end
    end

    def notices
      Message.where(inbox_id: notice_inbox.id, message_type: :outgoing)
    end

    it 'espera a passada do mesmo horário e sai logo depois dela, só com o que sobrou para gente', :aggregate_failures do
      open_case!('retomar', 'sistema')            # a IA conduz: não entra no aviso
      open_case!('retomar', 'sistema', 'retomou') # idem
      open_case!('equipe', 'equipe')
      open_case!('agendar_agora', 'sistema', 'tarefa')
      open_case!('retomar', 'sistema', 'modelo')

      # a rodada de 15 min chega antes da passada: o aviso espera
      expect(Crm::SchedulingWatch::Notifier.new(settings.reload, now: at('2026-11-30 11:00')).call).to eq([])
      expect(notices.count).to eq(0)

      result = Crm::SchedulingWatch::Notifier.new(settings.reload, now: at('2026-11-30 11:07')).call(after_pass: true)
      expect(result).to eq([{ fase: 'agendamento', status: 'enviado', count: 3 }])
      expect(notices.last.content).to include('Você tem 3 paciente(s)', '1 esperando uma pessoa da equipe')
      # e não repete na rodada seguinte
      expect(Crm::SchedulingWatch::Notifier.new(settings.reload, now: at('2026-11-30 11:15')).call).to eq([])
      expect(notices.count).to eq(1)
    end

    it 'se a passada não terminar em 40 min, o aviso sai mesmo assim pela rodada de 15 min' do
      open_case!('equipe', 'equipe')
      expect(Crm::SchedulingWatch::Notifier.new(settings.reload, now: at('2026-11-30 11:30')).call).to eq([])
      expect(Crm::SchedulingWatch::Notifier.new(settings.reload, now: at('2026-11-30 11:45')).call.first).to include(status: 'enviado')
    end
  end
end
