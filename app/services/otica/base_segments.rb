# 👓 OS SEGMENTOS DA BASE (30/11/2026): a régua única do tempo desde a última
# compra. É ela que decide a coluna do card no funil "Pós-venda e
# relacionamento" (Otica::BaseImport e Otica::BaseRefresh) e as faixas da tela
# de Clientes (Otica::CustomerBase).
#
#   s0  menos de 6 meses        → "Base: compra recente" (só a Jornada fala)
#   s2  6 a 12 meses            → "6 meses (segundo óculos)"
#   s1  1 a 2 anos              → "1 ano ou parcelas acabaram (nova oferta)"
#   s3  multifocal, 18 a 36 m   → "Multifocal há mais de 18 meses" (só quando o
#                                 arquivo traz o tipo de lente; vale sobre s1/s5)
#   s5  2 a 3 anos              → "2 a 3 anos (conferir o grau)"
#   s6  3 a 5 anos              → "3 a 5 anos (reconquistar)"
#   s7  mais de 5 anos          → "Mais de 5 anos (reconquistar)"
#   fora sem data de compra     → sem card
module Otica::BaseSegments
  module_function

  # a ordem é a da vida do cliente (e a das colunas no funil)
  LIST = [
    { key: 's0', from: 0, to: 6, stage: 'Base: compra recente', label: 'Compra recente', range: 'até 6 meses', color: '#94A3B8' },
    { key: 's2', from: 6, to: 12, stage: '6 meses', label: 'Segundo óculos', range: '6 a 12 meses', color: '#D97706' },
    { key: 's1', from: 12, to: 24, stage: '1 ano', label: 'Renovar', range: '1 a 2 anos', color: '#D4A017' },
    { key: 's5', from: 24, to: 36, stage: '2 a 3 anos', label: 'Conferir o grau', range: '2 a 3 anos', color: '#0891B2' },
    { key: 's6', from: 36, to: 60, stage: '3 a 5 anos', label: 'Reconquistar', range: '3 a 5 anos', color: '#6366F1' },
    { key: 's7', from: 60, to: nil, stage: 'Mais de 5 anos', label: 'Reconquistar (antigos)', range: 'mais de 5 anos', color: '#64748B' }
  ].freeze
  MULTIFOCAL_KEY = 's3'.freeze
  MULTIFOCAL_STAGE = 'Multifocal'.freeze
  MULTIFOCAL = /multifocal|progressiv|bifocal|varilux|hb custom|multi co/i
  STAGES = LIST.to_h { |s| [s[:key], s[:stage]] }.merge(MULTIFOCAL_KEY => MULTIFOCAL_STAGE).freeze
  KEYS = (LIST.pluck(:key) + [MULTIFOCAL_KEY]).freeze
  # as colunas da base: o card que está numa delas pode ser levado para outra quando o tempo passa
  BASE_STAGE = Regexp.union(STAGES.values.map { |name| /#{Regexp.escape(name)}/i })

  def months_between(from, to)
    months = ((to.year - from.year) * 12) + to.month - from.month
    months -= 1 if to.day < from.day
    months
  end

  # a faixa só pelo tempo (é a que a análise usa)
  def recency_key(last_purchase, today)
    return 'fora' if last_purchase.nil?

    months = [months_between(last_purchase, today), 0].max
    LIST.find { |s| months >= s[:from] && (s[:to].nil? || months < s[:to]) }[:key]
  end

  # a coluna do card: a faixa do tempo, com o multifocal de 18 a 36 meses à parte
  def segment_key(last_purchase, today, lens: nil)
    key = recency_key(last_purchase, today)
    return key if key == 'fora'

    months = months_between(last_purchase, today)
    return MULTIFOCAL_KEY if months.between?(18, 35) && lens.to_s.match?(MULTIFOCAL)

    key
  end

  def age(birthdate, today)
    return nil if birthdate.nil? || birthdate.year < 1910 || birthdate > today

    years = today.year - birthdate.year
    years -= 1 if ([today.month, today.day] <=> [birthdate.month, birthdate.day]).negative?
    years
  end
end
