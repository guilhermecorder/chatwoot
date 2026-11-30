require 'rails_helper'

# 🔎 item 433: vigia do agendamento em cima de conversas de verdade — quem
# nunca entra (consulta, parceiro, IA desligada de vez, simulador), quem é quem
# na linha do tempo e os dois ganchos lidos pelo Atendente na retomada.
RSpec.describe Crm::SchedulingWatch do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:user) { create(:user, account: account, role: :agent, name: 'Vaneide') }
  let(:contact) { create(:contact, account: account, name: 'Ana Souza', phone_number: '+5511988887777') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:agent_cfg) { { 'enabled' => true, 'mode' => 'live', 'inbox_ids' => [inbox.id], 'no_card' => true } }
  let!(:settings) { CrmSetting.create!(account: account, ai_config: { 'agents' => { 'atendente_agendamento' => agent_cfg } }) }
  let(:refused) do
    [[:paciente, 'Quero agendar a avaliação', 200], [:ia, CrmSchedulingWatchHelpers::SLOT_OFFER, 199],
     [:paciente, 'Pode ser segunda às 08:00', 190], [:ia, Crm::ResponderAgentJob::SLOT_TAKEN_TEXT, 189]]
  end

  before { Rails.cache.clear }

  describe '.config' do
    it 'vem desligado, em modo lista, 72 h e teto de 15, com o aviso desligado às 11h e às 14h', :aggregate_failures do
      cfg = described_class.config(settings.ai_config)
      expect(cfg).to include('enabled' => false, 'mode' => 'lista', 'hours' => 72, 'daily_cap' => 15)
      expect(cfg['notify']).to include('enabled' => false, 'inbox_id' => nil, 'template_params' => {}, 'times' => %w[11:00 14:00])
      expect(cfg['notify']['phases'].keys).to eq(%w[agendamento conducao cirurgia])
    end

    it 'só aceita valores válidos (modo, limites, horários e telefone)', :aggregate_failures do
      cfg = described_class.config('scheduling_watch' => {
                                     'enabled' => true, 'mode' => 'turbo', 'hours' => 9999, 'daily_cap' => '-3',
                                     'notify' => { 'times' => ['25:00', '9:30', 'abc'], 'inbox_id' => '7',
                                                   'phases' => { 'agendamento' => { 'name' => ' Vaneide ', 'phone' => '+55 (11) 91234-5678',
                                                                                    'enabled' => true },
                                                                 'conducao' => { 'phone' => '123' } } }
                                   })
      expect(cfg).to include('enabled' => true, 'mode' => 'lista', 'hours' => 168, 'daily_cap' => 0)
      expect(cfg['notify']).to include('times' => ['09:30'], 'inbox_id' => 7)
      expect(cfg['notify']['phases']['agendamento']).to eq('name' => 'Vaneide', 'phone' => '+5511912345678', 'enabled' => true)
      expect(cfg['notify']['phases']['conducao']['phone']).to eq('')
    end

    it 'telefone digitado só com DDD + número ganha o 55 do Brasil', :aggregate_failures do
      phone_of = lambda do |typed|
        described_class.config('scheduling_watch' => { 'notify' => { 'phases' => { 'agendamento' => { 'phone' => typed } } } })
                       .dig('notify', 'phases', 'agendamento', 'phone')
      end
      expect(phone_of.call('11 97000-9999')).to eq('+5511970009999')
      expect(phone_of.call('(11) 3000-9999')).to eq('+551130009999')
      expect(phone_of.call('+55 11 97000-9999')).to eq('+5511970009999')
      expect(phone_of.call('5511970009999')).to eq('+5511970009999')
    end
  end

  describe '.detect' do
    it 'acha o caso numa conversa de verdade (texto fixo do sistema, sem consulta gravada)', :aggregate_failures do
      watch_talk(conversation, refused)
      found = described_class.detect(conversation)
      expect(found).to include(motivo: 'horario_recusado', tipo: 'sistema',
                               msg: conversation.messages.where(message_type: :incoming).maximum(:id))
    end

    it 'sai quem já tem consulta futura' do
      watch_talk(conversation, refused)
      account.tasks.create!(title: 'Consulta: Ana Souza', task_type: 'consulta', unit: 'paulista', creator: user, contact: contact,
                            phone: contact.phone_number, due_at: 2.days.from_now)
      expect(described_class.detect(conversation)).to be_nil
    end

    it 'sai quem teve consulta dentro da janela (foi atendido ontem)' do
      watch_talk(conversation, refused)
      account.tasks.create!(title: 'Consulta: Ana Souza', task_type: 'consulta', unit: 'paulista', creator: user, contact: contact,
                            phone: contact.phone_number, due_at: 20.hours.ago)
      expect(described_class.detect(conversation)).to be_nil
    end

    it 'consulta cancelada não conta como consulta' do
      watch_talk(conversation, refused)
      account.tasks.create!(title: 'Consulta: Ana Souza', task_type: 'consulta', unit: 'paulista', creator: user, contact: contact,
                            phone: contact.phone_number, due_at: 2.days.from_now, canceled_at: 1.hour.ago)
      expect(described_class.detect(conversation)).to include(motivo: 'horario_recusado')
    end

    it 'sai o paciente de parceiro (caixa do Oftalmofácil)' do
      watch_talk(conversation, refused)
      Cevico::SettingMerge.merge!(settings, :agenda_config) { |cfg| cfg.merge('oftalmofacil' => { 'partner_inbox_ids' => [inbox.id] }) }
      expect(described_class.detect(conversation)).to be_nil
    end

    it 'sai quem está com a IA desligada de vez' do
      watch_talk(conversation, refused)
      Crm::AiBlock.block!(contact, user: user, reason: 'pediu')
      expect(described_class.detect(conversation.reload)).to be_nil
    end

    it 'sai a conversa do simulador e o celular de teste da equipe', :aggregate_failures do
      watch_talk(conversation, refused)
      Cevico::AttributeMerge.merge!(conversation) { |attrs| attrs.merge('cevico_simulado' => true) }
      expect(described_class.detect(conversation)).to be_nil

      Cevico::AttributeMerge.merge!(conversation) { |attrs| attrs.except('cevico_simulado') }
      Cevico::AttributeMerge.merge!(contact) { |attrs| attrs.merge(Crm::Journey::TestContact::KEY => user.id) }
      expect(described_class.detect(conversation.reload)).to be_nil
    end

    it 'sai quem não falou dentro do alcance (padrão 72 h)' do
      watch_talk(conversation, [[:paciente, 'Quero agendar', 80 * 60], [:ia, Crm::ResponderAgentJob::SLOT_TAKEN_TEXT, (80 * 60) - 1]])
      expect(described_class.detect(conversation)).to be_nil
    end

    it 'lembrete e mensagem modelo não contam como fala; nota à mão e mensagem da equipe encerram o assunto', :aggregate_failures do
      watch_talk(conversation, refused + [[:lembrete, 'Oi! Ainda quer agendar?', 100]])
      expect(described_class.detect(conversation)).to include(motivo: 'horario_recusado')

      watch_talk(conversation, [[:equipe, 'Oi Ana, aqui é a Vaneide', 90]], user: user)
      expect(described_class.detect(conversation)).to be_nil
    end

    it 'a pausa ativa do atendente (chavinha) muda o tipo do "sem resposta" para equipe' do
      watch_talk(conversation, [[:paciente, 'Gostaria de agendar a consulta de avaliação, fico no aguardo dos dias e horários', 90]])
      expect(described_class.detect(conversation)).to include(motivo: 'sem_resposta', tipo: 'sistema')

      Cevico::AttributeMerge.merge!(conversation) do |attrs|
        attrs.merge(Crm::ResponderAgentJob::STATE_KEY => { 'paused' => true, 'reason' => 'botao', 'at' => 2.hours.ago.iso8601 })
      end
      expect(described_class.detect(conversation)).to include(motivo: 'sem_resposta', tipo: 'equipe')
    end
  end

  describe 'ganchos da retomada' do
    let!(:last_message) { watch_talk(conversation, refused) }
    let(:trigger) { conversation.messages.where(message_type: :incoming).maximum(:id) }

    def retomar!
      described_class.write_stamp!(conversation) do |_old|
        { 'motivo' => 'horario_recusado', 'tipo' => 'sistema', 'status' => 'aberto', 'acao' => 'retomou', 'msg' => trigger,
          'floor' => last_message.id, 'detectado_at' => Time.current.utc.iso8601 }
      end
    end

    it 'sem retomada, o "já respondi" do atendente continua igual (a IA já respondeu àquela mensagem)', :aggregate_failures do
      expect(described_class.resume_floor(conversation, trigger)).to eq(0)
      expect(Crm::ResponderAgentJob.already_replied?(conversation, trigger)).to be(true)
      expect(described_class.resume_line(conversation)).to be_nil
    end

    it 'com a retomada pedida, a IA pode falar UMA vez: depois do balão novo volta a contar como respondido', :aggregate_failures do
      retomar!
      expect(Crm::ResponderAgentJob.already_replied?(conversation, trigger)).to be(false)
      expect(described_class.resume_line(conversation)).to include('vigia do agendamento', 'o sistema pediu outra escolha')

      watch_talk(conversation, [[:ia, 'Oi Ana! Tenho terça às 09:30, pode ser?', 0]])
      expect(Crm::ResponderAgentJob.already_replied?(conversation, trigger)).to be(true)
      expect(described_class.resume_line(conversation)).to be_nil
    end

    it 'o piso só vale para a mensagem da retomada: se o paciente escreve de novo, vale a regra normal', :aggregate_failures do
      retomar!
      newer = watch_talk(conversation, [[:paciente, 'Oi, ainda tem vaga?', 0]])
      expect(described_class.resume_floor(conversation, newer.id)).to eq(0)
      expect(described_class.resume_line(conversation)).to be_nil
    end
  end

  describe '.mark!' do
    it 'marca como visto ou descartado com quem e quando; sem caso, não faz nada', :aggregate_failures do
      expect(described_class.mark!(conversation, 'visto', user: user)).to be_nil

      described_class.write_stamp!(conversation) { |_old| { 'motivo' => 'negado', 'status' => 'aberto', 'acao' => 'aguardando' } }
      expect(described_class.mark!(conversation, 'qualquer', user: user)).to be_nil
      stamp = described_class.mark!(conversation, 'visto', user: user)
      expect(stamp).to include('status' => 'visto', 'visto_por' => 'Vaneide')
      expect(stamp['visto_at']).to be_present
    end
  end

  it 'resume os casos para o aviso: "2 com horário recusado, 1 sem resposta"' do
    stamps = [{ 'motivo' => 'sem_resposta' }, { 'motivo' => 'horario_recusado' }, { 'motivo' => 'horario_recusado' }]
    expect(described_class.summary(stamps)).to eq('2 com horário recusado, 1 sem resposta')
  end
end
