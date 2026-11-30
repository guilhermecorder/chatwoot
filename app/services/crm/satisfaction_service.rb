# 💙 SATISFAÇÃO DO PÓS-OPERATÓRIO NO PERÍODO (item 438, Meu Painel 3).
# As respostas da pesquisa de satisfação (Crm::NpsSurvey) e as notas lidas pelo
# Agente de NPS (CrmAutomationFireJob#nps_score) ficam no contato:
#   additional_attributes['nps'] = { score, band?, at, source?, comment? }
# + a etiqueta da faixa (nps-9-10 … nps-1-2). Os totais antigos eram "desde
# sempre" (pelas etiquetas); aqui a conta é por DATA DA RESPOSTA (nps.at).
#
# Faixa de cada contato: pela nota quando existe (0 entra em 1-2), senão pela
# faixa gravada (band), senão pela etiqueta (registros antigos só com etiqueta).
# Quem não tem data legível entra só no "geral". Uma consulta SQL por conjunto
# (período, período anterior, geral), sem carregar contatos.
#
#   Crm::SatisfactionService.new(account, from:, to:).call
class Crm::SatisfactionService
  # faixas na ordem da tela (da mais satisfeita para a menos)
  FAIXAS = [
    { key: '9-10', label: 'Muito satisfeito' },
    { key: '7-8', label: 'Satisfeito' },
    { key: '5-6', label: 'Neutro' },
    { key: '3-4', label: 'Insatisfeito' },
    { key: '1-2', label: 'Muito insatisfeito' }
  ].freeze
  # faixas que contam como "satisfeito" na porcentagem
  SATISFIED = %w[9-10 7-8].freeze
  # nota que representa a faixa quando só a faixa foi gravada (a mesma da pesquisa)
  BAND_SCORE = { '9-10' => 10, '7-8' => 8, '5-6' => 6, '3-4' => 4, '1-2' => 2 }.freeze

  SCORE_TXT = "(contacts.additional_attributes -> 'nps' ->> 'score')".freeze
  BAND_TXT = "(contacts.additional_attributes -> 'nps' ->> 'band')".freeze
  AT_TXT = "(contacts.additional_attributes -> 'nps' ->> 'at')".freeze
  # nota numérica de 0 a 10 (texto estranho vira NULL, sem quebrar a consulta; sem "?" no padrão
  # porque o ActiveRecord lê "?" como lugar de valor)
  SCORE_SQL = "(CASE WHEN #{SCORE_TXT} ~ '^[0-9]{1,2}([.][0-9]+){0,1}$' THEN #{SCORE_TXT}::numeric END)".freeze
  # data da resposta (só ISO 8601: "2026-11-30T10:00:00-03:00")
  AT_SQL = "(CASE WHEN #{AT_TXT} ~ '^[0-9]{4}-[01][0-9]-[0-3][0-9]T[0-2][0-9]:[0-5][0-9]' THEN #{AT_TXT}::timestamptz END)".freeze

  def initialize(account, from:, to:)
    @account = account
    @from = from
    @to = to
  end

  def call
    current = aggregate(period_scope(@from, @to))
    length = @to - @from
    previous = aggregate(period_scope(@from - length, @from, open_end: true), slim: true)
    overall = aggregate(answered_scope, slim: true)
    {
      periodo: { de: @from.iso8601, ate: @to.iso8601 },
      total: current[:total], media: current[:media], faixas: current[:faixas], satisfacao_pct: current[:satisfacao_pct],
      anterior: previous, geral: overall
    }
  end

  private

  # contatos com alguma resposta: o hash 'nps' OU uma etiqueta de faixa (registro antigo)
  def answered_scope
    @account.contacts.where("(contacts.additional_attributes -> 'nps') IS NOT NULL OR contacts.id IN (#{tagged_ids_sql})")
  end

  # o período anterior termina onde este começa (sem contar o mesmo instante duas vezes)
  def period_scope(from, to, open_end: false)
    @account.contacts.where("(contacts.additional_attributes -> 'nps') IS NOT NULL")
            .where("#{AT_SQL} >= ? AND #{AT_SQL} #{open_end ? '<' : '<='} ?", from, to)
  end

  def aggregate(scope, slim: false) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    columns = [Arel.sql('COUNT(*)'), Arel.sql("AVG(COALESCE(#{SCORE_SQL}, #{band_score_sql}))")]
    columns += FAIXAS.map { |f| Arel.sql("COUNT(*) FILTER (WHERE #{band_sql} = #{ActiveRecord::Base.connection.quote(f[:key])})") }
    total, average, *per_band = scope.where("#{band_sql} IS NOT NULL").pick(*columns)
    total = total.to_i
    counts = FAIXAS.pluck(:key).zip(per_band.map(&:to_i)).to_h
    pct = total.positive? ? (SATISFIED.sum { |k| counts[k] } * 100.0 / total).round : nil
    return { total: total, satisfacao_pct: pct } if slim

    { total: total, media: total.positive? && average ? average.to_f.round(1) : nil, satisfacao_pct: pct,
      faixas: FAIXAS.map { |f| band_row(f, counts[f[:key]], total) } }
  end

  def band_row(faixa, count, total)
    { key: faixa[:key], label: faixa[:label], total: count, pct: total.positive? ? (count * 100.0 / total).round : 0 }
  end

  # faixa do contato: nota > faixa gravada > etiqueta
  def band_sql
    @band_sql ||= <<~SQL.squish
      (CASE
        WHEN #{SCORE_SQL} >= 9 THEN '9-10'
        WHEN #{SCORE_SQL} >= 7 THEN '7-8'
        WHEN #{SCORE_SQL} >= 5 THEN '5-6'
        WHEN #{SCORE_SQL} >= 3 THEN '3-4'
        WHEN #{SCORE_SQL} IS NOT NULL THEN '1-2'
        WHEN #{BAND_TXT} IN (#{quoted_list(BAND_SCORE.keys)}) THEN #{BAND_TXT}
        ELSE (#{tag_band_sql})
      END)
    SQL
  end

  def band_score_sql
    "(CASE #{BAND_SCORE.map { |band, score| "WHEN #{band_sql} = '#{band}' THEN #{score}" }.join(' ')} END)"
  end

  # a etiqueta de faixa mais recente do contato ("nps-7-8" → "7-8")
  def tag_band_sql
    <<~SQL.squish
      SELECT substring(tags.name from 5) FROM taggings INNER JOIN tags ON tags.id = taggings.tag_id
      WHERE taggings.taggable_type = 'Contact' AND taggings.taggable_id = contacts.id AND taggings.context = 'labels'
        AND tags.name IN (#{quoted_list(Crm::NpsService::NPS_LABELS)})
      ORDER BY taggings.id DESC LIMIT 1
    SQL
  end

  def tagged_ids_sql
    <<~SQL.squish
      SELECT taggings.taggable_id FROM taggings INNER JOIN tags ON tags.id = taggings.tag_id
      WHERE taggings.taggable_type = 'Contact' AND taggings.context = 'labels' AND tags.name IN (#{quoted_list(Crm::NpsService::NPS_LABELS)})
    SQL
  end

  def quoted_list(values)
    values.map { |v| ActiveRecord::Base.connection.quote(v) }.join(', ')
  end
end
