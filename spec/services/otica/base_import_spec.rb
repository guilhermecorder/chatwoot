require 'rails_helper'

# 👓 Importação da base do SavWin: celular normalizado, segmento pela data da
# última compra (e multifocal), contato + etiqueta + card no funil de
# pós-venda, sem duplicar quando roda de novo.
RSpec.describe Otica::BaseImport do
  let(:account) { create(:account) }
  let(:csv) { File.read(Rails.root.join('spec/fixtures/otica/savwin_clientes_amostra.csv')) }
  let(:today) { Date.new(2026, 11, 4) }
  let!(:pipeline) do
    Crm::Pipeline.create!(account_id: account.id, name: 'Pós-venda e relacionamento', position: 1).tap do |p|
      ['Retirou o óculos', 'Base: compra recente', '6 meses (segundo óculos)', 'Multifocal há mais de 18 meses',
       '1 ano ou parcelas acabaram (nova oferta)', '2 a 3 anos (conferir o grau)', '3 a 5 anos (reconquistar)',
       'Mais de 5 anos (reconquistar)', 'Nova oferta em conversa', 'Comprou de novo'].each_with_index do |name, i|
        p.stages.create!(name: name, color: '#1E7A4C', position: i)
      end
    end
  end

  def stage(name)
    pipeline.stages.find_by(name: name)
  end

  def card_of(phone)
    Crm::Contact.find_by(contact_id: account.contacts.find_by(phone_number: phone).id, pipeline_id: pipeline.id)
  end

  describe '.normalize_phone' do
    it 'aceita os formatos do SavWin e devolve E.164; fixo e inválido viram nil', :aggregate_failures do
      expect(described_class.normalize_phone('(11) 99876-1001')).to eq('+5511998761001')
      expect(described_class.normalize_phone('+55 11 99876-1001')).to eq('+5511998761001')
      expect(described_class.normalize_phone('011 99876-1001')).to eq('+5511998761001')
      expect(described_class.normalize_phone('(11) 9876-1005')).to eq('+5511998761005') # celular antigo de 8 dígitos ganha o 9
      expect(described_class.normalize_phone('(11) 3333-4444')).to be_nil
      expect(described_class.normalize_phone('')).to be_nil
      expect(described_class.normalize_phone('123')).to be_nil
    end
  end

  describe '.parse_date / .parse_amount' do
    it 'lê datas e valores no formato brasileiro', :aggregate_failures do
      expect(described_class.parse_date('20/09/2026')).to eq(Date.new(2026, 9, 20))
      expect(described_class.parse_date('2026-09-20 10:30')).to eq(Date.new(2026, 9, 20))
      expect(described_class.parse_date('20/09/26')).to eq(Date.new(2026, 9, 20))
      expect(described_class.parse_date('')).to be_nil
      expect(described_class.parse_amount('R$ 1.550,00')).to eq(1550.0)
      expect(described_class.parse_amount('399,00')).to eq(399.0)
      expect(described_class.parse_amount('1550.5')).to eq(1550.5)
      expect(described_class.parse_amount('')).to be_nil
    end
  end

  it 'em ensaio só conta, sem gravar nada', :aggregate_failures do
    importer = described_class.new(account, csv, dry: true, today: today).call

    expect(importer.result[:segmentos]).to include('s0' => 6, 's2' => 5, 's1' => 6, 's3' => 5, 's5' => 1, 's6' => 2, 's7' => 1, 'fora' => 1,
                                                   's4' => 6)
    expect(importer.report[:clientes]).to eq(27)
    expect(importer.report[:sem_celular]).to eq(2)
    expect(importer.report[:repetidas]).to eq(1)
    expect(importer.report[:sem_data]).to eq(1)
    expect(account.contacts.count).to eq(0)
    expect(Crm::Contact.where(pipeline_id: pipeline.id).count).to eq(0)
  end

  it 'cria contatos, etiquetas e cards por segmento', :aggregate_failures do
    importer = described_class.new(account, csv, today: today).call

    expect(importer.report[:contatos_criados]).to eq(27)
    expect(importer.report[:cards_criados]).to eq(26)
    expect(Crm::Contact.where(pipeline_id: pipeline.id).count).to eq(26)
    expect(Label.where(account_id: account.id).pluck(:title)).to include('base_s1', 'base_s3', 'base_s4', 'base_fora')
    expect(CustomAttributeDefinition.where(account_id: account.id, attribute_model: 'contact_attribute').pluck(:attribute_key))
      .to include('ultima_compra', 'tipo_lente', 'segmento_base')

    ana = account.contacts.find_by(phone_number: '+5511998761001')
    expect(ana.name).to eq('Ana Beatriz Souza')
    expect(ana.custom_attributes).to include('ultima_compra' => '2026-09-20', 'valor_ultima_compra' => 399.0, 'segmento_base' => 's0',
                                             'vendedora' => 'Valdira', 'nascimento' => '1978-03-12', 'origem_base' => 'savwin')
    expect(card_of('+5511998761001').stage).to eq(stage('Base: compra recente'))

    bruno = account.contacts.find_by(phone_number: '+5511998761002')
    expect(bruno.label_list).to contain_exactly('base_s0', 'base_s4') # aniversário em 05/11

    expect(card_of('+5511998761006').stage).to eq(stage('6 meses (segundo óculos)'))      # Fernanda, 6 meses
    expect(card_of('+5511998761011').stage).to eq(stage('1 ano ou parcelas acabaram (nova oferta)')) # Karen, 12 meses
    expect(card_of('+5511998761017').stage).to eq(stage('Multifocal há mais de 18 meses')) # Quitéria, multifocal há 18 meses
    expect(card_of('+5511998761021').stage).to eq(stage('1 ano ou parcelas acabaram (nova oferta)')) # Úrsula, multifocal há 14 meses
    expect(card_of('+5511998761020').stage).to eq(stage('Multifocal há mais de 18 meses')) # Tiago, Varilux há 34 meses
    expect(card_of('+5511998761020').stage_moved_at.to_date).to eq(Date.new(2024, 1, 1))

    wagner = account.contacts.find_by(phone_number: '+5511998761023')
    expect(wagner.label_list).to contain_exactly('base_s6', 'perfil_45_mais') # 30/11: quem comprou há mais de 3 anos também ganha card
    expect(card_of('+5511998761023').stage).to eq(stage('3 a 5 anos (reconquistar)'))

    beatriz = account.contacts.find_by(phone_number: '+5511998761026')
    expect(beatriz.custom_attributes['ultima_compra']).to eq('2026-08-22') # fica a venda mais recente
    expect(account.contacts.find_by(phone_number: '+5511998761005').name).to eq('Eliane Prado')
  end

  it 'rodar de novo não duplica e respeita card em coluna viva', :aggregate_failures do
    described_class.new(account, csv, today: today).call
    card_of('+5511998761006').update!(stage_id: stage('Nova oferta em conversa').id)

    importer = described_class.new(account, csv, today: today).call

    expect(account.contacts.count).to eq(27)
    expect(Crm::Contact.where(pipeline_id: pipeline.id).count).to eq(26)
    expect(importer.report[:contatos_criados]).to eq(0)
    expect(importer.report[:cards_criados]).to eq(0)
    expect(importer.report[:cards_mantidos]).to eq(1)
    expect(card_of('+5511998761006').stage).to eq(stage('Nova oferta em conversa'))
  end

  it 'move o card quando o cliente muda de segmento numa exportação nova' do
    described_class.new(account, csv, today: today).call
    importer = described_class.new(account, csv, today: Date.new(2027, 6, 1)).call # 7 meses depois

    expect(importer.report[:cards_movidos]).to be_positive
    expect(card_of('+5511998761001').stage).to eq(stage('6 meses (segundo óculos)')) # Ana: 20/09/2026 → 8 meses
    expect(account.contacts.find_by(phone_number: '+5511998761001').label_list).to contain_exactly('base_s2', 'perfil_45_mais')
  end

  it 'avisa quando falta a coluna do celular' do
    importer = described_class.new(account, "Nome;Data\nAna;20/09/2026\n", today: today).call

    expect(importer.result[:problemas].first).to include('telefone/celular')
    expect(account.contacts.count).to eq(0)
  end

  it 'avisa quando o funil de pós-venda não existe' do
    pipeline.destroy!
    importer = described_class.new(account, csv, today: today).call

    expect(importer.report[:sem_funil]).to eq(26)
    expect(importer.report_lines.join).to include('cevico:otica:preparar')
  end

  # 👓 30/11: a relação de clientes completa — uma linha por PESSOA, com código
  describe 'relação de clientes com código (uma linha por pessoa)' do
    let(:relacao) do
      <<~CSV
        Codigo;Nome;Celular;Nascimento;Sexo;Bairro;Cidade;UF;CEP;Data Cadastro;Cadastrado por;Ultima Compra;Valor;Qtd Compras;Total Gasto;CPF
        1;CONSUMIDOR;;;MASCULINO;;;;;03/08/2012;;20/09/2021;50.00;4;5865.83
        10;MARIA DA SILVA;11998760001;10/05/1970;FEMININO;JARDIM PERI;SAO PAULO;SP;02651000;01/02/2020;VAL;15/03/2025;900.00;3;2100.00;123.456.789-09
        11;PEDRO DA SILVA;11998760001;02/02/2014;MASCULINO;JARDIM PERI;SAO PAULO;SP;02651000;10/08/2026;VAL;10/08/2026;400.00;1;400.00
        12;JOSE ANTIGO;11998760002;01/01/1950;MASCULINO;LIMAO;SAO PAULO;SP;;05/05/2019;ROSE;05/05/2019;250.00;1;250.00;111.111.111-11
        13;ANA DOIS ANOS;11998760003;01/01/1990;FEMININO;;SAO PAULO;SP;;01/06/2024;VAL;01/06/2024;300.00;1;300.00
        14;CARLOS QUATRO;11998760004;;MASCULINO;IMIRIM;SAO PAULO;SP;;01/06/2022;ROSE;01/06/2022;300.00;1;300.00
        15;RITA SEM CELULAR;1139990000;03/03/1960;FEMININO;IMIRIM;SAO PAULO;SP;;01/06/2023;ROSE;01/06/2023;700.00;1;700.00
        16;NOVO SEM COMPRA;11998760006;;FEMININO;;;;;01/11/2026;;;0.00;0;0.00
      CSV
    end

    it 'cria um contato por celular, card para todos com compra e uma ficha por pessoa', :aggregate_failures do
      importer = described_class.new(account, relacao, today: today).call

      expect(importer.report).to include(pessoas: 7, clientes: 5, familias: 1, genericos: 1, sem_celular: 1, pessoas_criadas: 7)
      expect(importer.result[:segmentos]).to include('s0' => 1, 's5' => 1, 's6' => 1, 's7' => 1, 'fora' => 1)
      expect(account.contacts.count).to eq(5)
      expect(Crm::Contact.where(pipeline_id: pipeline.id).count).to eq(4)

      # a família: o titular é a adulta, a coluna é a da compra mais recente da casa (a do filho)
      maria = account.contacts.find_by(phone_number: '+5511998760001')
      expect(maria.name).to eq('Maria da Silva')
      expect(maria.custom_attributes).to include('ultima_compra' => '2026-08-10', 'valor_ultima_compra' => 400.0, 'qtd_compras' => 4,
                                                 'total_gasto' => 2500.0, 'sexo' => 'Feminino', 'bairro' => 'JARDIM PERI',
                                                 'codigo_savwin' => '10', 'segmento_base' => 's0')
      expect(maria.custom_attributes['mesmo_celular']).to include('Pedro da Silva', '12 anos')
      expect(maria.label_list).to contain_exactly('base_s0', 'cliente_recorrente', 'cliente_alto_valor', 'cliente_familia', 'perfil_45_mais')
      expect(card_of('+5511998760001').stage).to eq(stage('Base: compra recente'))

      expect(card_of('+5511998760002').stage).to eq(stage('Mais de 5 anos (reconquistar)'))
      expect(card_of('+5511998760003').stage).to eq(stage('2 a 3 anos (conferir o grau)'))
      expect(card_of('+5511998760004').stage).to eq(stage('3 a 5 anos (reconquistar)'))
      expect(card_of('+5511998760006')).to be_nil # cadastro sem compra: sem card

      fichas = Otica::Customer.where(account_id: account.id)
      expect(fichas.count).to eq(7)
      expect(fichas.find_by(code: '11')).to have_attributes(contact_id: maria.id, holder: false, sex: 'm', purchases_count: 1)
      expect(fichas.find_by(code: '15')).to have_attributes(contact_id: nil, phone: nil, phone_status: 'fixo', neighborhood: 'IMIRIM')
      expect(fichas.find_by(code: '1')).to be_nil
      # CPF: só os dígitos; o que não fecha a conta dos dígitos de conferência fica vazio
      expect(fichas.find_by(code: '10').document).to eq('12345678909')
      expect(fichas.where(code: %w[11 12]).pluck(:document)).to all(eq(''))
    end

    it 'rodar de novo não duplica fichas, contatos nem cards', :aggregate_failures do
      described_class.new(account, relacao, today: today).call
      importer = described_class.new(account, relacao, today: today).call

      expect(importer.report.values_at(:contatos_criados, :cards_criados, :pessoas_criadas, :pessoas_atualizadas)).to all(eq(0))
      expect(importer.report[:pessoas_iguais]).to eq(7)
      expect(Otica::Customer.where(account_id: account.id).count).to eq(7)
      expect(account.contacts.count).to eq(5)
    end
  end
end
