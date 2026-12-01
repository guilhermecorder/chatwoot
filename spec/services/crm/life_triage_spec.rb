require 'rails_helper'

# 🚦 01/12/2026 (LIFE): Conversas 2.0 — cada conversa recente em UMA fila, do mais quente para o mais frio.
RSpec.describe Crm::LifeTriage do
  let(:tz) { ActiveSupport::TimeZone['America/Sao_Paulo'] }
  let(:now) { tz.parse('2026-12-01 15:00') } # terça, horário comercial
  let(:account) { create(:account) }
  let!(:atendente) { create(:user, account: account, role: :agent, name: 'Marina') }
  let(:inbox) { create(:inbox, account: account) }
  let(:pipeline) { Crm::Pipeline.create!(account: account, name: 'Life', position: 0) }
  let!(:stages) do
    ['Novos Contatos', 'Solicitação da Conta', 'Orçamento Enviado', 'Sem Interesse', 'Vistoria Técnica Agendada', 'Negociação',
     'Contrato Assinado'].each_with_index.to_h { |name, i| [name, Crm::Stage.create!(pipeline: pipeline, name: name, position: i)] }
  end

  before { travel_to now }

  def lead(name, stage: nil)
    contact = create(:contact, account: account, name: name)
    Crm::Contact.create!(contact: contact, pipeline: pipeline, stage: stages[stage]) if stage
    create(:conversation, account: account, inbox: inbox, contact: contact)
  end

  def msg(conversation, at, type: :incoming, sender: nil, attrs: {}, content: 'oi') # rubocop:disable Metrics/ParameterLists
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: type,
                     sender: type == :incoming ? conversation.contact : sender, content: content, created_at: at,
                     additional_attributes: attrs)
  end

  def ai(conversation, at, content: 'Olá! Sou a atendente da LIFE.')
    msg(conversation, at, type: :outgoing, attrs: { 'cevico_ia_agent' => 'atendente_agendamento' }, content: content)
  end

  def call_human(conversation, at, motivo: 'quer negociar o preço')
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :activity, private: true,
                     content: "🙋 Atendente pediu ATENDIMENTO HUMANO nesta conversa (tarefa aberta no Meu Painel). #{motivo}", created_at: at)
  end

  def payload
    described_class.list(account: account, now: Time.current).payload
  end

  def row_of(conversation)
    described_class.list(account: account, now: Time.current).rows_for_ids([conversation.id]).first
  end

  describe 'as filas' do
    it 'cliente falou por último e ninguém respondeu: sem atendimento', :aggregate_failures do
      conv = lead('Ana', stage: 'Novos Contatos')
      msg(conv, now - 1.hour, content: 'Quanto custa para uma conta de 400?')

      row = row_of(conv)
      expect(row).to include(fila: 'sem_atendimento', motivo: 'ninguem_respondeu', etapa: 'novo_contato', temperatura: 'quente',
                             status: 'aberto', quem_falou: 'cliente', precisa_gente: true)
      expect(row[:ultima_msg]).to eq('Quanto custa para uma conta de 400?')
      expect(row[:resumo]).to include('a LIFE nunca respondeu')
    end

    it 'a IA pediu gente e nenhuma pessoa respondeu: para você, mesmo com a IA falando depois', :aggregate_failures do
      conv = lead('Bruno', stage: 'Orçamento Enviado')
      msg(conv, now - 3.hours, content: 'Consegue um desconto?')
      call_human(conv, now - 2.hours)
      ai(conv, now - 110.minutes, content: 'Já chamei uma pessoa da equipe.')

      row = row_of(conv)
      expect(row).to include(fila: 'para_voce', motivo: 'ia_chamou', etapa: 'orcamento', etapa_nome: 'Orçamento Enviado',
                             funil: 'Life', etapa_cor: stages['Orçamento Enviado'].color, temperatura: 'quente', pedidos: 1,
                             cliente_esperando: false)
      expect(row[:minutos]).to eq(120)
    end

    it 'quando uma pessoa responde, o pedido da IA está atendido e a conversa sai de "para você"', :aggregate_failures do
      conv = lead('Carla', stage: 'Orçamento Enviado')
      msg(conv, now - 3.hours)
      call_human(conv, now - 2.hours)
      msg(conv, now - 30.minutes, type: :outgoing, sender: atendente, content: 'Oi Carla, aqui é a Marina.')

      expect(row_of(conv)).to include(fila: 'ia_cuidando', sub: 'equipe_conversando', teve_pessoa: true)
    end

    it 'mensagem de robô em nome de um usuário não conta como pessoa' do
      conv = lead('Davi', stage: 'Orçamento Enviado')
      msg(conv, now - 3.hours)
      call_human(conv, now - 2.hours)
      msg(conv, now - 1.hour, type: :outgoing, sender: atendente, attrs: { 'cevico_followup_bot_id' => 7 }, content: 'Bom dia!')

      expect(row_of(conv)).to include(fila: 'para_voce', motivo: 'ia_chamou', teve_pessoa: false)
    end

    it 'a IA respondeu há pouco: IA cuidando; calada há mais de 3 h: follow-up', :aggregate_failures do
      conversando = lead('Edu', stage: 'Novos Contatos')
      msg(conversando, now - 20.minutes)
      ai(conversando, now - 19.minutes)
      parada = lead('Fabi', stage: 'Solicitação da Conta')
      msg(parada, now - 2.days)
      ai(parada, now - 2.days + 1.minute)

      expect(row_of(conversando)).to include(fila: 'ia_cuidando', sub: 'ia_conversando', precisa_gente: false)
      expect(row_of(parada)).to include(fila: 'follow_up', sub: 'sem_resposta')
    end

    it 'cartão em "Sem Interesse" ou etiqueta de perda: encerrada', :aggregate_failures do
      perdido = lead('Gil', stage: 'Sem Interesse')
      msg(perdido, now - 1.hour, content: 'não quero, obrigado')
      etiqueta = lead('Hugo', stage: 'Orçamento Enviado')
      msg(etiqueta, now - 1.hour)
      etiqueta.contact.add_labels(['perda_sem_interesse'])

      expect(row_of(perdido)).to include(fila: 'encerrada', sub: 'recusou')
      expect(row_of(etiqueta)).to include(fila: 'encerrada', sub: 'recusou')
    end

    it 'cliente da casa sem nada esperando: fechou; se ele escreve, volta para a fila de trabalho', :aggregate_failures do
      quieto = lead('Iara', stage: 'Contrato Assinado')
      msg(quieto, now - 5.days)
      msg(quieto, now - 5.days + 10.minutes, type: :outgoing, sender: atendente, content: 'Contrato recebido!')
      esperando = lead('João', stage: 'Contrato Assinado')
      msg(esperando, now - 1.hour, content: 'Quando vem a instalação?')

      expect(row_of(quieto)).to include(fila: 'fechou', sub: 'com_pessoa', etapa: 'fechou')
      expect(row_of(esperando)).to include(fila: 'sem_atendimento', etapa: 'fechou')
    end

    it 'IA desligada de vez com o cliente esperando: para você' do
      conv = lead('Kátia', stage: 'Novos Contatos')
      msg(conv, now - 1.hour)
      Cevico::AttributeMerge.merge!(conv.contact) { |attrs| attrs.merge(Crm::AiBlock::KEY => { 'at' => now.iso8601 }) }

      expect(row_of(conv)).to include(fila: 'para_voce', motivo: 'ia_desligada')
    end

    it 'conversa simulada ou sem mensagem pública fica fora' do
      lead('Vazia', stage: 'Novos Contatos')
      simulada = lead('Simulada')
      msg(simulada, now - 1.hour)
      Cevico::AttributeMerge.merge!(simulada) { |attrs| attrs.merge('cevico_simulado' => true) }

      expect(payload[:total]).to eq(0)
    end
  end

  describe 'cortesia não é espera' do
    it 'agradecimento, votos e emoji depois de a LIFE falar vão para "Só agradeceu"', :aggregate_failures do
      votos = lead('Agrimaldo', stage: 'Orçamento Enviado')
      ai(votos, now - 5.hours, content: 'Segue o seu orçamento. Qualquer dúvida, é só chamar.')
      msg(votos, now - 4.hours, content: 'Um ótimo e abençoado final de ano')
      joia = lead('Castelinho', stage: 'Solicitação da Conta')
      ai(joia, now - 5.hours)
      msg(joia, now - 4.hours, content: '👍')

      expect(row_of(votos)).to include(fila: 'follow_up', sub: 'cortesia', rotulo: 'Só agradeceu', precisa_gente: false)
      expect(row_of(joia)).to include(fila: 'follow_up', sub: 'cortesia')
      expect(payload[:filas].find { |f| f[:key] == 'follow_up' }[:sub].find { |s| s[:key] == 'cortesia' }[:total]).to eq(2)
    end

    it 'pergunta, resposta curta, cumprimento de abertura e primeiro contato continuam esperando', :aggregate_failures do
      { 'Obrigado! Mas quanto fica a parcela?' => 'pergunta', 'Sim' => 'sim', 'Pode mandar' => 'pode', 'Bom dia' => 'abertura',
        'Ok, minha conta vem 450' => 'número' }.each do |texto, nome|
        conv = lead(nome, stage: 'Orçamento Enviado')
        ai(conv, now - 5.hours)
        msg(conv, now - 1.hour, content: texto)
        expect(row_of(conv)).to include(fila: 'sem_atendimento'), "esperava espera para #{texto.inspect}"
      end
      primeiro = lead('Primeiro contato')
      msg(primeiro, now - 1.hour, content: 'ok')
      expect(row_of(primeiro)).to include(fila: 'sem_atendimento')
    end

    it '"ok" ou 👍 depois de uma pergunta nossa é resposta; agradecimento vale sempre', :aggregate_failures do
      consentiu = lead('Consentiu', stage: 'Solicitação da Conta')
      ai(consentiu, now - 5.hours, content: 'Posso te mandar o orçamento por aqui?')
      msg(consentiu, now - 1.hour, content: 'Ok')
      joia = lead('Joia', stage: 'Solicitação da Conta')
      ai(joia, now - 5.hours, content: 'Podemos marcar a vistoria para terça?')
      msg(joia, now - 1.hour, content: '👍')
      agradeceu = lead('Agradeceu', stage: 'Orçamento Enviado')
      ai(agradeceu, now - 5.hours, content: 'Ficou alguma dúvida?')
      msg(agradeceu, now - 1.hour, content: 'Um ótimo e abençoado final de ano')

      expect(row_of(consentiu)).to include(fila: 'sem_atendimento')
      expect(row_of(joia)).to include(fila: 'sem_atendimento')
      expect(row_of(agradeceu)).to include(fila: 'follow_up', sub: 'cortesia')
    end

    it 'foto ou áudio nunca é cortesia' do
      conv = lead('Com foto', stage: 'Solicitação da Conta')
      ai(conv, now - 5.hours)
      foto = msg(conv, now - 1.hour, content: '')
      foto.attachments.create!(account_id: account.id, file_type: :image, external_url: 'https://example.com/conta.jpg')

      expect(row_of(conv)).to include(fila: 'sem_atendimento')
    end

    it 'o pedido de gente da IA continua valendo mesmo se o cliente só agradeceu' do
      conv = lead('Pediu gente', stage: 'Orçamento Enviado')
      msg(conv, now - 4.hours, content: 'Consegue um desconto?')
      call_human(conv, now - 3.hours)
      ai(conv, now - 170.minutes, content: 'Já chamei uma pessoa da equipe.')
      msg(conv, now - 160.minutes, content: 'Obrigado')

      expect(row_of(conv)).to include(fila: 'para_voce', motivo: 'ia_chamou')
    end

    it 'reconhece cortesia sem confundir com resposta', :aggregate_failures do
      c = Crm::LifeTriage::Courtesy
      ['Obrigado!', 'ok', 'Muito obrigada, bom dia pra você também', 'Amém, igualmente 🙏', 'Combinado, até mais', 'kkkk valeu',
       '👍', ''].each { |t| expect(c.courtesy?(t)).to be(true), "esperava cortesia: #{t.inspect}" }
      expect(c.courtesy?('ok', after_question: true)).to be(false)
      expect(c.courtesy?('👍', after_question: true)).to be(false)
      expect(c.courtesy?('Obrigado', after_question: true)).to be(true)
      ['Bom dia', 'Oi', 'Sim', 'Não', 'Pode', 'Quero', 'Ok, pode mandar', 'Obrigado, vou ver com minha esposa', 'Qual o valor?',
       '400', 'https://exemplo.com', 'Fechado'].each { |t| expect(c.courtesy?(t)).to be(false), "não é cortesia: #{t.inspect}" }
    end
  end

  describe 'a ordem: o mais quente primeiro' do
    it 'quente antes de morno antes de frio; perto de fechar antes; visto por último', :aggregate_failures do
      frio = lead('Frio', stage: 'Novos Contatos')
      msg(frio, now - 20.days)
      morno = lead('Morno', stage: 'Novos Contatos')
      msg(morno, now - 2.days)
      quente = lead('Quente', stage: 'Novos Contatos')
      msg(quente, now - 2.hours)
      fundo = lead('Fundo', stage: 'Vistoria Técnica Agendada')
      msg(fundo, now - 1.hour)
      visto = lead('Visto', stage: 'Negociação')
      msg(visto, now - 30.minutes)
      described_class.mark!(account: account, conversation: visto, status: 'visto', user: atendente)

      data = payload
      expect(data[:rows].pluck(:name)).to eq(%w[Fundo Quente Morno Frio Visto])
      expect(data[:rows].pluck(:temperatura)).to eq(%w[quente quente morno frio quente])
      fila = data[:filas].find { |f| f[:key] == 'sem_atendimento' }
      expect(fila).to include(total: 5, quentes: 2, mornos: 1, frios: 1, vistos: 1)
    end

    it 'perto de fechar esfria mais devagar (1 dia útil ainda é quente)' do
      expect(Crm::LifeTriage::Classifier.temperature_for(500, true).first).to eq('quente')
      expect(Crm::LifeTriage::Classifier.temperature_for(500, false).first).to eq('morno')
      expect(Crm::LifeTriage::Classifier.temperature_for(2_000, true).first).to eq('morno')
      expect(Crm::LifeTriage::Classifier.temperature_for(2_000, false).first).to eq('frio')
    end
  end

  describe 'visto' do
    it 'vale enquanto a última mensagem é a mesma; mensagem nova reabre', :aggregate_failures do
      conv = lead('Lia', stage: 'Novos Contatos')
      msg(conv, now - 1.hour)

      row = described_class.mark!(account: account, conversation: conv, status: 'visto', user: atendente)
      expect(row).to include(status: 'visto', visto_por: 'Marina')

      msg(conv, now - 5.minutes, content: 'E aí?')
      expect(row_of(conv)).to include(status: 'aberto')

      described_class.mark!(account: account, conversation: conv, status: 'visto', user: atendente)
      expect(described_class.mark!(account: account, conversation: conv, status: 'aberto', user: atendente)).to include(status: 'aberto')
    end

    it 'recusa situação desconhecida' do
      conv = lead('Mel')
      expect { described_class.mark!(account: account, conversation: conv, status: 'apagar', user: atendente) }.to raise_error(ArgumentError)
    end
  end

  describe 'o mapa e os números' do
    it 'conta cada etapa da venda por fila e devolve o resumo do período', :aggregate_failures do
      novo = lead('Novo', stage: 'Novos Contatos')
      msg(novo, now - 1.hour)
      orcado = lead('Orçado', stage: 'Orçamento Enviado')
      msg(orcado, now - 1.day)
      ai(orcado, now - 1.day + 1.minute)
      cliente = lead('Cliente', stage: 'Contrato Assinado')
      msg(cliente, now - 2.days)
      ai(cliente, now - 2.days + 1.minute)

      etapas = payload[:etapas].index_by { |e| e[:key] }
      expect(etapas['novo_contato'][:filas]).to include(sem_atendimento: 1)
      expect(etapas['orcamento'][:sub]).to include(sem_resposta: 1)
      expect(etapas['fechou'][:sub]).to include(so_ia: 1)

      numeros = described_class.new(account: account, since: now - 7.days, until_at: now.end_of_day, preset: 'last7',
                                    modo: 'numeros').payload
      expect(numeros[:resumo]).to include(atendidas: 2, sem_atendimento: 1, so_ia: 2, com_pessoa: 0, pct_atendido: 67)
      expect(numeros[:fecharam]).to include(total: 1, so_ia: 1)
      expect(numeros).not_to have_key(:rows)
    end

    it 'uma fila filtrada devolve as linhas e o total' do
      orcado = lead('Orçado', stage: 'Orçamento Enviado')
      msg(orcado, now - 1.day)
      ai(orcado, now - 1.day + 1.minute)

      result = described_class.list(account: account, now: Time.current).rows(fila: 'follow_up', etapa: 'orcamento')
      expect(result[:total]).to eq(1)
      expect(result[:rows].first).to include(name: 'Orçado', fila: 'follow_up', sub: 'sem_resposta')
    end
  end

  describe 'o acesso limitado (painel simples)' do
    it 'o "Painel completo" só vale com marcação própria e o menu das Conversas de sempre pode ser tirado', :aggregate_failures do
      expect(Cevico::AccessCatalog.explicit?('inicio.indicadores')).to be(true)
      expect(Cevico::AccessCatalog.default_level('inicio.indicadores')).to eq('none')
      expect(Cevico::AccessCatalog.default_level('conversas.classico')).to eq('view')

      settings = CrmSetting.find_or_create_by!(account: account)
      settings.update!(agent_permissions: { 'tree' => { atendente.id.to_s => { 'inicio' => 'view', 'conversas' => 'edit',
                                                                               'conversas.classico' => 'none', 'crm' => 'none' } } })
      access = Cevico::Access.for(account, atendente)
      expect(access.level('inicio')).to eq('view')
      expect(access.level('inicio.indicadores')).to eq('none')
      expect(access.level('conversas')).to eq('edit')
      expect(access.level('conversas.classico')).to eq('none')
      expect(access.level('crm')).to eq('none')
    end
  end
end
