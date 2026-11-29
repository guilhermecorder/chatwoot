require 'rails_helper'

# 📝 11/11/2026 (LIFE): resumo escrito do cliente — ficha por conta, etiqueta do campo e a
# ferramenta `anotar_cliente` do atendente de IA.
RSpec.describe Crm::ClientSummary do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account, name: 'Ivan Coral') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:campos) do
    [{ 'chave' => 'conta', 'rotulo' => 'Conta de luz', 'quando' => 'quanto paga por mês' },
     { 'chave' => 'Consumo Futuro', 'rotulo' => 'Vai aumentar o consumo', 'quando' => 'ar-condicionado, piscina',
       'etiqueta' => 'Consumo vai aumentar' },
     { 'chave' => '', 'rotulo' => 'sem chave' }]
  end

  def configure!(list = campos)
    CrmSetting.find_or_create_by!(account: account).update!(ai_config: { 'ficha_cliente' => { 'campos' => list } })
  end

  it 'conta sem campos = recurso desligado (a clínica não muda)', :aggregate_failures do
    expect(described_class.enabled?(account)).to be(false)
    expect(described_class.for(contact)).to eq(enabled: false, fields: [], filled: 0)
    expect(described_class.lines(contact, fields: [])).to eq([])
    expect(described_class.write!(contact, { 'conta' => 'R$ 300' }, by: 'Fernando')).to eq([])
  end

  it 'limpa os campos da conta: chave e etiqueta normalizadas, linha sem chave fica de fora' do
    configure!
    expect(described_class.fields(account).last['chave']).to eq('nome') # 🪪 27/11: campo fixo
    esperado = [{ 'chave' => 'conta', 'rotulo' => 'Conta de luz', 'quando' => 'quanto paga por mês' },
                { 'chave' => 'consumo_futuro', 'rotulo' => 'Vai aumentar o consumo',
                  'quando' => 'ar-condicionado, piscina', 'etiqueta' => 'consumo-vai-aumentar' }]
    expect(described_class.fields(account)[0..-2]).to eq(esperado)
  end

  it 'grava o que o cliente contou, mostra em linhas e põe a etiqueta do campo', :aggregate_failures do
    configure!
    dados = { 'conta' => ' R$ 300 ', 'consumo_futuro' => '2 ar-condicionados', 'outro' => 'x' }
    changed = described_class.write!(contact, dados, by: 'Fernando (IA)')

    expect(changed).to eq(%w[conta consumo_futuro])
    expect(described_class.lines(contact.reload, fields: described_class.fields(account)))
      .to eq([{ label: 'Conta de luz', value: 'R$ 300' }, { label: 'Vai aumentar o consumo', value: '2 ar-condicionados' }])
    expect(described_class.for(contact)).to include(enabled: true, filled: 2)
    expect(described_class.for(contact)[:fields].first).to include(key: 'conta', value: 'R$ 300', by: 'Fernando (IA)')
    expect(contact.label_list).to eq(['consumo-vai-aumentar'])
    expect(account.labels.pluck(:title)).to include('consumo-vai-aumentar')
  end

  it 'não mexe no resto dos dados do contato; valor igual não conta como mudança; vazio apaga e tira a etiqueta', :aggregate_failures do
    configure!
    Cevico::AttributeMerge.merge!(contact) { |attrs| attrs.merge('sexo' => 'masculino') }
    described_class.write!(contact, { 'conta' => 'R$ 300', 'consumo_futuro' => 'piscina' }, by: 'Fernando')

    expect(described_class.write!(contact, { 'conta' => 'R$ 300' }, by: 'Outra pessoa')).to eq([])
    expect(described_class.write!(contact, { 'consumo_futuro' => '' }, by: 'Fernando')).to eq(['consumo_futuro'])
    contact.reload
    expect(contact.additional_attributes['sexo']).to eq('masculino')
    expect(described_class.lines(contact, fields: described_class.fields(account))).to eq([{ label: 'Conta de luz', value: 'R$ 300' }])
    expect(contact.label_list).to be_empty
  end

  describe 'ferramenta anotar_cliente do atendente' do
    def tools(live: false, agent_key: 'atendente_agendamento')
      Crm::ResponderTools.new(conversation: conversation, agent_key: agent_key, live: live)
    end

    it 'só aparece com a ficha configurada e conta o que já foi anotado', :aggregate_failures do
      expect(tools.definitions.pluck(:name)).not_to include('anotar_cliente')

      configure!
      described_class.write!(contact, { 'conta' => 'R$ 300' }, by: 'Fernando')
      tool = tools.definitions.find { |d| d[:name] == 'anotar_cliente' }
      expect(tool.dig(:input_schema, :properties, :dados, :items, :properties, :campo, :enum)).to eq(%w[conta consumo_futuro nome])
      expect(tool[:description]).to include('consumo_futuro = Vai aumentar o consumo (ar-condicionado, piscina)')
      expect(tool[:description]).to include('Já anotado: Conta de luz: R$ 300.')
      expect(tools(agent_key: 'voice').definitions.pluck(:name)).not_to include('anotar_cliente')
    end

    it 'em sombra não grava nada' do
      configure!
      result = tools.call('anotar_cliente', { 'dados' => [{ 'campo' => 'conta', 'valor' => 'R$ 300' }] })
      expect(result).to include(simulado: true, ok: true)
      expect(described_class.for(contact.reload)[:filled]).to eq(0)
    end

    it 'ao vivo grava a ficha, põe a etiqueta e deixa o rastro na conversa', :aggregate_failures do
      configure!
      result = tools(live: true).call('anotar_cliente', { 'dados' => [{ 'campo' => 'conta', 'valor' => 'R$ 300 por mês' },
                                                                      { 'campo' => 'consumo_futuro', 'valor' => 'quer 2 ar-condicionados' },
                                                                      { 'campo' => 'cpf', 'valor' => '123' }] })

      expect(result).to eq(ok: true, anotado: %w[conta consumo_futuro])
      expect(described_class.lines(contact.reload, fields: described_class.fields(account)).pluck(:value))
        .to eq(['R$ 300 por mês', 'quer 2 ar-condicionados'])
      expect(contact.label_list).to include('consumo-vai-aumentar')
      expect(conversation.messages.where(private: true).last.content).to include('Vai aumentar o consumo: quer 2 ar-condicionados')
    end

    it 'recusa quando nenhum dado é da lista' do
      configure!
      result = tools(live: true).call('anotar_cliente', { 'dados' => [{ 'campo' => 'cpf', 'valor' => '123' }] })
      expect(result[:ok]).to be(false)
    end
  end

  describe '🪪 27/11: nome de verdade (caso do Cássio Rogério, #111)' do
    it 'anotar o nome renomeia o contato e guarda o nome do WhatsApp uma vez só', :aggregate_failures do
      configure!
      contact.update!(name: 'Rogério de Lima')
      expect(described_class.write!(contact, { 'nome' => ' Cássio  Rogério ' }, by: 'Fernando (IA)')).to eq(['nome'])
      contact.reload
      expect(contact.name).to eq('Cássio Rogério')
      expect(contact.additional_attributes['nome_whatsapp']).to eq('Rogério de Lima')

      described_class.write!(contact, { 'nome' => 'Cássio Rogério de Lima' }, by: 'Fernando')
      contact.reload
      expect(contact.name).to eq('Cássio Rogério de Lima')
      expect(contact.additional_attributes['nome_whatsapp']).to eq('Rogério de Lima')
    end

    it 'apagar o nome da ficha não mexe no nome do contato; conta sem ficha não ganha o campo', :aggregate_failures do
      configure!
      described_class.write!(contact, { 'nome' => 'Cássio' }, by: 'Fernando')
      described_class.write!(contact, { 'nome' => '' }, by: 'Fernando')
      expect(contact.reload.name).to eq('Cássio')

      configure!([])
      expect(described_class.fields(account)).to eq([])
    end

    it 'a IA anotar como nome o próprio nome do contato não grava nada' do
      configure!
      t = Crm::ResponderTools.new(conversation: conversation, agent_key: 'atendente_pos', live: true)
      result = t.call('anotar_cliente', { 'dados' => [{ 'campo' => 'nome', 'valor' => 'ivan coral' }] })
      expect(result[:ok]).to be(false)
    end

    it 'a conta que já tinha um campo "nome" não fica com dois' do
      configure!(campos + [{ 'chave' => 'nome', 'rotulo' => 'Nome antigo' }])
      expect(described_class.fields(account).count { |f| f['chave'] == 'nome' }).to eq(1)
    end
  end

  describe '🪪 27/11: CPF conferido na hora de anotar' do
    let(:cpf_valido) { '529.982.247-25' }

    def tools
      Crm::ResponderTools.new(conversation: conversation, agent_key: 'atendente_pos', live: true)
    end

    before { configure!(campos + [{ 'chave' => 'cpf', 'rotulo' => 'CPF do responsável' }]) }

    it 'CPF com dígito errado não entra; a IA recebe o pedido para conferir', :aggregate_failures do
      result = tools.call('anotar_cliente', { 'dados' => [{ 'campo' => 'cpf', 'valor' => '529.982.247-26' }] })
      expect(result[:ok]).to be(false)
      expect(result.to_s).to include('não confere')
      expect(contact.reload.additional_attributes.to_h.dig('ficha_cliente', 'cpf')).to be_nil
    end

    it 'tarefa "CPF recebido" com o CPF errado é recusada; com o CPF certo na mensagem sai', :aggregate_failures do
      create(:message, conversation: conversation, account: account, inbox: inbox, message_type: :incoming,
                       content: '529.982.247-26')
      motivo = { 'motivo' => 'Proposta de fechamento · forma: cartão · CPF recebido' }
      expect(tools.call('abrir_tarefa', motivo)[:ok]).to be(false)

      create(:message, conversation: conversation, account: account, inbox: inbox, message_type: :incoming,
                       content: "errei, é #{cpf_valido}")
      expect(tools.send(:cpf_task_without_cpf?, motivo['motivo'])).to be(false)
    end

    it 'CPF certo entra inteiro na ficha e aparece mascarado na nota e no "já anotado"', :aggregate_failures do
      result = tools.call('anotar_cliente', { 'dados' => [{ 'campo' => 'cpf', 'valor' => "#{cpf_valido} (confirmado)" }] })
      expect(result).to eq(ok: true, anotado: ['cpf'])
      expect(contact.reload.additional_attributes.dig('ficha_cliente', 'cpf', 'valor')).to eq("#{cpf_valido} (confirmado)")
      nota = conversation.messages.where(private: true).last.content
      expect(nota).not_to include('529.982')
      expect(nota).to include('47-25')
      tool = tools.definitions.find { |d| d[:name] == 'anotar_cliente' }
      expect(tool[:description]).not_to include('529.982')
    end
  end
end
