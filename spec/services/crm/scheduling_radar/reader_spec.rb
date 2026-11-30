require 'rails_helper'

# 📡 item 434: o leitor de IA do radar do agendamento. A resposta da IA é
# simulada; o que se testa é (1) o que vai para a IA, (2) a conferência do
# veredito pelo sistema e (3) os casos reais de 28–30/11 em que as regras de
# texto erravam (conversas anonimizadas).
RSpec.describe Crm::SchedulingRadar::Reader do
  let(:account) { create(:account) }
  let(:now) { Time.zone.parse('2026-11-30 14:05:00') } # segunda 30/11, 11:05 em São Paulo
  let(:base) do
    { 'leitura' => 'Recebeu duas opções de horário e não respondeu.', 'veredito' => 'retomar', 'retomar_de' => '', 'dia' => '', 'hora' => '',
      'unidade' => '', 'evidencia' => '', 'motivo' => '', 'recusa_clara' => false, 'voltar_em' => '', 'confianca' => 'alta' }
  end

  before { CrmSetting.create!(account: account, ai_config: { 'api_key' => 'sk-teste', 'openai_api_key' => 'sk-openai' }) }

  # a resposta do fornecedor é simulada (objetos do gem, sem classe pública estável)
  # rubocop:disable RSpec/VerifiedDoubles
  def stub_ai(json)
    usage = double('usage', input_tokens: 4000, cache_creation_input_tokens: 0, cache_read_input_tokens: 0, output_tokens: 120)
    message = double('resposta', content: [double('bloco', type: :text, text: json)], usage: usage)
    messages = double('messages', create: message)
    allow_any_instance_of(described_class).to receive(:client).and_return(double('client', messages: messages)) # rubocop:disable RSpec/AnyInstance
    messages
  end
  # rubocop:enable RSpec/VerifiedDoubles

  def read(transcript, answer, patient_texts: [], context: [], model: 'gpt-6-luna')
    stub_ai(base.merge(answer.stringify_keys).to_json)
    described_class.new(account: account, transcript: transcript, patient_texts: patient_texts, context: context, model: model, now: now).call
  end

  describe 'a chamada' do
    it 'manda a conversa inteira com a data de hoje, pede JSON no formato fixo e registra o gasto', :aggregate_failures do
      transcript = "[seg 30/11 08:10] PACIENTE: Quero agendar\n[seg 30/11 08:11] ATENDENTE (IA): Tenho 03/12 às 08:30 ou 09:10 na Paulista."
      messages = stub_ai(base.merge('retomar_de' => 'ofereceu 03/12 08:30 e 09:10 e ele não respondeu').to_json)

      result = described_class.new(account: account, transcript: transcript, model: 'gpt-6-luna', now: now,
                                   context: ['O radar JÁ retomou esta conversa 1 vez(es) depois da última fala do paciente.']).call

      expect(result).to include('veredito' => 'retomar', 'retomar_de' => 'ofereceu 03/12 08:30 e 09:10 e ele não respondeu',
                                'modelo' => 'gpt-6-luna')
      expect(result['custo']).to be > 0
      expect(messages).to have_received(:create) do |params|
        expect(params[:model]).to eq('gpt-6-luna')
        expect(params[:output_config][:format]).to include(type: 'json_schema')
        expect(params[:output_config][:format][:schema][:properties][:veredito][:enum]).to eq(%w[agendar_agora retomar equipe encerrar adiou nada])
        # 🌡️ item 438: a temperatura do paciente, obrigatória no formato
        expect(params[:output_config][:format][:schema][:properties][:temperatura][:enum]).to eq(%w[quente morno frio])
        expect(params[:output_config][:format][:schema][:required]).to include('temperatura')
        user = params[:messages].first[:content]
        expect(user).to include('AGORA: seg, 30/11/2026 11:05', 'O radar JÁ retomou esta conversa 1 vez', 'PACIENTE: Quero agendar')
        expect(params[:system_].first[:text]).to include('RADAR DO AGENDAMENTO', 'REGRAS INEGOCIÁVEIS', 'NUNCA envia nada ao paciente',
                                                         'TEMPERATURA')
      end
      expect(Crm::AiUsage.where(account: account, agent_key: 'radar_agendamento').count).to eq(1)
    end

    it 'sem a chave do motor escolhido cai no plano B (o radar não para por falta de chave)' do
      CrmSetting.find_by(account: account).update!(ai_config: { 'api_key' => 'sk-teste' })
      messages = stub_ai(base.to_json)
      described_class.new(account: account, transcript: 'PACIENTE: oi', model: 'gpt-6-luna', now: now).call
      expect(messages).to have_received(:create) { |params| expect(params[:model]).to eq('claude-haiku-5-5') }
    end

    it 'sem chave nenhuma, conversa vazia, resposta fora do formato ou erro do fornecedor: devolve erro (sem regra de reserva)',
       :aggregate_failures do
      expect(read('PACIENTE: oi', { 'veredito' => 'talvez' })).to eq(error: 'a IA devolveu um veredito fora do formato')
      expect(described_class.new(account: account, transcript: '', now: now).call[:error]).to eq('conversa vazia')
      allow_any_instance_of(described_class).to receive(:client).and_raise(StandardError, 'timeout') # rubocop:disable RSpec/AnyInstance
      expect(described_class.new(account: account, transcript: 'PACIENTE: oi', now: now).call[:error]).to eq('timeout')
      CrmSetting.find_by(account: account).update!(ai_config: {})
      expect(described_class.new(account: account, transcript: 'PACIENTE: oi', now: now).call[:error]).to include('sem chave')
    end
  end

  describe 'a conferência do veredito (o sistema não confia cegamente na IA)' do
    let(:said) { ['Pode ser quinta às 9:45 na Paulista', 'Oi, quero agendar'] }
    let(:choice) do
      { 'veredito' => 'agendar_agora', 'dia' => '2026-12-03', 'hora' => '9:45', 'unidade' => 'paulista',
        'evidencia' => 'pode ser quinta as 9:45 na paulista' }
    end

    def check(answer, texts = said)
      described_class.validate(base.merge(answer), patient_texts: texts, now: now)
    end

    it 'agendar_agora só vale com dia futuro, hora, unidade conhecida E a fala do paciente que existe na conversa', :aggregate_failures do
      expect(check(choice)).to include('veredito' => 'agendar_agora', 'dia' => '2026-12-03', 'hora' => '09:45', 'unidade' => 'paulista')
      expect(check(choice.merge('dia' => '2026-11-27'))).to include('veredito' => 'retomar') # dia que já passou
      expect(check(choice.merge('hora' => 'de manhã'))).to include('veredito' => 'retomar')
      expect(check(choice.merge('unidade' => ''))).to include('veredito' => 'retomar')
      expect(check(choice.merge('evidencia' => 'sim, pode marcar às 10:30'))).to include('veredito' => 'retomar') # fala inventada
      expect(check(choice.merge('evidencia' => ''))).to include('veredito' => 'retomar')
      downgraded = check(choice.merge('unidade' => ''))
      expect(downgraded['rebaixado']).to include('agendar_agora sem dia, hora, unidade')
      expect(downgraded['retomar_de']).to be_present
    end

    it 'encerrar só leva a etiqueta de perda com recusa clara E confiança alta', :aggregate_failures do
      expect(check('veredito' => 'encerrar', 'recusa_clara' => true, 'motivo' => 'operou em outro lugar')).to include('recusa_clara' => true)
      expect(check('veredito' => 'encerrar', 'recusa_clara' => true, 'confianca' => 'media')).to include('recusa_clara' => false)
      expect(check('veredito' => 'encerrar', 'recusa_clara' => false)).to include('recusa_clara' => false, 'motivo' => base['leitura'])
    end

    it 'adiou: só aceita data de amanhã até 120 dias; fora disso vale o prazo padrão', :aggregate_failures do
      expect(check('veredito' => 'adiou', 'voltar_em' => '2026-12-16')).to include('voltar_em' => '2026-12-16')
      expect(check('veredito' => 'adiou', 'voltar_em' => '2026-11-30')).not_to have_key('voltar_em')
      expect(check('veredito' => 'adiou', 'voltar_em' => '2027-08-01')).not_to have_key('voltar_em')
      expect(check('veredito' => 'adiou', 'voltar_em' => 'mês que vem')).not_to have_key('voltar_em')
    end

    it 'temperatura: só quente, morno ou frio; fora disso fica sem (a lista usa a regra)', :aggregate_failures do
      expect(check('temperatura' => 'quente')).to include('temperatura' => 'quente')
      expect(check('veredito' => 'adiou', 'temperatura' => 'morno')).to include('temperatura' => 'morno')
      expect(check('temperatura' => 'fervendo')).not_to have_key('temperatura')
      expect(check({})).not_to have_key('temperatura')
    end

    it 'veredito desconhecido ou sem leitura não é usado', :aggregate_failures do
      expect(check('veredito' => 'insistir')).to be_nil
      expect(check('leitura' => '')).to be_nil
      expect(described_class.validate('texto solto')).to be_nil
    end
  end

  # Conversas reais de 28–30/11 (nomes e telefones trocados) em que as regras de
  # texto do vigia erravam. A resposta da IA é simulada: o teste garante o que
  # o sistema FAZ com cada veredito destes casos.
  describe 'casos reais em que as regras de texto erravam' do
    it '"se quiser, já deixo reservado" sem resposta do paciente NÃO é reserva feita: é retomar', :aggregate_failures do
      transcript = <<~TXT
        [sáb 28/11 10:02] PACIENTE: Boa tarde, queria saber o valor da avaliação
        [sáb 28/11 10:03] ATENDENTE (IA): A avaliação com todos os exames é R$ 150. Tenho segunda 30/11 às 08:30 na Paulista. Se quiser, já deixo reservado pra você.
      TXT
      result = read(transcript, { 'veredito' => 'agendar_agora', 'dia' => '2026-11-30', 'hora' => '08:30', 'unidade' => 'paulista',
                                  'evidencia' => 'Se quiser, já deixo reservado pra você' },
                    patient_texts: ['Boa tarde, queria saber o valor da avaliação'])
      # mesmo se a IA errar e disser agendar_agora, a "evidência" não é fala do paciente: vira retomada
      expect(result).to include('veredito' => 'retomar')
      expect(result).not_to have_key('dia')
    end

    it '"Sim" a dois horários não escolhe nenhum: a IA devolve retomar com a instrução de ficar com o primeiro' do
      result = read("[dom 29/11 19:40] ATENDENTE (IA): Tenho 03/12 às 08:30 ou às 09:10 na Paulista. Qual prefere?\n[dom 29/11 19:55] PACIENTE: Sim",
                    { 'veredito' => 'retomar', 'retomar_de' => 'respondeu só "sim" a dois horários: ficar com 08:30 e pedir o nome completo' },
                    patient_texts: ['Sim'])
      expect(result).to include('veredito' => 'retomar',
                                'retomar_de' => 'respondeu só "sim" a dois horários: ficar com 08:30 e pedir o nome completo')
    end

    it '"não será possível" e "ela não quer marcar" são encerrar, não "a um passo"' do
      result = read('[sáb 28/11 15:10] PACIENTE: Falei com minha mãe e ela não quer marcar, não será possível',
                    { 'veredito' => 'encerrar', 'motivo' => 'a mãe não quer fazer', 'recusa_clara' => true })
      expect(result).to include('veredito' => 'encerrar', 'recusa_clara' => true, 'motivo' => 'a mãe não quer fazer')
    end

    it '"amanhã eu respondo" e "ainda não dá" são adiou, com a data quando ele deu' do
      result = read('[dom 29/11 21:02] PACIENTE: Ainda não dá, amanhã eu respondo', { 'veredito' => 'adiou', 'voltar_em' => '2026-12-01' })
      expect(result).to include('veredito' => 'adiou', 'voltar_em' => '2026-12-01')
    end

    it '"ok" e "eu que agradeço" depois de tudo respondido são nada (não é paciente sem resposta)' do
      result = read("[sáb 28/11 09:00] ATENDENTE (IA): Qualquer dúvida é só chamar!\n[sáb 28/11 09:01] PACIENTE: Eu que agradeço",
                    { 'veredito' => 'nada' })
      expect(result).to include('veredito' => 'nada')
    end

    it '"quero atendimento humano" é caso da equipe, com o resumo' do
      result = read('[dom 29/11 11:20] PACIENTE: Quero atendimento humano, tenho ceratocone',
                    { 'veredito' => 'equipe', 'motivo' => 'pediu uma pessoa; tem ceratocone' })
      expect(result).to include('veredito' => 'equipe', 'motivo' => 'pediu uma pessoa; tem ceratocone')
    end
  end
end
