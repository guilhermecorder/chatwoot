require 'rails_helper'

# 👥 30/11: a análise da base de clientes — totais, faixas, recortes e a lista filtrada.
RSpec.describe Otica::CustomerBase do
  let(:account) { create(:account) }
  let(:today) { Date.new(2026, 11, 30) }

  def customer(code, attrs = {})
    Otica::Customer.create!({ account_id: account.id, code: code.to_s, name: "Cliente #{code}", phone: "+55119987600#{code}",
                              sex: 'f', neighborhood: 'JARDIM PERI', purchases_count: 1, total_spent: 400, last_purchase_value: 400,
                              registered_on: Date.new(2024, 1, 1), last_purchase_on: Date.new(2025, 6, 1) }.merge(attrs))
  end

  before do
    customer(10, document: '12345678909', birthdate: Date.new(1965, 12, 5), purchases_count: 3, total_spent: 2400, last_purchase_value: 900,
                 registered_on: Date.new(2022, 6, 1), last_purchase_on: Date.new(2025, 6, 1))
    customer(11, birthdate: Date.new(2014, 2, 2), sex: 'm', last_purchase_on: Date.new(2026, 8, 10))
    customer(12, phone: nil, phone_status: 'fixo', neighborhood: 'LIMAO', last_purchase_on: Date.new(2019, 5, 5))
    customer(13, last_purchase_on: nil, purchases_count: 0, total_spent: 0, last_purchase_value: nil)
  end

  it 'resume a base', :aggregate_failures do
    summary = described_class.new(account, today: today).summary

    expect(summary[:empty]).to be(false)
    expect(summary[:totals]).to include(people: 4, with_phone: 3, repeat_people: 1, revenue: 3200.0, active_12m: 1)
    expect(summary[:totals][:no_phone]).to eq('fixo' => 1)
    expect(summary[:recency].to_h { |r| [r[:key], r[:people]] }).to include('s0' => 1, 's1' => 1, 's7' => 1, 'fora' => 1)
    expect(summary[:ages].find { |a| a[:key] == '60-69' }[:people]).to eq(1)
    expect(summary[:birthdays][:this_month]).to eq(0)
    expect(summary[:opportunities].find { |o| o[:key] == 'renovar_45' }[:people]).to eq(1)
    expect(summary[:quality]).to include(no_lens: true, no_purchase: 1, with_document: 1, repeated_documents: 0)
  end

  it 'filtra e pagina a lista', :aggregate_failures do
    base = described_class.new(account, today: today)

    expect(base.people({ segment: 's1,s7' })[:total]).to eq(2)
    expect(base.people({ segment: 's1,s7', phone: 'sim' })[:people].pluck(:name)).to eq(['Cliente 10'])
    expect(base.people({ purchases: '2+' })[:total]).to eq(1)
    expect(base.people({ q: 'cliente 11' })[:people].first).to include(age: 12, segment: 's0')
    expect(base.people({ sort: 'total' })[:people].first[:name]).to eq('Cliente 10')
    # CPF: acha pelo número inteiro, devolve mascarado
    expect(base.people({ q: '123.456.789-09' })[:people].pluck(:name, :document)).to eq([['Cliente 10', '***.456.789-**']])
    expect(base.people({ q: 'cliente 11' })[:people].first[:document]).to be_nil
  end

  it 'conta vazia devolve empty' do
    expect(described_class.new(create(:account), today: today).summary[:empty]).to be(true)
  end
end
