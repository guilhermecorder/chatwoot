require 'rails_helper'

# 👓 30/11: a base envelhece sozinha — o card numa coluna da base vai para a
# coluna do tempo de hoje; quem está em coluna viva não é mexido.
RSpec.describe Otica::BaseRefresh do
  let(:account) { create(:account) }
  let!(:pipeline) do
    Crm::Pipeline.create!(account_id: account.id, name: 'Pós-venda e relacionamento', position: 1).tap do |p|
      ['Base: compra recente', '6 meses (segundo óculos)', '1 ano ou parcelas acabaram (nova oferta)', '2 a 3 anos (conferir o grau)',
       'Nova oferta em conversa'].each_with_index { |name, i| p.stages.create!(name: name, color: '#1E7A4C', position: i) }
    end
  end

  def stage(name)
    pipeline.stages.find_by(name: name)
  end

  def card_for(phone, last_purchase, stage_name)
    contact = create(:contact, account: account, phone_number: phone, custom_attributes: { 'ultima_compra' => last_purchase })
    contact.update_labels(%w[base_s0 cliente_recorrente])
    Crm::Contact.create!(contact_id: contact.id, pipeline_id: pipeline.id, stage_id: stage(stage_name).id)
  end

  it 'leva o card para a coluna do tempo de hoje e troca a etiqueta', :aggregate_failures do
    old = card_for('+5511998760001', '2026-01-10', 'Base: compra recente')     # 10 meses → 6 meses
    same = card_for('+5511998760002', '2026-10-01', 'Base: compra recente')    # 1 mês → fica
    live = card_for('+5511998760003', '2024-01-10', 'Nova oferta em conversa') # em conversa → fica

    moved = described_class.new(account, today: Date.new(2026, 11, 30)).run!

    expect(moved).to eq(1)
    expect(old.reload.stage).to eq(stage('6 meses (segundo óculos)'))
    expect(old.stage_moved_at.to_date).to eq(Date.new(2026, 1, 10))
    expect(old.contact.reload.label_list).to contain_exactly('base_s2', 'cliente_recorrente')
    expect(old.contact.custom_attributes['segmento_base']).to eq('s2')
    expect(same.reload.stage).to eq(stage('Base: compra recente'))
    expect(live.reload.stage).to eq(stage('Nova oferta em conversa'))
  end
end
