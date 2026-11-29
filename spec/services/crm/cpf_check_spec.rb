require 'rails_helper'

# 🪪 27/11/2026 (LIFE): a IA confere o CPF antes de anotar (o Cássio, #111, mandou um com número errado).
RSpec.describe Crm::CpfCheck do
  it 'aceita CPF válido com ou sem pontos, mais de um separado por " / " e CNPJ de 14 números', :aggregate_failures do
    expect(described_class.problem('529.982.247-25')).to be_nil
    expect(described_class.problem('52998224725 (confirmado)')).to be_nil
    expect(described_class.problem('529.982.247-25 / 11.222.333/0001-81')).to be_nil
  end

  it 'recusa dígito errado, número curto, repetido ou texto sem número', :aggregate_failures do
    expect(described_class.problem('529.982.247-26')).to include('não confere')
    expect(described_class.problem('123')).to include('não confere')
    expect(described_class.problem('111.111.111-11')).to include('não confere')
    expect(described_class.problem('vai mandar depois')).to include('Não veio número')
  end

  it 'mascara o número e deixa só os 4 últimos' do
    expect(described_class.mask('529.982.247-25 (confirmado)')).to eq('***.***.*47-25 (confirmado)')
  end
end
