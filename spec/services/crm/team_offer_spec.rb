require 'rails_helper'

# 🙋 item 453 (02/12): a equipe ofereceu encaixe na conversa ("dá às 15h15 na sexta") e,
# quando a IA voltou, olhou a régua dos robôs (sexta cheia) e disse "não dá". Agora:
# oferta EXATA da equipe = encaixe autorizado (passa por cima do teto dos robôs, nunca
# de dia fechado, cadeado, faixa reservada ou fora do horário); oferta VAGA = a IA não
# nega, diz que a equipe confirma o horário e abre tarefa.
RSpec.describe Crm::TeamOffer do
  let(:account) { create(:account) }
  let!(:admin) { create(:user, account: account, role: :administrator, name: 'Vaneide') }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account, name: 'Cris Souza', phone_number: '+5511999990000') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:tz) { Crm::AgendaSlots::TZ }
  # uma sexta com folga de dias (nunca hoje)
  let(:friday) do
    d = tz.now.to_date + 3
    d += 1 until d.friday?
    d
  end
  let(:dm) { friday.strftime('%d/%m') }
  let(:gustavo) { { 'unit' => 'tatuape', 'doctor' => 'Dr. Gustavo Bittar', 'start' => '13:00', 'end' => '17:00', 'dow' => 5, 'block' => 15 } }
  let(:agenda) { { 'windows' => [gustavo] } }

  before do
    CrmSetting.find_or_initialize_by(account: account).update!(agenda_config: agenda)
    # a hora das 15 cheia PARA OS ROBÔS (4 avaliações: duas às 15:00, 15:30 e 15:45), 15:15 vazio
    %w[15:00 15:00 15:30 15:45].each_with_index do |time, i|
      account.tasks.create!(title: "Consulta: Paciente #{i}", task_type: 'consulta', modality: 'avaliacao', unit: 'tatuape',
                            doctor: 'Dr. Gustavo Bittar', creator: admin, due_at: tz.parse("#{friday} #{time}"))
    end
  end

  def team_says(text, at: 10.minutes.ago, sender: admin, **attrs)
    msg = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing, sender: sender,
                           content: text, additional_attributes: attrs)
    msg.update_columns(created_at: at) # rubocop:disable Rails/SkipsModelValidations
    msg
  end

  describe '.parse (lido como a equipe escreve)' do
    let(:wednesday) { Date.new(2026, 12, 2) }

    def parsed(text)
      described_class.parse(text, wednesday)
    end

    it 'oferta vaga: tem o dia e nenhum horário', :aggregate_failures do
      result = parsed('Oi Cris! Acredito que sexta à tarde seja possível encontrar um encaixe')
      expect(result[:dates]).to eq([Date.new(2026, 12, 4)])
      expect(result[:times]).to eq([])
    end

    it 'oferta exata em vários jeitos de escrever', :aggregate_failures do
      expect(parsed('Dá às 15h15 na sexta')).to include(dates: [Date.new(2026, 12, 4)], times: ['15:15'])
      expect(parsed('Tenho 04/12 15:15 no Tatuapé')).to include(dates: [Date.new(2026, 12, 4)], times: ['15:15'], units: ['tatuape'])
      expect(parsed('amanhã 9h na Paulista')).to include(dates: [Date.new(2026, 12, 3)], times: ['09:00'], units: ['paulista'])
      expect(parsed('Sexta-feira às 16 pode ser?')).to include(times: ['16:00'])
      expect(parsed('depois de amanhã às 10:30')).to include(dates: [Date.new(2026, 12, 4)], times: ['10:30'])
    end

    it 'prazo e número que não são horário ficam de fora', :aggregate_failures do
      expect(parsed('te respondo em 2h, ok? hoje ainda')[:times]).to eq([])
      expect(parsed('sua consulta é hoje, R$ 150')[:times]).to eq([])
      expect(parsed('sexta 15 hoje não')[:times]).to eq([])
    end

    it 'horário negado não é oferta ("15h15 não vai dar, só 16h")' do
      expect(parsed('Desculpa, 15h15 não vai dar, só às 16h na sexta')[:times]).to eq(['16:00'])
    end

    it 'o mesmo dia da semana vale hoje ou na próxima; "próxima" só na próxima', :aggregate_failures do
      expect(parsed('quarta às 14h')[:dates]).to contain_exactly(wednesday, wednesday + 7)
      expect(parsed('próxima quarta às 14h')[:dates]).to eq([wednesday + 7])
    end
  end

  describe '.authorization' do
    it 'a régua dos robôs nega a sexta 15:15, mas a oferta exata da equipe autoriza', :aggregate_failures do
      team_says("Consegui um encaixe para você dia #{dm} às 15h15 no Tatuapé")
      expect(Crm::AgendaSlots.slot_available?(account, date: friday, time: '15:15', unit: 'tatuape')).to be(false)

      auth = described_class.authorization(conversation, date: friday, time: '15:15', unit: 'tatuape')
      expect(auth).to include(doctor: 'Dr. Gustavo Bittar', time: '15:15', unit: 'tatuape')
      expect(described_class.note_text(auth)).to include('Encaixe autorizado pela equipe: Vaneide ofereceu').and include("#{dm} às 15:15")
    end

    it 'só o horário e o dia oferecidos (outro horário, outra unidade ou outro dia não)', :aggregate_failures do
      team_says("Consegui dia #{dm} às 15h15 no Tatuapé")
      expect(described_class.authorization(conversation, date: friday, time: '15:30', unit: 'tatuape')).to be_nil
      expect(described_class.authorization(conversation, date: friday, time: '15:15', unit: 'paulista')).to be_nil
      expect(described_class.authorization(conversation, date: friday + 7, time: '15:15', unit: 'tatuape')).to be_nil
    end

    it 'oferta vaga não autoriza marcar' do
      team_says('Acredito que sexta à tarde seja possível encontrar um encaixe')
      expect(described_class.authorization(conversation, date: friday, time: '15:15', unit: 'tatuape')).to be_nil
    end

    it 'nunca 3 no mesmo horário: 15:00 já tem 2' do
      team_says("Dia #{dm} às 15h dá")
      expect(described_class.authorization(conversation, date: friday, time: '15:00', unit: 'tatuape')).to be_nil
    end

    it 'vale a ÚLTIMA oferta da equipe; a correção sem dia herda o dia da anterior', :aggregate_failures do
      team_says("Dia #{dm} às 15h15 dá", at: 30.minutes.ago)
      team_says('Desculpa, 15h15 não vai dar, só às 16h', at: 5.minutes.ago)
      expect(described_class.authorization(conversation, date: friday, time: '15:15', unit: 'tatuape')).to be_nil
      expect(described_class.authorization(conversation, date: friday, time: '16:00', unit: 'tatuape')).to include(doctor: 'Dr. Gustavo Bittar')
    end

    it 'mensagem de robô, modelo da Meta ou com mais de 48 h não conta', :aggregate_failures do
      team_says("Dia #{dm} às 15h15 dá", cevico_ia_agent: 'atendente_agendamento')
      team_says("Dia #{dm} às 15h15 dá", template_params: { 'name' => 'x' })
      team_says("Dia #{dm} às 15h15 dá", at: 49.hours.ago)
      expect(described_class.authorization(conversation, date: friday, time: '15:15', unit: 'tatuape')).to be_nil
    end

    it 'uso único: depois de marcar, a mesma oferta não autoriza de novo' do
      team_says("Dia #{dm} às 15h15 dá")
      auth = described_class.authorization(conversation, date: friday, time: '15:15', unit: 'tatuape')
      described_class.consume!(conversation, auth)
      expect(described_class.authorization(conversation, date: friday, time: '15:15', unit: 'tatuape')).to be_nil
    end

    context 'with o "não" de verdade da Agenda' do
      it 'dia fechado' do
        CrmSetting.find_by(account: account).update!(agenda_config: agenda.merge('blocked_days' => [friday.to_s]))
        team_says("Dia #{dm} às 15h15 dá")
        expect(described_class.authorization(conversation, date: friday, time: '15:15', unit: 'tatuape')).to be_nil
      end

      it 'médico fechado no dia' do
        CrmSetting.find_by(account: account).update!(agenda_config: agenda.merge(
          'blocked_days' => [{ 'date' => friday.to_s, 'unit' => 'tatuape', 'doctor' => 'Dr. Gustavo Bittar' }]
        ))
        team_says("Dia #{dm} às 15h15 dá")
        expect(described_class.authorization(conversation, date: friday, time: '15:15', unit: 'tatuape')).to be_nil
      end

      it 'cadeado no horário' do
        CrmSetting.find_by(account: account).update!(agenda_config: agenda.merge(
          'blocked' => [{ 'date' => friday.to_s, 'time' => '15:15', 'unit' => 'tatuape' }]
        ))
        team_says("Dia #{dm} às 15h15 dá")
        expect(described_class.authorization(conversation, date: friday, time: '15:15', unit: 'tatuape')).to be_nil
      end

      it 'fora do horário do médico' do
        team_says("Dia #{dm} às 18h dá")
        expect(described_class.authorization(conversation, date: friday, time: '18:00', unit: 'tatuape')).to be_nil
      end

      it 'faixa reservada a outro tipo (só pós-operatório)' do
        CrmSetting.find_by(account: account).update!(agenda_config: { 'windows' => [gustavo.merge('only' => %w[pos_op])] })
        team_says("Dia #{dm} às 15h15 dá")
        expect(described_class.authorization(conversation, date: friday, time: '15:15', unit: 'tatuape')).to be_nil
      end
    end
  end

  describe '.context_line (o que a IA lê)' do
    it 'oferta exata: manda marcar nesse horário e nunca desmentir', :aggregate_failures do
      team_says("Dia #{dm} às 15h15 dá")
      line = described_class.context_line(conversation)
      expect(line).to include('OFERTA DA EQUIPE').and include('Vaneide').and include("#{dm} às 15:15 · Tatuapé (Dr. Gustavo Bittar)")
      expect(line).to include('ENCAIXE AUTORIZADO PELA EQUIPE').and include('NUNCA diga que esse horário não dá')
    end

    it 'oferta vaga: não nega, a equipe confirma e abre tarefa', :aggregate_failures do
      team_says("Acredito que na sexta #{dm} à tarde seja possível encontrar um encaixe")
      line = described_class.context_line(conversation)
      expect(line).to include('NUNCA diga que esse dia não tem vaga').and include('a equipe vai confirmar o horário certinho')
      expect(line).to include('abrir_tarefa').and include(dm)
    end

    it 'oferta exata num horário que a Agenda não aceita vira orientação de oferta vaga' do
      team_says("Dia #{dm} às 18h dá")
      expect(described_class.context_line(conversation)).to include('não consegue marcar esse horário sozinho').and include('abrir_tarefa')
    end

    it 'sem mensagem da equipe com dia: nada' do
      team_says('Oi Cris, tudo bem? Já te respondo')
      expect(described_class.context_line(conversation)).to be_nil
    end
  end

  describe 'gravação pelo Atendente (ResponderAgentJob#book!)' do
    let(:job) { Crm::ResponderAgentJob.new }
    let(:result) do
      { agendar: true, agendamento: { nome: 'Cris Souza', telefone: '+5511999990000', dia: friday.to_s, hora: '15:15', unidade: 'tatuape',
                                      procedimento: '', para_outra_pessoa: false, parentesco: '' } }
    end

    def book!
      job.send(:book!, account, conversation, result, 'atendente_agendamento')
    end

    it 'sem oferta da equipe o horário cheio para os robôs é recusado (como antes)' do
      expect(book!).to be(false)
    end

    it 'com a oferta exata grava como encaixe autorizado e anota quem autorizou', :aggregate_failures do
      team_says("Dia #{dm} às 15h15 dá, pode ser?")
      expect(book!).to be(true)
      task = account.tasks.find_by(title: 'Consulta: Cris Souza')
      expect(task.due_at).to eq(tz.parse("#{friday} 15:15"))
      expect(task.doctor).to eq('Dr. Gustavo Bittar')
      expect(task.description).to include('Encaixe autorizado pela equipe: Vaneide ofereceu')
      note = conversation.messages.where(message_type: :activity).last.content
      expect(note).to include('agendou').and include('Encaixe autorizado pela equipe')
    end

    it 'a oferta vale uma vez: outra marcação no mesmo encaixe é recusada' do
      team_says("Dia #{dm} às 15h15 dá")
      expect(book!).to be(true)
      other = result.deep_merge(agendamento: { nome: 'Outra Pessoa', telefone: '+5511977776666', para_outra_pessoa: true, parentesco: 'mãe' })
      expect(job.send(:book!, account, conversation, other, 'atendente_agendamento')).to be(false)
    end

    it 'a sombra mede o encaixe autorizado como vaga válida' do
      team_says("Dia #{dm} às 15h15 dá")
      expect(job.send(:slot_valid?, account, result[:agendamento], conversation)).to be(true)
    end
  end

  describe 'ferramentas do Atendente' do
    def tools(live: true)
      Crm::ResponderTools.new(conversation: conversation, agent_key: 'atendente_agendamento', live: live)
    end

    it 'horarios_do_dia mostra o encaixe da equipe por cima do "dia no limite"', :aggregate_failures do
      team_says("Dia #{dm} às 15h15 dá")
      result = tools.call('horarios_do_dia', { 'dia' => friday.to_s, 'unidade' => 'tatuape' })
      expect(result[:encaixe_da_equipe]).to eq([{ hora: '15:15', unidade: 'Tatuapé', unidade_chave: 'tatuape', medico: 'Dr. Gustavo Bittar' }])
      expect(result[:aviso]).to include('ENCAIXE AUTORIZADO PELA EQUIPE')
    end

    it 'horarios_do_dia com oferta vaga não deixa negar o dia' do
      team_says("Acredito que na sexta #{dm} à tarde seja possível encontrar um encaixe")
      result = tools.call('horarios_do_dia', { 'dia' => friday.to_s })
      expect(result[:aviso]).to include('NUNCA diga que esse dia não tem vaga').and include('abrir_tarefa')
    end

    it 'remarcar_consulta (antecipar) usa o encaixe autorizado e anota na consulta', :aggregate_failures do
      own = account.tasks.create!(title: 'Consulta: Cris Souza', task_type: 'consulta', modality: 'avaliacao', unit: 'tatuape',
                                  doctor: 'Dr. Gustavo Bittar', contact: contact, phone: contact.phone_number, creator: admin,
                                  due_at: tz.parse("#{friday + 14} 14:00"))
      team_says("Consigo antecipar para dia #{dm} às 15h15")
      create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, sender: contact, content: 'Pode ser sim')
      result = tools.call('remarcar_consulta', { 'id' => own.id, 'dia' => friday.to_s, 'hora' => '15:15', 'unidade' => 'tatuape' })
      expect(result[:ok]).to be(true)
      expect(own.reload.due_at).to eq(tz.parse("#{friday} 15:15"))
      expect(own.description).to include('Encaixe autorizado pela equipe')
    end
  end

  describe 'conversa que a IA lê (ResponderAgentService)' do
    let(:service) { Crm::ResponderAgentService.new(conversation: conversation, agent_key: 'atendente_agendamento') }

    it 'a fala da equipe vem com o nome e a oferta entra no contexto', :aggregate_failures do
      create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, sender: contact,
                       content: 'Consegue um encaixe sexta no Tatuapé?')
      team_says("Dia #{dm} às 15h15 dá", at: Time.current)
      expect(service.send(:build_transcript)).to include("CLÍNICA (equipe, Vaneide): Dia #{dm} às 15h15 dá")
      expect(service.send(:team_offer_line)).to include('OFERTA DA EQUIPE')
    end
  end
end
