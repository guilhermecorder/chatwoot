require 'rails_helper'

# 🔎 item 433: o job de 15 min do vigia do agendamento — desligado por padrão,
# sempre deixa o sinal de vida, uma rodada por conta de cada vez.
RSpec.describe Crm::SchedulingWatchJob do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:watch_cfg) { { 'enabled' => true, 'mode' => 'lista' } }
  let!(:settings) do
    CrmSetting.create!(account: account, ai_config: { 'agents' => { 'atendente_agendamento' => { 'inbox_ids' => [inbox.id] } },
                                                      'scheduling_watch' => watch_cfg })
  end

  def refused_case
    contact = create(:contact, account: account, name: 'Ana Souza', phone_number: '+5511977776666')
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
    watch_talk(conversation, [[:paciente, 'Quero agendar a avaliação', 200], [:ia, CrmSchedulingWatchHelpers::SLOT_OFFER, 199],
                              [:paciente, 'Pode ser segunda às 08:00', 190], [:ia, Crm::ResponderAgentJob::SLOT_TAKEN_TEXT, 189]])
    conversation
  end

  it 'está na agenda de 15 em 15 minutos e é vigiado pelo sinal de vida', :aggregate_failures do
    entry = YAML.load_file(Rails.root.join('config/schedule.yml'))['crm_scheduling_watch_job']
    expect(entry).to include('cron' => '*/15 * * * *', 'class' => 'Crm::SchedulingWatchJob')
    expect(Crm::CronHealth::JOBS['vigia_agendamento']).to include(schedule: 'crm_scheduling_watch_job')
  end

  it 'com o vigia ligado registra o caso, roda o aviso e deixa o sinal de vida', :aggregate_failures do
    conversation = refused_case
    allow(Crm::CronHealth).to receive(:ran!)
    notifier = instance_double(Crm::SchedulingWatch::Notifier, call: [])
    allow(Crm::SchedulingWatch::Notifier).to receive(:new).and_return(notifier)

    described_class.perform_now

    expect(watch_stamp(conversation)).to include('motivo' => 'horario_recusado', 'status' => 'aberto')
    expect(notifier).to have_received(:call)
    expect(Crm::CronHealth).to have_received(:ran!).with('vigia_agendamento')
    expect(settings.reload.ai_config.dig('scheduling_watch_state', 'last_run')).to include('novos' => 1, 'mode' => 'lista')
  end

  describe 'desligado (padrão)' do
    let(:watch_cfg) { { 'enabled' => false } }

    it 'não olha conversa nenhuma, mas deixa o sinal de vida', :aggregate_failures do
      conversation = refused_case
      allow(Crm::CronHealth).to receive(:ran!)
      allow(Crm::SchedulingWatch::Round).to receive(:new)

      described_class.perform_now

      expect(Crm::SchedulingWatch::Round).not_to have_received(:new)
      expect(watch_stamp(conversation)).to be_blank
      expect(Crm::CronHealth).to have_received(:ran!).with('vigia_agendamento')
    end
  end

  it 'conta sem a configuração do vigia nem entra na rodada' do
    settings.update_columns(ai_config: { 'agents' => {} }) # rubocop:disable Rails/SkipsModelValidations
    allow(Crm::SchedulingWatch::Round).to receive(:new)
    described_class.perform_now
    expect(Crm::SchedulingWatch::Round).not_to have_received(:new)
  end

  it '"Varrer agora" roda só a conta pedida e não mexe no sinal de vida do cron', :aggregate_failures do
    conversation = refused_case
    allow(Crm::CronHealth).to receive(:ran!)
    described_class.perform_now(account.id)
    expect(watch_stamp(conversation)).to include('status' => 'aberto')
    expect(Crm::CronHealth).not_to have_received(:ran!)
  end
end
