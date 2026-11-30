require 'rails_helper'

# 💙 item 438: satisfação do pós-operatório no período, pela DATA da resposta
# (nps.at), com o período anterior de mesmo tamanho e o geral.
RSpec.describe Crm::SatisfactionService do
  let(:account) { create(:account) }
  let(:tz) { ActiveSupport::TimeZone['America/Sao_Paulo'] }
  let(:from) { tz.parse('2026-11-01 00:00:00') }
  let(:to) { tz.parse('2026-11-30').end_of_day }

  def answered(nps, labels: [], on: account)
    contact = create(:contact, account: on, additional_attributes: nps ? { 'nps' => nps } : {})
    contact.update_labels(labels) if labels.any?
    contact
  end

  def call(range_from = from, range_to = to)
    described_class.new(account, from: range_from, to: range_to).call
  end

  it 'conta pela data da resposta, faixa pela nota (senão pela faixa, senão pela etiqueta), com anterior e geral', :aggregate_failures do
    answered({ 'score' => 10, 'at' => '2026-11-10T12:00:00Z' })                                           # Agente de NPS: só nota
    answered({ 'score' => 8, 'band' => '7-8', 'source' => 'pesquisa', 'at' => '2026-11-20T10:00:00-03:00' }) # pesquisa
    answered({ 'score' => 0, 'at' => '2026-11-05T09:00:00-03:00' })                                         # nota 0 entra em 1-2
    answered({ 'band' => '5-6', 'at' => '2026-11-15T09:00:00-03:00' })                                      # só a faixa
    answered({ 'score' => 9, 'at' => '2026-11-01T00:00:00-03:00' })                                         # no primeiro instante
    answered({ 'score' => 9, 'at' => '2026-10-15T09:00:00-03:00' })                                         # período anterior
    answered(nil, labels: ['nps-3-4'])                                                                     # antigo: só etiqueta
    answered({ 'score' => 7, 'at' => 'ontem' })                                                            # data ilegível
    answered({ 'at' => '2026-11-12T09:00:00-03:00' })                                                      # sem nota nem faixa
    answered({ 'score' => 10, 'at' => '2026-11-10T12:00:00Z' }, on: create(:account))                     # outra conta

    result = call

    expect(result[:periodo]).to eq(de: from.iso8601, ate: to.iso8601)
    expect(result[:total]).to eq(5)
    expect(result[:media]).to eq(6.6) # (10 + 8 + 0 + 6 + 9) / 5; só a faixa 5-6 vale 6
    expect(result[:faixas]).to eq([
                                    { key: '9-10', label: 'Muito satisfeito', total: 2, pct: 40 },
                                    { key: '7-8', label: 'Satisfeito', total: 1, pct: 20 },
                                    { key: '5-6', label: 'Neutro', total: 1, pct: 20 },
                                    { key: '3-4', label: 'Insatisfeito', total: 0, pct: 0 },
                                    { key: '1-2', label: 'Muito insatisfeito', total: 1, pct: 20 }
                                  ])
    expect(result[:satisfacao_pct]).to eq(60)
    # o anterior termina onde este começa: a resposta do dia 01/11 00:00 não conta duas vezes
    expect(result[:anterior]).to eq(total: 1, satisfacao_pct: 100)
    # geral: as 5 do período + a anterior + a só com etiqueta (3-4) + a de data ilegível (7 = satisfeito)
    expect(result[:geral]).to eq(total: 8, satisfacao_pct: 63)
  end

  it 'período sem respostas: zeros, média e porcentagem vazias', :aggregate_failures do
    answered({ 'score' => 10, 'at' => '2026-09-10T12:00:00Z' })

    result = call
    expect(result).to include(total: 0, media: nil, satisfacao_pct: nil, anterior: { total: 0, satisfacao_pct: nil })
    vazias = [['9-10', 0, 0], ['7-8', 0, 0], ['5-6', 0, 0], ['3-4', 0, 0], ['1-2', 0, 0]]
    expect(result[:faixas].map { |f| [f[:key], f[:total], f[:pct]] }).to eq(vazias)
    expect(result[:geral]).to eq(total: 1, satisfacao_pct: 100)
  end

  it 'nota em texto estranho não quebra a consulta: vale a faixa gravada', :aggregate_failures do
    answered({ 'score' => 'dez', 'band' => '9-10', 'at' => '2026-11-10T12:00:00Z' })
    answered({ 'score' => 'dez', 'at' => '2026-11-11T12:00:00Z' }, labels: ['nps-1-2'])

    result = call
    expect(result[:total]).to eq(2)
    expect(result[:faixas].map { |f| f[:total] }).to eq([1, 0, 0, 0, 1])
    expect(result[:media]).to eq(6.0) # 10 (faixa 9-10) e 2 (etiqueta 1-2)
  end
end
