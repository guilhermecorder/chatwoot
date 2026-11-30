require 'rails_helper'

# 📡 item 434: o robô de follow-up convivendo com o radar do agendamento (com o
# radar ATIVO na coluna só o primeiro toque e as etapas longas saem) e os 3
# consertos da chamada de volta de quem adiou, provados em produção em 30/11:
# "salvar meu número" não cancela, quem adia de novo é chamado de novo e a
# etiqueta "me chama mais pra frente" não barra.
RSpec.describe Crm::FollowupBotJob do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Vaneide') }
  let(:inbox) { create(:inbox, account: account, name: 'INSTAGRAM') }
  let(:job) { described_class.new }
  let(:template) { { 'name' => 'orc_02', 'language' => 'pt_BR', 'category' => 'MARKETING', 'processed_params' => {} } }
  let(:bot) do
    Crm::FollowupBot.create!(account: account, name: 'Follow-up 24h', sender: admin,
                             steps: [{ 'delay_value' => 15, 'delay_unit' => 'minutes', 'message' => 'Oi, pode falar?' },
                                     { 'delay_value' => 3, 'delay_unit' => 'hours', 'message' => '[nome], no seu tempo ok?' },
                                     { 'delay_value' => 13, 'delay_unit' => 'hours', 'message' => 'Passando pra saber se ficou dúvida.' },
                                     { 'delay_value' => 20, 'delay_unit' => 'hours', 'kind' => 'ai' },
                                     { 'delay_value' => 7, 'delay_unit' => 'days', 'message' => 'Modelo de 7 dias', 'template_params' => template }])
  end
  let(:radar_cfg) { { 'enabled' => true, 'mode' => 'ativo' } }
  let(:radar_state) { { 'passes' => { '2026-11-30 11:00' => { 'status' => 'ok', 'mode' => 'ativo' } } } }
  let!(:settings) do
    CrmSetting.create!(account: account, ai_config: {
                         'agents' => { 'atendente_agendamento' => { 'enabled' => true, 'inbox_ids' => [inbox.id], 'no_card' => true } },
                         'scheduling_radar' => radar_cfg, 'scheduling_radar_state' => radar_state
                       })
  end

  # segunda-feira 30/11/2026, 12:30 em São Paulo
  around { |example| travel_to(Time.zone.parse('2026-11-30 12:30:00 -03:00')) { example.run } }

  before { allow(job).to receive(:send_hours).and_return(0...24) }

  def conversation_with(lines, name: 'Maria')
    contact = create(:contact, account: account, name: name)
    conv = create(:conversation, account: account, inbox: inbox, contact: contact, status: :open)
    lines.each do |type, text, ago, attrs|
      create(:message, account: account, inbox: inbox, conversation: conv, message_type: type, content: text, created_at: ago.minutes.ago,
                       sender: type == :outgoing && attrs.nil? ? admin : nil, additional_attributes: attrs || {})
    end
    conv.update!(last_activity_at: 1.minute.ago)
    conv
  end

  def ai(text, ago)
    [:outgoing, text, ago, { 'cevico_ia_agent' => 'atendente_agendamento' }]
  end

  def plan(conversation)
    job.send(:plan_for, bot, conversation, bot.ordered_steps)
  end

  describe 'com o radar ATIVO na coluna' do
    # a clínica respondeu há 3h10 e o primeiro toque (15 min) já saiu
    def after_first_touch
      conv = conversation_with([[:incoming, 'Quanto custa a avaliação?', 191], ai('A avaliação é R$ 150. Tenho quinta às 08:30, pode ser?', 190)])
      anchor = conv.messages.where(message_type: :outgoing).first.created_at
      create(:message, account: account, inbox: inbox, conversation: conv, message_type: :outgoing, content: 'Oi, pode falar?', sender: admin,
                       created_at: 175.minutes.ago, additional_attributes: { 'cevico_followup_bot_id' => bot.id, 'cevico_followup_step' => 0 })
      job.send(:persist_state, conv, bot, anchor, { 'sent' => [0], 'stage_sent' => [], 'stage_key' => nil, 'ai_tries' => {} })
      conv.reload
    end

    it 'o primeiro toque rápido (15 min) continua saindo', :aggregate_failures do
      conv = conversation_with([[:incoming, 'Quanto custa a avaliação?', 21], ai('A avaliação é R$ 150. Posso ver um horário?', 20)])
      expect(plan(conv)[:chosen][:step]['delay_value']).to eq(15)
    end

    it 'as cutucadas de texto do meio (3 h, 13 h, 20 h) NÃO saem; a etapa longa de 7 dias continua na fila', :aggregate_failures do
      conv = after_first_touch
      result = plan(conv)
      expect(result[:chosen]).to be_nil
      expect(result[:handled].map { |h| h[:note] }).to eq(['cutucada de 3h não enviada: o radar do agendamento conduz esta conversa'])
      expect(result[:pending].map { |p| p[:step]['delay_unit'] }).to eq(['days']) # 13 h e 20 h saem da fila; a de 7 dias fica

      run = { status: 'ok', candidates: 1, sent: 0, reasons: Hash.new(0) }
      job.send(:process_conversation, bot, conv, bot.ordered_steps, run, [])
      expect(run[:sent]).to eq(0)
      expect(conv.messages.where("additional_attributes ->> 'cevico_followup_bot_id' IS NOT NULL").count).to eq(1) # só o primeiro toque
    end

    it 'a previsão do painel da conversa explica por quê' do
      conv = conversation_with([[:incoming, 'Quanto custa?', 3000], ai('R$ 150. Posso ver um horário?', 2990)])
      forecast = job.forecast(Crm::FollowupBot.create!(account: account, name: 'Só texto', sender: admin,
                                                       steps: [{ 'delay_value' => 3, 'delay_unit' => 'hours', 'message' => 'oi' }]), conv)
      expect(forecast[:text]).to include('o radar do agendamento conduz esta conversa')
    end

    it 'radar em sombra ou desligado: as cutucadas seguem como sempre', :aggregate_failures do
      conv = after_first_touch
      Cevico::SettingMerge.merge_key!(settings, :ai_config, 'scheduling_radar') { |cfg| cfg.merge('mode' => 'sombra') }
      expect(described_class.new.send(:plan_for, bot, conv, bot.ordered_steps)[:chosen][:step]['delay_value']).to eq(3)
      Cevico::SettingMerge.merge_key!(settings, :ai_config, 'scheduling_radar') { |cfg| cfg.merge('mode' => 'ativo', 'enabled' => false) }
      expect(described_class.new.send(:plan_for, bot, conv, bot.ordered_steps)[:chosen][:step]['delay_value']).to eq(3)
    end

    it 'segurança: se a última passada marcada não rodou, as cutucadas voltam sozinhas' do
      conv = after_first_touch
      Cevico::SettingMerge.merge_key!(settings, :ai_config, 'scheduling_radar_state') { |_state| { 'passes' => {} } }
      expect(plan(conv)[:chosen][:step]['delay_value']).to eq(3)
    end

    it 'conversa de caixa ou coluna fora do radar não muda', :aggregate_failures do
      conv = after_first_touch
      Cevico::SettingMerge.merge!(settings, :ai_config) do |cfg|
        cfg.deep_merge('agents' => { 'atendente_agendamento' => { 'inbox_ids' => [inbox.id + 999] } })
      end
      expect(plan(conv)[:chosen][:step]['delay_value']).to eq(3)
    end

    it 'em dia sem passada (sábado, com o radar só em dia útil) as cutucadas seguem' do
      conv = after_first_touch
      saturday = Time.zone.parse('2026-12-05 12:30:00 -03:00')
      expect(Crm::SchedulingRadar.conducts?(account, conv, ai_config: settings.reload.ai_config, now: saturday)).to be(false)
      expect(Crm::SchedulingRadar.conducts?(account, conv, ai_config: settings.reload.ai_config)).to be(true)
    end
  end

  describe 'chamada de volta de quem adiou' do
    let(:whatsapp) { create(:channel_whatsapp, account: account, sync_templates: false, validate_provider_config: false).inbox }
    let(:model) do
      { 'message' => 'Oi {{1}}, combinado é combinado.',
        'template_params' => { 'name' => 'retorno_combinado', 'language' => 'pt_BR', 'category' => 'MARKETING',
                               'processed_params' => { 'body' => { '1' => '[nome]' } } } }
    end

    before do
      settings.update!(agenda_config: { 'followup_smart' => { 'reativacao' => { 'ativa' => true, 'modelos' => { whatsapp.id.to_s => model } } } })
    end

    def postponed(name = 'Maria Adiou') # rubocop:disable Metrics/AbcSize
      contact = create(:contact, account: account, name: name, phone_number: "+551199#{rand(1_000_000..9_999_999)}")
      conv = create(:conversation, account: account, inbox: whatsapp, contact: contact, status: :resolved)
      create(:message, account: account, inbox: whatsapp, conversation: conv, message_type: :incoming, content: 'vou pensar', created_at: 8.days.ago)
      create(:message, account: account, inbox: whatsapp, conversation: conv, message_type: :outgoing, content: 'Fico à disposição!',
                       created_at: 8.days.ago, sender: admin)
      Crm::FollowupClosure.record!(conv, 'key' => Crm::FollowupClosure.last_clinic(conv).first, 'situacao' => 'adiada',
                                         'at' => 7.days.ago.iso8601, 'reativar_em' => 1.hour.ago.iso8601)
      conv
    end

    def reactivations(conv)
      conv.messages.where("additional_attributes ->> 'cevico_followup_reativacao' IS NOT NULL")
    end

    def stamp(conv)
      Crm::FollowupClosure.stored(conv.reload)['reativacao']
    end

    it 'conserto 1: a mensagem padrão "salvar meu número" depois do "vou pensar" NÃO cancela a chamada de volta', :aggregate_failures do
      conv = postponed
      create(:message, account: account, inbox: whatsapp, conversation: conv, message_type: :outgoing, sender: admin, created_at: 6.days.ago,
                       content: "Vou te pedir a gentileza de salvar meu número, pra me encontrar com mais facilidade.\n\n*Guilherme, da CEVICO*")
      job.send(:process_reactivations)
      expect(stamp(conv)).to eq('enviada')
      expect(reactivations(conv).count).to eq(1)
    end

    it 'conserto 1: fala de atendimento de verdade depois da leitura continua valendo como "a conversa mudou"', :aggregate_failures do
      conv = postponed
      create(:message, account: account, inbox: whatsapp, conversation: conv, message_type: :outgoing, sender: admin, created_at: 6.days.ago,
                       content: 'Oi Maria, abriu um horário na quinta às 9h, quer que eu reserve?')
      job.send(:process_reactivations)
      expect(stamp(conv)).to eq('conversa_mudou')
      expect(reactivations(conv).count).to eq(0)
    end

    it 'conserto 2: quem adia DE NOVO depois de já ter sido chamado é chamado outra vez (a leitura nova limpa o carimbo antigo)',
       :aggregate_failures do
      conv = conversation_with([[:incoming, 'vou pensar', 20_000], ai('Sem problemas!', 19_990),
                                [:incoming, 'ainda não consigo, me chama mês que vem', 60], ai('Combinado, te chamo!', 50)])
      Cevico::AttributeMerge.merge!(conv) do |attrs|
        attrs.merge('cevico_conversa_leitura' => { 'key' => 1, 'situacao' => 'adiada', 'at' => 13.days.ago.iso8601,
                                                   'reativar_em' => 6.days.ago.iso8601, 'reativacao' => 'enviada',
                                                   'reativacao_at' => 6.days.ago.iso8601 })
      end
      allow(Crm::FollowupConversationReader).to receive(:new)
        .and_return(instance_double(Crm::FollowupConversationReader, call: { situacao: 'adiada', motivo: 'pediu mês que vem', fonte: 'ia' }))

      job.instance_variable_set(:@reads, 0)
      job.send(:read_conversation, conv.reload, { clinic_id: Crm::FollowupClosure.last_clinic(conv).first })

      reading = Crm::FollowupClosure.stored(conv.reload)
      expect(reading).to include('situacao' => 'adiada', 'motivo' => 'pediu mês que vem')
      expect(reading).not_to have_key('reativacao')
      expect(reading).not_to have_key('reativacao_at')
      due = Conversation.where("conversations.additional_attributes -> 'cevico_conversa_leitura' ->> 'reativacao' IS NULL")
      expect(due).to include(conv)
    end

    it 'conserto 3: "me chama mais pra frente" (perda_momento_futuro) não barra; as outras perdas continuam barrando', :aggregate_failures do
      later = postponed('Mais Pra Frente')
      later.contact.add_labels(['perda_momento_futuro'])
      lost = postponed('Sem Interesse')
      lost.contact.add_labels(['perda_sem_interesse'])
      job.send(:process_reactivations)
      expect(stamp(later)).to eq('enviada')
      expect(stamp(lost)).to eq('etiqueta')
      # para as cutucadas dos robôs a etiqueta continua sendo de parada
      expect(described_class.stop_label?(account, later.reload)).to be(true)
      expect(described_class.stop_label?(account, later, later_ok: true)).to be(false)
    end
  end
end
