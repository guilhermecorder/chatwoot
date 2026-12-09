require 'rails_helper'

# 👓 03/11: a Reativação lê o arquivo do RAMO da empresa — a ótica reativa a
# base do SavWin (config/otica/reativacao_base.yml), a clínica segue com o
# original de fim de ano.
RSpec.describe Cevico::ReactivationMessages do
  let(:account) { create(:account) }

  it 'usa o arquivo da ótica quando o ramo é ótica, apontando o funil de pós-venda', :aggregate_failures do
    Cevico::Company.save!(account, 'segment' => 'otica', 'name' => 'Sua Ótica')
    pipeline = Crm::Pipeline.create!(account_id: account.id, name: 'Pós-venda e relacionamento', position: 1)
    stage = pipeline.stages.create!(name: 'Multifocal há mais de 18 meses', color: '#7C3AED', position: 0)
    antigos = ['1 ano ou parcelas acabaram (nova oferta)', 'Mais de 5 anos (reconquistar)'].each_with_index.map do |name, i|
      pipeline.stages.create!(name: name, color: '#64748B', position: i + 1)
    end
    antigos.each { |s| Crm::Contact.create!(contact: create(:contact, account: account), pipeline: pipeline, stage: s) }
    Crm::Pipeline.create!(account_id: account.id, name: 'Aquisição', position: 0)
    create(:contact, account: account).update!(label_list: ['lote1_ticket_alto']) # 09/12: o lote 1 é por etiqueta

    payload = described_class.payload(account)

    expect(payload[:campanha]['titulo']).to eq('Reativação da base (SavWin)')
    expect(payload[:frentes].map { |f| f['key'] }).to eq(['padrao'])
    expect(payload[:publicos].map { |p| p[:key] }).to eq(%w[lote1 dezembro multifocal segundo renovar grau reconquistar antigos])
    expect(payload[:publicos].third[:funil]).to include(stage_id: stage.id)
    # 30/11: o público de dezembro vale para várias colunas e soma as pessoas delas
    expect(payload[:publicos].second[:funil]).to include(stage_name: '2 colunas do funil', cards: 2)
    # 09/12: o lote 1 conta quem tem a etiqueta
    expect(payload[:publicos].first[:funil]).to include(stage_name: 'etiqueta lote1_ticket_alto', cards: 1)
    expect(payload[:totais][:mensagens]).to eq(16)
    expect(described_class.find_message('otica_base_como_estao_os_oculos', account)['texto']).to include('revisitando aqui os nossos clientes')
    expect(described_class.find_message('otica_base_renovar_a', account)).to be_present
    expect(described_class.find_message('otica_base_renovar_a')).to be_nil
  end

  it 'segue com o arquivo da clínica para quem não é ótica' do
    payload = described_class.payload(account)

    expect(payload[:campanha]['titulo']).to eq('Reativação de fim de ano')
    expect(payload[:publicos].map { |p| p[:key] }).to include('nao_fechou')
  end
end
