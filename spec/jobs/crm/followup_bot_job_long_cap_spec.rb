require 'rails_helper'

# 📆 Item 440 (30/11) — "ninguém perde a etapa só porque o número bateu o teto".
# O teto diário das etapas longas por número (followup_smart.etapas_longas_teto)
# barrava a etapa SEM fila: 3 horas depois ela era descartada pelo anti-rajada.
# E a fila andava pela ordem do robô: em 30/11 os robôs mais antigos de cada
# número encheram o teto e os "7 dias - refrativa" enviaram zero (~90 pessoas).
# Agora:
#   1. a etapa barrada pelo teto ESPERA o próximo dia útil (até 3 dias úteis;
#      passou disso, é descartada com aviso próprio no registro do robô);
#   2. o teto é dividido entre os robôs do número: a vez é sempre de quem
#      menos enviou hoje, e quem já esperava sai primeiro;
#   3. o motivo no registro diz que a etapa fica para o próximo dia útil;
#   4. etapa curta, ritmo por minuto e a regra das 3 horas não mudam.
RSpec.describe Crm::FollowupBotJob do
  let(:tz) { ActiveSupport::TimeZone['America/Sao_Paulo'] }
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:wa_inbox) do
    create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false,
                              validate_provider_config: false).inbox
  end
  let(:template) { { 'name' => 'orc_7d', 'language' => 'pt_BR', 'processed_params' => { 'body' => { '1' => '[nome]' } } } }
  let(:reader) { instance_double(Crm::FollowupConversationReader, call: { situacao: 'aberta', motivo: 'perguntou e sumiu', fonte: 'ia' }) }

  before do
    travel_to at('2026-10-12 09:00') # segunda-feira, dentro do horário de envio
    allow(Crm::FollowupConversationReader).to receive(:new).and_return(reader)
  end

  def at(text)
    tz.parse(text)
  end

  # teto diário das etapas longas; ritmo por minuto sem limite (0) para o teto aparecer sozinho
  def cap!(cap, pace: 0)
    CrmSetting.find_or_create_by!(account_id: account.id).update!(
      agenda_config: { 'followup_smart' => { 'etapas_longas' => true, 'etapas_longas_teto' => cap },
                       'followup_pace' => { 'per_window' => pace, 'minutes' => 5 } }
    )
  end

  def bot_with(steps, **attrs)
    bot = Crm::FollowupBot.create!({ account: account, name: 'Robô', sender: admin, steps: steps }.merge(attrs))
    Redis::Alfred.delete("CEVICO_FOLLOWUP_CAP_HOLD:#{bot.id}") # sobra de outra execução dos testes
    bot
  end

  def model_step(days)
    { 'delay_value' => days, 'delay_unit' => 'days', 'message' => 'Oi [nome], tudo bem?', 'template_params' => template }
  end

  def text_step(hours)
    { 'delay_value' => hours, 'delay_unit' => 'hours', 'message' => '[nome], ficou alguma dúvida?' }
  end

  # paciente perguntou; a clínica respondeu às `answered` e o paciente sumiu
  def silent_conversation(name, answered:, label: nil)
    contact = create(:contact, account: account, name: name)
    contact.add_labels([label]) if label
    conv = create(:conversation, account: account, inbox: wa_inbox, contact: contact, status: :resolved)
    create(:message, account: account, inbox: wa_inbox, conversation: conv, message_type: :incoming, sender: contact,
                     content: 'Quero saber da cirurgia', created_at: at(answered) - 5.minutes)
    create(:message, account: account, inbox: wa_inbox, conversation: conv, message_type: :outgoing, sender: admin,
                     content: 'O orçamento da refrativa é R$ 5.000 pelos dois olhos', created_at: at(answered))
    conv.update!(last_activity_at: at(answered))
    conv
  end

  # o número já mandou `count` etapas longas hoje (mensagens reais de outro dia de trabalho do robô)
  def already_sent_today!(bot, count)
    old = create(:conversation, account: account, inbox: wa_inbox, contact: create(:contact, account: account), status: :resolved)
    old.update!(last_activity_at: 60.days.ago)
    count.times do
      create(:message, account: account, inbox: wa_inbox, conversation: old, message_type: :outgoing, content: 'modelo',
                       created_at: 1.minute.ago,
                       additional_attributes: { 'cevico_followup_bot_id' => bot.id, 'cevico_followup_long' => true })
    end
  end

  def nudges(conv, bot = nil)
    scope = conv.messages.outgoing.where("additional_attributes ->> 'cevico_followup_step' IS NOT NULL")
    bot ? scope.where("additional_attributes ->> 'cevico_followup_bot_id' = ?", bot.id.to_s) : scope
  end

  def state_of(conv, bot)
    conv.reload.additional_attributes&.dig('cevico_followup', 'bots', bot.id.to_s)
  end

  def reasons(bot)
    bot.reload.activity_log.dig('last_run', 'reasons')
  end

  def notes(bot)
    Array(bot.reload.activity_log['events']).pluck('note')
  end

  describe '1. etapa barrada pelo teto espera o próximo dia útil' do
    it 'não é descartada depois de 3 horas: fica sem marcar e sai no dia seguinte', :aggregate_failures do
      cap!(1)
      bot = bot_with([model_step(7)], name: '7 dias')
      primeira = silent_conversation('Renata', answered: '2026-10-05 08:30')
      segunda = silent_conversation('Bruno', answered: '2026-10-05 08:40')

      described_class.perform_now
      expect(nudges(primeira).count).to eq(1)
      expect(nudges(segunda)).to be_empty
      expect(reasons(bot)).to include('teto_etapas_longas' => 1)

      travel_to at('2026-10-12 14:00') # venceu há mais de 5 horas: antes era descartada aqui
      described_class.perform_now
      expect(nudges(segunda)).to be_empty
      expect(state_of(segunda, bot)).to be_nil # nada marcado: a etapa continua valendo
      expect(reasons(bot)).to include('teto_etapas_longas' => 1)
      expect(reasons(bot)).not_to include('momento_perdido')

      travel_to at('2026-10-13 08:05') # terça: o teto do dia zerou
      described_class.perform_now
      expect(nudges(segunda, bot).count).to eq(1)
      expect(state_of(segunda, bot)['sent']).to eq([0])
    end

    it 'barrada na sexta não sai no sábado: espera a segunda', :aggregate_failures do
      travel_to at('2026-10-16 09:00') # sexta
      cap!(1)
      bot = bot_with([model_step(7)], name: '7 dias')
      silent_conversation('Renata', answered: '2026-10-09 08:30')
      segunda = silent_conversation('Bruno', answered: '2026-10-09 08:40')
      described_class.perform_now
      expect(nudges(segunda)).to be_empty

      travel_to at('2026-10-17 09:00') # sábado, teto do dia livre
      described_class.perform_now
      expect(nudges(segunda)).to be_empty
      expect(state_of(segunda, bot)).to be_nil
      expect(reasons(bot)).to include('teto_etapas_longas' => 1)

      travel_to at('2026-10-19 08:05') # segunda
      described_class.perform_now
      expect(nudges(segunda, bot).count).to eq(1)
    end

    it 'tem limite: 3 dias úteis sem caber, é descartada com aviso próprio no registro', :aggregate_failures do
      cap!(1)
      bot = bot_with([model_step(7)], name: '7 dias')
      outro = bot_with([model_step(30)], name: 'Outro', active: false)
      conv = silent_conversation('Bruno', answered: '2026-10-05 08:30')
      already_sent_today!(outro, 1) # segunda: o número já está no teto
      described_class.perform_now
      expect(reasons(bot)).to include('teto_etapas_longas' => 1)

      travel_to at('2026-10-15 09:00') # quinta = 3º dia útil de espera; teto cheio de novo
      already_sent_today!(outro, 1)
      described_class.perform_now
      expect(nudges(conv)).to be_empty
      expect(state_of(conv, bot)).to be_nil # ainda esperando
      expect(reasons(bot)).to include('teto_etapas_longas' => 1)

      travel_to at('2026-10-16 09:00') # sexta: passou do limite
      described_class.perform_now
      expect(nudges(conv)).to be_empty
      expect(state_of(conv, bot)['sent']).to eq([0]) # tratada: não volta a tentar
      expect(reasons(bot)).to include('teto_espera_vencida' => 1)
      expect(notes(bot).first).to eq('cutucada de 7d não enviada: esperou 3 dias úteis pelo teto diário do número e não coube (descartada)')
      expect(Redis::Alfred.zcard("CEVICO_FOLLOWUP_CAP_HOLD:#{bot.id}")).to eq(0) # lembrete apagado

      described_class.perform_now # rodada seguinte: nada de novo no registro
      expect(notes(bot).size).to eq(1)
    end
  end

  describe '2. o teto do número é dividido entre os robôs' do
    def due_today(name, minute, label)
      silent_conversation(name, answered: "2026-10-05 08:#{minute}", label: label)
    end

    it 'revezamento: o robô mais novo não fica sem vaga quando o mais antigo tem gente de sobra', :aggregate_failures do
      cap!(4)
      antigo = bot_with([model_step(7)], name: '7 dias', required_labels: ['geral'])
      novo = bot_with([model_step(7)], name: '7 dias - refrativa', required_labels: ['refrativa'])
      do_antigo = Array.new(5) { |i| due_today("Geral #{i}", 10 + i, 'geral') }
      do_novo = Array.new(3) { |i| due_today("Refrativa #{i}", 20 + i, 'refrativa') }

      described_class.perform_now

      expect(do_antigo.count { |c| nudges(c, antigo).exists? }).to eq(2)
      expect(do_novo.count { |c| nudges(c, novo).exists? }).to eq(2)
      expect(reasons(antigo)).to include('teto_etapas_longas' => 3)
      expect(reasons(novo)).to include('teto_etapas_longas' => 1)
      expect(nudges(do_antigo.first, antigo).count).to eq(1) # dentro do robô, a ordem de sempre
    end

    it 'a vaga que um robô não usa sobra para o outro', :aggregate_failures do
      cap!(4)
      antigo = bot_with([model_step(7)], name: '7 dias', required_labels: ['geral'])
      novo = bot_with([model_step(7)], name: '7 dias - refrativa', required_labels: ['refrativa'])
      do_antigo = Array.new(5) { |i| due_today("Geral #{i}", 10 + i, 'geral') }
      do_novo = [due_today('Refrativa', 20, 'refrativa')]

      described_class.perform_now

      expect(do_antigo.count { |c| nudges(c, antigo).exists? }).to eq(3)
      expect(nudges(do_novo.first, novo).count).to eq(1)
    end

    it 'a vez é de quem menos enviou hoje naquele número', :aggregate_failures do
      cap!(5)
      antigo = bot_with([model_step(7)], name: '7 dias', required_labels: ['geral'])
      novo = bot_with([model_step(7)], name: '7 dias - refrativa', required_labels: ['refrativa'])
      already_sent_today!(antigo, 3) # o antigo já usou 3 das 5 vagas de hoje
      do_antigo = Array.new(2) { |i| due_today("Geral #{i}", 10 + i, 'geral') }
      do_novo = Array.new(2) { |i| due_today("Refrativa #{i}", 20 + i, 'refrativa') }

      described_class.perform_now

      expect(do_novo.count { |c| nudges(c, novo).exists? }).to eq(2)
      expect(do_antigo.count { |c| nudges(c, antigo).exists? }).to eq(0)
      expect(reasons(antigo)).to include('teto_etapas_longas' => 2)
    end

    it 'no dia seguinte, quem já esperava o teto sai antes de quem venceu agora', :aggregate_failures do
      cap!(2)
      antigo = bot_with([model_step(7)], name: '7 dias', required_labels: ['geral'])
      novo = bot_with([model_step(7)], name: '7 dias - refrativa', required_labels: ['refrativa'])
      de_ontem = Array.new(3) { |i| due_today("Geral #{i}", 10 + i, 'geral') }
      described_class.perform_now
      expect(de_ontem.map { |c| nudges(c, antigo).count }).to eq([1, 1, 0])

      travel_to at('2026-10-13 09:00') # terça: vencem duas do robô novo
      de_hoje = Array.new(2) { |i| silent_conversation("Refrativa #{i}", answered: "2026-10-06 08:3#{i}", label: 'refrativa') }
      described_class.perform_now

      expect(nudges(de_ontem.last, antigo).count).to eq(1) # a que esperava saiu primeiro
      expect(de_hoje.map { |c| nudges(c, novo).count }).to eq([1, 0])
      expect(reasons(novo)).to include('teto_etapas_longas' => 1) # e esta fica para quarta
    end
  end

  describe '3. o motivo aparece dizendo que fica para o próximo dia útil' do
    it 'no texto do motivo e na previsão da conversa', :aggregate_failures do
      cap!(1)
      bot = bot_with([model_step(7)], name: '7 dias')
      silent_conversation('Renata', answered: '2026-10-05 08:30')
      segunda = silent_conversation('Bruno', answered: '2026-10-05 08:40')
      described_class.perform_now

      expect(described_class::REASON_TEXT['teto_etapas_longas']).to include('fica para o próximo dia útil')
      forecast = described_class.new.forecast(bot, segunda.reload)
      expect(forecast[:status]).to eq('proxima')
      expect(forecast[:text]).to include('teto diário de etapas longas deste número atingido: a etapa fica para o próximo dia útil')
      expect(forecast[:timeline].first[:note]).to eq('teto diário do número: fica para o próximo dia útil')
    end
  end

  describe '4. o que não muda' do
    it 'etapa curta sai mesmo com o teto das longas cheio', :aggregate_failures do
      cap!(1)
      longo = bot_with([model_step(7)], name: '7 dias', required_labels: ['geral'])
      curto = bot_with([text_step(1)], name: '1 hora', required_labels: ['novo'])
      already_sent_today!(longo, 1)
      curta = silent_conversation('Carla', answered: '2026-10-12 07:50', label: 'novo')
      curta.update!(status: :open)

      described_class.perform_now

      expect(nudges(curta, curto).count).to eq(1)
    end

    it 'regra das 3 horas (queda/deploy): etapa longa atrasada que NÃO esperava o teto é descartada como antes', :aggregate_failures do
      cap!(40)
      bot = bot_with([model_step(7)], name: '7 dias')
      atrasada = silent_conversation('Bruno', answered: '2026-10-05 04:00') # venceu às 08:00 (abertura); agora são 14:00
      travel_to at('2026-10-12 14:00')

      described_class.perform_now

      expect(nudges(atrasada)).to be_empty
      expect(state_of(atrasada, bot)['sent']).to eq([0])
      expect(reasons(bot)).to include('momento_perdido' => 1)
      expect(notes(bot).first).to eq('cutucada de 7d venceu há 6h — não enviada')
    end

    it 'regra das 3 horas: etapa curta atrasada continua descartada', :aggregate_failures do
      cap!(1)
      bot = bot_with([text_step(1)], name: '1 hora')
      conv = silent_conversation('Carla', answered: '2026-10-12 08:00')
      conv.update!(status: :open)
      travel_to at('2026-10-12 14:00') # venceu às 09:00

      described_class.perform_now

      expect(nudges(conv)).to be_empty
      expect(reasons(bot)).to include('momento_perdido' => 1)
    end

    it 'ritmo por minuto: com o número no teto do ritmo a etapa longa fica "na fila do ritmo", não na espera do teto diário', :aggregate_failures do
      cap!(40, pace: 1)
      bot = bot_with([model_step(7)], name: '7 dias')
      primeira = silent_conversation('Renata', answered: '2026-10-05 08:30')
      segunda = silent_conversation('Bruno', answered: '2026-10-05 08:40')

      described_class.perform_now
      expect(nudges(primeira).count).to eq(1)
      expect(nudges(segunda)).to be_empty
      expect(reasons(bot)).to include('ritmo' => 1)
      expect(reasons(bot)).not_to include('teto_etapas_longas')
      expect(Redis::Alfred.zcard("CEVICO_FOLLOWUP_CAP_HOLD:#{bot.id}")).to eq(0)

      travel 6.minutes # a janela do ritmo andou
      described_class.perform_now
      expect(nudges(segunda, bot).count).to eq(1)
    end

    it 'sem teto (0): as etapas longas saem todas, na ordem de sempre', :aggregate_failures do
      cap!(0)
      bot = bot_with([model_step(7)], name: '7 dias')
      convs = Array.new(4) { |i| silent_conversation("Paciente #{i}", answered: "2026-10-05 08:3#{i}") }

      described_class.perform_now

      expect(convs.count { |c| nudges(c, bot).exists? }).to eq(4)
      expect(reasons(bot)).not_to include('teto_etapas_longas')
    end
  end
end
