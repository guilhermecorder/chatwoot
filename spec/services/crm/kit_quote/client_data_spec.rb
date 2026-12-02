require 'rails_helper'

# 02/12 (edson barbosa): a ficha dizia "296,6 kWh (média da conta)" e a leitura pegava só o 6
RSpec.describe Crm::KitQuote::ClientData do
  def data_for(fields)
    attrs = { Crm::ClientSummary::ATTR_KEY => fields.transform_values { |v| { 'valor' => v } } }
    described_class.new(instance_double(Contact, additional_attributes: attrs)).call
  end

  it 'lê o consumo com vírgula, a conta e a cidade com hífen no nome' do
    data = data_for('conta' => 'R$ 365,95 (foto da conta)', 'consumo_medio' => '296,6 kWh (média da conta)',
                    'cidade' => 'Mogi-Guaçu, Jardim Ypê III')
    expect(data).to include('hoje' => 365.95, 'kwh' => 297, 'cidade' => 'Mogi-Guaçu')
  end

  it 'lê milhar com ponto e cidade com " - UF"' do
    data = data_for('conta' => 'R$ 1.250 por mês, 1.020 kWh', 'cidade' => 'Piracicaba - SP')
    expect(data).to include('hoje' => 1250.0, 'kwh' => 1020, 'cidade' => 'Piracicaba')
  end
end
