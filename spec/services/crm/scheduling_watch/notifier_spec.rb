require 'rails_helper'

# 🔔 item 433: aviso por WhatsApp para a responsável às 11h e às 14h (dias
# úteis). Só com caso em aberto, uma vez por horário por pessoa, nunca com o
# vigia desligado e nunca sem caixa/modelo configurados.
RSpec.describe Crm::SchedulingWatch::Notifier do
  let(:account) { create(:account) }
  let(:patient_inbox) { create(:inbox, account: account) }
  let(:notice_inbox) do
    create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false).inbox
  end
  # o modelo sugerido na tela (texto aprovado pelo dono em 30/11)
  let(:template) { Crm::SchedulingWatch::SUGGESTED_TEMPLATE.slice('name', 'language', 'category') }
  let(:preview) { Crm::SchedulingWatch::SUGGESTED_TEMPLATE['body'] }
  let(:notify_cfg) do
    { 'enabled' => true, 'inbox_id' => notice_inbox.id, 'template_params' => template, 'message_preview' => preview,
      'phases' => { 'agendamento' => { 'name' => 'Vaneide', 'phone' => '+5511900001111', 'enabled' => true },
                    'conducao' => { 'name' => 'Natália', 'phone' => '+5511900002222', 'enabled' => true } } }
  end
  let(:watch_cfg) { { 'enabled' => true, 'mode' => 'lista', 'notify' => notify_cfg } }
  let!(:settings) do
    CrmSetting.create!(account: account, ai_config: { 'agents' => { 'atendente_agendamento' => { 'inbox_ids' => [patient_inbox.id] } },
                                                      'scheduling_watch' => watch_cfg })
  end

  before { Rails.cache.clear }

  # horário de São Paulo → UTC (30/11/2026 é segunda-feira)
  def at(text)
    Crm::SchedulingWatch::TZ.parse(text).utc
  end

  def open_case!(motivo = 'horario_recusado', name: 'Ana Souza')
    contact = create(:contact, account: account, name: name, phone_number: "+55119#{rand(10_000_000..99_999_999)}")
    conversation = create(:conversation, account: account, inbox: patient_inbox, contact: contact)
    Crm::SchedulingWatch.write_stamp!(conversation) do |_old|
      { 'motivo' => motivo, 'tipo' => 'sistema', 'fase' => 'agendamento', 'status' => 'aberto', 'acao' => 'aguardando',
        'detectado_at' => Time.current.utc.iso8601 }
    end
    conversation
  end

  def notify!(now)
    described_class.new(settings.reload, now: now).call
  end

  def notices
    Message.where(inbox_id: notice_inbox.id, message_type: :outgoing)
  end

  it 'às 11h e às 14h manda a mensagem modelo para a responsável, com nome, quantidade e resumo', :aggregate_failures do
    open_case!
    open_case!('horario_recusado', name: 'Bia')
    open_case!('sem_resposta', name: 'Caio')

    expect(notify!(at('2026-11-30 11:00'))).to eq([{ fase: 'agendamento', status: 'enviado', count: 3 }])
    message = notices.last
    expect(message.content).to eq('Oi, Vaneide! Você tem 3 paciente(s) esperando para agendar no Meu Painel: ' \
                                  '2 com horário recusado, 1 sem resposta. Dá uma olhada quando puder?')
    expect(message.additional_attributes['template_params']).to include('name' => 'aviso_equipe_pacientes_aguardando', 'language' => 'pt_BR')
    expect(message.additional_attributes.dig('template_params', 'processed_params', 'body'))
      .to eq('1' => 'Vaneide', '2' => '3', '3' => '2 com horário recusado, 1 sem resposta')
    expect(message.conversation.contact.phone_number).to eq('+5511900001111')

    expect(notify!(at('2026-11-30 14:05')).first).to include(status: 'enviado')
    expect(notices.count).to eq(2)
  end

  it 'não repete: no mesmo horário a mesma pessoa recebe um aviso só', :aggregate_failures do
    open_case!
    notify!(at('2026-11-30 11:00'))
    expect(notify!(at('2026-11-30 11:15'))).to eq([])
    expect(notify!(at('2026-11-30 11:45'))).to eq([])
    expect(notices.count).to eq(1)
  end

  it 'fora dos horários (ou mais de 1 hora depois) e no fim de semana não envia', :aggregate_failures do
    open_case!
    expect(notify!(at('2026-11-30 10:45'))).to eq([])
    expect(notify!(at('2026-11-30 12:15'))).to eq([])
    expect(notify!(at('2026-11-28 11:00'))).to eq([]) # sábado
    expect(notices.count).to eq(0)
  end

  it 'sem caso em aberto não envia (visto, descartado e agendou não contam)', :aggregate_failures do
    conversation = open_case!
    Crm::SchedulingWatch.mark!(conversation, 'visto', user: create(:user, account: account))
    expect(notify!(at('2026-11-30 11:00'))).to eq([])
    expect(notices.count).to eq(0)
  end

  it 'fase sem caso (condução e cirurgia, nesta versão) nunca recebe aviso' do
    open_case!
    notify!(at('2026-11-30 11:00'))
    expect(Contact.where(account_id: account.id, phone_number: '+5511900002222')).to be_empty
  end

  describe 'com o vigia desligado' do
    let(:watch_cfg) { { 'enabled' => false, 'notify' => notify_cfg } }

    it 'não envia' do
      open_case!
      expect(notify!(at('2026-11-30 11:00'))).to eq([])
      expect(notices.count).to eq(0)
    end
  end

  describe 'com o aviso desligado' do
    let(:watch_cfg) { { 'enabled' => true, 'notify' => notify_cfg.merge('enabled' => false) } }

    it 'não envia' do
      open_case!
      expect(notify!(at('2026-11-30 11:00'))).to eq([])
      expect(notices.count).to eq(0)
    end
  end

  describe 'sem modelo configurado' do
    let(:watch_cfg) { { 'enabled' => true, 'notify' => notify_cfg.merge('template_params' => {}) } }

    it 'não envia e registra o motivo (uma linha só por horário)', :aggregate_failures do
      open_case!
      expect(notify!(at('2026-11-30 11:00')).first).to include(status: 'pulou', reason: 'sem mensagem modelo escolhida para o aviso')
      notify!(at('2026-11-30 11:15'))
      expect(notices.count).to eq(0)
      skipped = settings.reload.ai_config.dig('scheduling_watch_state', 'events').select { |e| e['type'] == 'vigia_aviso_pulou' }
      expect(skipped.size).to eq(1)
      expect(skipped.first['note']).to include('sem mensagem modelo')
    end
  end

  describe 'sem caixa configurada' do
    let(:watch_cfg) { { 'enabled' => true, 'notify' => notify_cfg.merge('inbox_id' => nil) } }

    it 'não envia e registra o motivo' do
      open_case!
      expect(notify!(at('2026-11-30 14:00')).first).to include(status: 'pulou', reason: 'sem caixa de WhatsApp escolhida para o aviso')
      expect(Message.where(message_type: :outgoing).count).to eq(0)
    end
  end

  it 'configurou o que faltava dentro do mesmo horário: o aviso ainda sai (só "enviado" trava)', :aggregate_failures do
    open_case!
    Cevico::SettingMerge.merge_key!(settings, :ai_config, 'scheduling_watch') { |cfg| cfg.merge('notify' => notify_cfg.merge('inbox_id' => nil)) }
    expect(notify!(at('2026-11-30 11:00')).first).to include(status: 'pulou')

    Cevico::SettingMerge.merge_key!(settings, :ai_config, 'scheduling_watch') { |cfg| cfg.merge('notify' => notify_cfg) }
    expect(notify!(at('2026-11-30 11:15')).first).to include(status: 'enviado')
    expect(notices.count).to eq(1)
  end

  it 'telefone que é de um paciente (tem consulta) nunca recebe o aviso', :aggregate_failures do
    open_case!
    patient = create(:contact, account: account, name: 'Paciente Real', phone_number: '+5511900001111')
    account.tasks.create!(title: 'Consulta: Paciente Real', task_type: 'consulta', creator: create(:user, account: account),
                          contact: patient, due_at: 3.days.ago)
    expect(notify!(at('2026-11-30 11:00')).first).to include(status: 'pulou', reason: a_string_including('cadastro de um paciente'))
    expect(notices.count).to eq(0)
  end

  it 'o contato da responsável fica marcado como celular da equipe (sem card no funil, sem IA, sem campanha)', :aggregate_failures do
    open_case!
    notify!(at('2026-11-30 11:00'))
    staff = Contact.find_by(account_id: account.id, phone_number: '+5511900001111')
    expect(staff.name).to eq('Equipe · Vaneide')
    expect(Crm::Journey::TestContact.test_contact?(staff)).to be(true)
    expect(staff.label_list).to include('nao_perturbe')
    expect(Crm::SchedulingWatch.excluded?(staff.conversations.first)).to be(true)
  end

  it 'modelo com menos variáveis recebe só as que ele tem' do
    Cevico::SettingMerge.merge_key!(settings, :ai_config, 'scheduling_watch') do |cfg|
      cfg.merge('notify' => notify_cfg.merge('message_preview' => 'Oi, {{1}}! Tem {{2}} paciente(s) para agendar.'))
    end
    open_case!
    notify!(at('2026-11-30 11:00'))
    expect(notices.last.additional_attributes.dig('template_params', 'processed_params', 'body')).to eq('1' => 'Vaneide', '2' => '1')
  end
end
