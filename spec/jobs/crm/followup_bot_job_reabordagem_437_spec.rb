require 'rails_helper'

# 🔁 item 437 (30/11): o TIPO do adiamento escolhe a mensagem e o dia da
# chamada de volta. Casos reais da leva de 30/11: Pablo "pretendo fazer meio do
# ano", Dani "a partir do dia 12 de janeiro", Daniel "vou tentar pelo convênio",
# Onofre "a Paulista fica longe para mim", "Agora não" (botão).
RSpec.describe Crm::FollowupBotJob do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account, name: 'INSTAGRAM') }
  let(:job) { described_class.new }
  let(:bot) do
    Crm::FollowupBot.create!(account: account, name: 'Robô', sender: admin,
                             steps: [{ 'delay_value' => 20, 'delay_unit' => 'minutes', 'message' => 'Oi, pode falar?' }])
  end
  let(:reader_class) { Crm::FollowupConversationReader }

  before do
    allow(job).to receive(:send_hours).and_return(0...24)
    travel_to Time.zone.parse('2026-11-30 14:00:00 -03:00') # segunda-feira
  end

  def conversation_with(patient_text)
    contact = create(:contact, account: account, name: 'Pablo Souza')
    conv = create(:conversation, account: account, inbox: inbox, contact: contact, status: :open)
    create(:message, account: account, inbox: inbox, conversation: conv, message_type: :outgoing,
                     content: 'Quer que eu veja um horário?', created_at: 60.minutes.ago, sender: admin)
    create(:message, account: account, inbox: inbox, conversation: conv, message_type: :incoming,
                     content: patient_text, created_at: 50.minutes.ago, sender: contact)
    create(:message, account: account, inbox: inbox, conversation: conv, message_type: :outgoing,
                     content: 'Combinado, fico à disposição.', created_at: 40.minutes.ago, sender: admin)
    conv.update!(last_activity_at: 1.minute.ago)
    conv
  end

  def run_round(conversation)
    run = { status: 'ok', candidates: 1, sent: 0, reasons: Hash.new(0) }
    job.instance_variable_set(:@reads, 0)
    job.send(:process_conversation, bot, conversation, bot.ordered_steps, run, [])
    run
  end

  def leitura(conv)
    conv.reload.additional_attributes['cevico_conversa_leitura']
  end

  describe 'regra de frases: tipo do adiamento' do
    it 'acha o mês, o convênio, a distância e o "agora não"', :aggregate_failures do
      now = Time.current
      expect(reader_class.rule_postponement('Me chama em janeiro', now)).to eq(tipo: 'data', voltar_em: '2027-01-05')
      expect(reader_class.rule_postponement('Pretendo fazer meio do ano', now)).to eq(tipo: 'data', voltar_em: '2027-07-05')
      expect(reader_class.rule_postponement('mês que vem eu vejo', now)).to eq(tipo: 'data', voltar_em: '2026-12-05')
      expect(reader_class.rule_postponement('Vou tentar pelo convênio primeiro', now)[:tipo]).to eq('convenio')
      expect(reader_class.rule_postponement('A Paulista fica longe pra mim', now)[:tipo]).to eq('longe')
      expect(reader_class.rule_postponement('Agora não', now)[:tipo]).to eq('agora_nao')
      expect(reader_class.rule_postponement('vou pensar', now)[:tipo]).to be_nil
    end

    it 'data da IA só vale se for futura e até um ano', :aggregate_failures do
      expect(reader_class.valid_date('2027-01-12')).to eq('2027-01-12')
      expect(reader_class.valid_date('2026-11-01')).to be_nil
      expect(reader_class.valid_date('2028-06-01')).to be_nil
      expect(reader_class.valid_date('janeiro')).to be_nil
    end
  end

  describe 'leitor: tipo da IA x regra' do
    it 'usa a data da IA; tipo sem data vale o da IA; data inválida cai na regra', :aggregate_failures do
      reader = reader_class.new(conversation: conversation_with('Pretendo fazer em julho'))
      expect(reader.send(:postponement, 'adiada', { 'tipo' => 'data', 'voltar_em' => '2027-01-12' }))
        .to eq(tipo: 'data', voltar_em: '2027-01-12')
      expect(reader.send(:postponement, 'adiada', { 'tipo' => 'longe', 'voltar_em' => '' })).to eq(tipo: 'longe', voltar_em: nil)
      expect(reader.send(:postponement, 'adiada', { 'tipo' => 'data', 'voltar_em' => 'xx' }))
        .to eq(tipo: 'data', voltar_em: '2027-07-05')
      expect(reader.send(:postponement, 'encerrada', { 'tipo' => 'longe' })).to eq(tipo: nil, voltar_em: nil)
    end
  end

  describe 'dia da chamada de volta' do
    def stub_reader(result)
      reader = instance_double(reader_class, call: { situacao: 'adiada', motivo: 'adiou', fonte: 'ia' }.merge(result))
      allow(reader_class).to receive(:new).and_return(reader)
    end

    it 'data pedida = 9h daquele dia', :aggregate_failures do
      stub_reader(tipo: 'data', voltar_em: '2027-01-12')
      conv = conversation_with('Pode me chamar a partir do dia 12 de janeiro')
      run_round(conv)
      expect(leitura(conv)['tipo']).to eq('data')
      expect(leitura(conv)['voltar_em']).to eq('2027-01-12')
      expect(Time.zone.parse(leitura(conv)['reativar_em'])).to eq(Time.zone.parse('2027-01-12 09:00:00 -03:00'))
    end

    it '"agora não" = 30 dias, "longe" = 3, "convênio" = 20, "pensar" = reativacao.dias', :aggregate_failures do
      { 'agora_nao' => 30, 'longe' => 3, 'convenio' => 20, 'pensar' => 7 }.each do |tipo, days|
        stub_reader(tipo: tipo, voltar_em: nil)
        conv = conversation_with('Agora não')
        run_round(conv)
        expect(leitura(conv)['tipo']).to eq(tipo)
        expect(Time.zone.parse(leitura(conv)['reativar_em'])).to be_within(1.minute).of(days.days.from_now)
      end
    end

    it 'a conta pode mudar os dias de um tipo' do
      config = { 'followup_smart' => { 'reativacao' => { 'dias_por_tipo' => { 'agora_nao' => 45 } } } }
      CrmSetting.find_or_create_by!(account_id: account.id).update!(agenda_config: config)
      stub_reader(tipo: 'agora_nao', voltar_em: nil)
      conv = conversation_with('Agora não')
      run_round(conv)
      expect(Time.zone.parse(leitura(conv)['reativar_em'])).to be_within(1.minute).of(45.days.from_now)
    end
  end

  describe 'mensagem do tipo na reativação' do
    let(:whatsapp) { create(:channel_whatsapp, account: account, sync_templates: false, validate_provider_config: false).inbox }

    def model(name, text, body)
      { 'message' => text, 'template_params' => { 'name' => name, 'language' => 'pt_BR', 'category' => 'MARKETING',
                                                  'processed_params' => { 'body' => body } } }
    end

    def dani
      create(:contact, account: account, name: 'Dani Lima', phone_number: "+551199#{rand(1_000_000..9_999_999)}")
    end

    def adiada(tipo, voltar_em = nil)
      conv = create(:conversation, account: account, inbox: whatsapp, contact: dani, status: :resolved)
      create(:message, account: account, inbox: whatsapp, conversation: conv, message_type: :incoming, content: 'em janeiro',
                       created_at: 8.days.ago)
      create(:message, account: account, inbox: whatsapp, conversation: conv, message_type: :outgoing, content: 'Combinado!',
                       created_at: 8.days.ago, sender: admin)
      leitura = { 'key' => Crm::FollowupClosure.last_clinic(conv).first, 'situacao' => 'adiada', 'tipo' => tipo,
                  'voltar_em' => voltar_em, 'at' => 7.days.ago.iso8601, 'reativar_em' => 1.minute.ago.iso8601 }.compact
      conv.update!(additional_attributes: { 'cevico_conversa_leitura' => leitura })
      conv
    end

    before do
      inbox_id = whatsapp.id.to_s
      data_model = model('reab_data_pedida', 'Oi, {{1}}! Você pediu em {{2}}.', { '1' => '[nome]', '2' => '[mes]' })
      reativacao = { 'ativa' => true,
                     'modelos' => { inbox_id => model('reab_retorno_combinado', 'Oi, {{1}}! Como combinado.', { '1' => '[nome]' }) },
                     'modelos_por_tipo' => { 'data' => { inbox_id => data_model } } }
      CrmSetting.find_or_create_by!(account_id: account.id).update!(agenda_config: { 'followup_smart' => { 'reativacao' => reativacao } })
    end

    def sent(conv)
      conv.messages.where("additional_attributes ->> 'cevico_followup_reativacao' IS NOT NULL").first
    end

    it 'data pedida sai com o modelo da data e o mês preenchido', :aggregate_failures do
      conv = adiada('data', '2026-11-30')
      job.send(:process_reactivations)
      msg = sent(conv)
      expect(msg.content).to eq('Oi, Dani! Você pediu em novembro.')
      expect(msg.additional_attributes.dig('template_params', 'name')).to eq('reab_data_pedida')
      expect(msg.additional_attributes.dig('template_params', 'processed_params', 'body', '2')).to eq('novembro')
    end

    it 'tipo sem modelo próprio usa o modelo geral da caixa' do
      conv = adiada('convenio')
      job.send(:process_reactivations)
      expect(sent(conv).additional_attributes.dig('template_params', 'name')).to eq('reab_retorno_combinado')
    end
  end
end
