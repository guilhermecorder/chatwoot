# 👥 ANÁLISE DA BASE DE CLIENTES DA LOJA (30/11/2026). Lê as fichas de
# Otica::Customer (uma por pessoa, vindas da relação de clientes do SavWin) e
# devolve o que a tela "Clientes" mostra: tamanho da base, tempo desde a
# última compra (a mesma régua das colunas do funil, Otica::BaseSegments),
# idade, sexo, valor, recorrência, bairros, aniversários, os recortes que mais
# valem a pena chamar e como a base está distribuída no funil de pós-venda.
# `people` devolve a lista filtrada, paginada. Só leitura.
class Otica::CustomerBase # rubocop:disable Metrics/ClassLength
  AGE_BANDS = [
    ['0-12', 0, 12, 'Até 12 anos'], ['13-17', 13, 17, '13 a 17'], ['18-29', 18, 29, '18 a 29'], ['30-44', 30, 44, '30 a 44'],
    ['45-59', 45, 59, '45 a 59'], ['60-69', 60, 69, '60 a 69'], ['70+', 70, 200, '70 ou mais']
  ].freeze
  TICKET_BANDS = [
    ['0-149', 0, 150, 'Até R$ 149'], ['150-399', 150, 400, 'R$ 150 a 399'], ['400-799', 400, 800, 'R$ 400 a 799'],
    ['800-1499', 800, 1500, 'R$ 800 a 1.499'], ['1500+', 1500, nil, 'R$ 1.500 ou mais']
  ].freeze
  PURCHASE_BANDS = [['1', 'Comprou 1 vez'], ['2', '2 vezes'], ['3', '3 vezes'], ['4+', '4 vezes ou mais']].freeze
  MONTHS = %w[jan fev mar abr mai jun jul ago set out nov dez].freeze
  FIELDS = %i[id contact_id name document phone phone_status holder birthdate sex neighborhood city registered_on last_purchase_on
              last_purchase_value purchases_count total_spent].freeze
  PER_PAGE = 50
  SORTS = %w[recent oldest total name].freeze
  ACTIVE_12M = %w[s0 s2].freeze
  ACTIVE_24M = %w[s0 s2 s1].freeze

  def initialize(account, today: Date.current)
    @account = account
    @today = today
  end

  def summary
    return { empty: true, today: @today, funnel: funnel } if rows.empty?

    {
      empty: false, today: @today, totals: totals, recency: recency, ages: ages, sexes: sexes, tickets: tickets,
      purchases: purchases, neighborhoods: neighborhoods, birthdays: birthdays, years: years, months: months,
      matrix: matrix, opportunities: opportunities, funnel: funnel, quality: quality,
      options: { segments: segment_options, ages: AGE_BANDS.map { |k, _, _, l| { key: k, label: l } },
                 tickets: TICKET_BANDS.map { |k, _, _, l| { key: k, label: l } },
                 neighborhoods: neighborhood_counts.first(60).map(&:first) }
    }
  end

  def people(filters, page: 1) # rubocop:disable Metrics/AbcSize
    list = sort(apply(rows, filters.to_h.symbolize_keys), filters[:sort] || filters['sort'])
    page = [page.to_i, 1].max
    slice = list.slice((page - 1) * PER_PAGE, PER_PAGE) || []
    {
      total: list.size, with_phone: list.count { |r| r[:phone] }, contacts: list.filter_map { |r| r[:phone] }.uniq.size,
      revenue: list.sum { |r| r[:total_spent] }.round(2), page: page, pages: (list.size.to_f / PER_PAGE).ceil,
      people: slice.map { |r| person_json(r) }
    }
  end

  private

  # ── leitura ──────────────────────────────────────────────────────────────
  def rows # rubocop:disable Metrics/AbcSize
    @rows ||= @account.otica_customers.pluck(*FIELDS).map do |values|
      row = FIELDS.zip(values).to_h
      row[:total_spent] = row[:total_spent].to_f
      row[:last_purchase_value] = row[:last_purchase_value]&.to_f
      row[:age] = Otica::BaseSegments.age(row[:birthdate], @today)
      row[:age_band] = AGE_BANDS.find { |_, from, to, _| row[:age] && row[:age].between?(from, to) }&.first
      row[:segment] = Otica::BaseSegments.recency_key(row[:last_purchase_on], @today)
      row[:ticket_band] = ticket_band(row[:last_purchase_value])
      row[:purchase_band] = purchase_band(row[:purchases_count])
      row
    end
  end

  def ticket_band(value)
    return nil unless value&.positive?

    TICKET_BANDS.find { |_, from, to, _| value >= from && (to.nil? || value < to) }&.first
  end

  def purchase_band(count)
    return nil unless count.positive?

    count >= 4 ? '4+' : count.to_s
  end

  # ── filtros da lista ─────────────────────────────────────────────────────
  def apply(list, filters) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    list = by(list, filters[:segment]) { |r| r[:segment] }
    list = by(list, filters[:age]) { |r| r[:age_band] || 'sem' }
    list = by(list, filters[:ticket]) { |r| r[:ticket_band] }
    list = by(list, filters[:sex]) { |r| r[:sex] }
    list = by(list, filters[:neighborhood]) { |r| r[:neighborhood] }
    list = by(list, filters[:birthday]) { |r| r[:birthdate]&.month&.to_s }
    list = purchases_filter(list, filters[:purchases])
    list = list.select { |r| r[:phone] } if filters[:phone].to_s == 'sim'
    list = list.reject { |r| r[:phone] } if filters[:phone].to_s == 'nao'
    q = I18n.transliterate(filters[:q].to_s).downcase.strip
    return list if q.blank?

    digits = q.gsub(/\D/, '')
    list.select do |r|
      I18n.transliterate(r[:name].to_s).downcase.include?(q) || (digits.size >= 4 && r[:phone].to_s.include?(digits)) ||
        (digits.size >= 11 && r[:document] == digits)
    end
  end

  # filtro de múltipla escolha: "s1,s5" → quem está em s1 ou s5
  def by(list, raw)
    wanted = raw.to_s.split(',').map(&:strip).compact_blank
    return list if wanted.empty?

    list.select { |r| wanted.include?(yield(r).to_s) }
  end

  def purchases_filter(list, raw)
    case raw.to_s
    when '2+' then list.select { |r| r[:purchases_count] >= 2 }
    when '' then list
    else by(list, raw) { |r| r[:purchase_band] }
    end
  end

  def sort(list, key) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    case SORTS.include?(key.to_s) ? key.to_s : 'recent'
    when 'oldest' then list.sort_by { |r| [r[:last_purchase_on] || Date.new(2999, 1, 1), r[:id]] }
    when 'total' then list.sort_by { |r| [-r[:total_spent], r[:id]] }
    when 'name' then list.sort_by { |r| [I18n.transliterate(r[:name].to_s).downcase, r[:id]] }
    else list.sort_by { |r| [-(r[:last_purchase_on] || Date.new(1900, 1, 1)).jd, r[:id]] }
    end
  end

  def person_json(row)
    row.slice(:id, :contact_id, :name, :phone, :phone_status, :holder, :age, :sex, :neighborhood, :city, :birthdate, :registered_on,
              :last_purchase_on, :last_purchase_value, :purchases_count, :total_spent, :segment)
       .merge(document: masked(row[:document]))
  end

  # a lista nunca devolve o CPF inteiro: "***.456.789-**" (a busca aceita o CPF completo)
  def masked(document)
    return nil if document.blank?
    return "CNPJ final #{document.last(6)}" unless document.size == 11

    "***.#{document[3, 3]}.#{document[6, 3]}-**"
  end

  # ── números ──────────────────────────────────────────────────────────────
  def totals # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    phones = rows.filter_map { |r| r[:phone] }.tally
    repeat = rows.select { |r| r[:purchases_count] >= 2 }
    revenue = rows.sum { |r| r[:total_spent] }
    tickets = rows.filter_map { |r| r[:last_purchase_value] if r[:last_purchase_value]&.positive? }
    {
      people: rows.size, with_phone: rows.count { |r| r[:phone] }, contacts: phones.size,
      households: phones.count { |_, n| n > 1 }, people_in_households: phones.sum { |_, n| n > 1 ? n : 0 },
      no_phone: rows.reject { |r| r[:phone] }.group_by { |r| r[:phone_status] }.transform_values(&:size),
      revenue: revenue.round(2), avg_spent: (revenue / rows.size).round(2),
      avg_ticket: mean(tickets), median_ticket: median(tickets),
      repeat_people: repeat.size, repeat_share: pct(repeat.size, rows.size),
      repeat_revenue_share: pct(repeat.sum { |r| r[:total_spent] }, revenue), median_interval_months: median(intervals),
      active_12m: rows.count { |r| ACTIVE_12M.include?(r[:segment]) }, active_24m: rows.count { |r| ACTIVE_24M.include?(r[:segment]) },
      since: rows.filter_map { |r| r[:registered_on] }.select { |d| d.year >= 2015 }.min,
      last_purchase: rows.filter_map { |r| r[:last_purchase_on] }.max
    }
  end

  # meses entre uma compra e outra, de quem comprou 2 vezes ou mais (do cadastro até a última, dividido pelas voltas)
  def intervals
    rows.filter_map do |r|
      next unless r[:purchases_count] >= 2 && r[:registered_on] && r[:last_purchase_on] && r[:last_purchase_on] > r[:registered_on]

      (r[:last_purchase_on] - r[:registered_on]).to_f / (r[:purchases_count] - 1) / 30.44
    end
  end

  def bucket(list, key, label, extra = {})
    tickets = list.filter_map { |r| r[:last_purchase_value] if r[:last_purchase_value]&.positive? }
    { key: key, label: label, people: list.size, share: pct(list.size, rows.size), with_phone: list.count { |r| r[:phone] },
      revenue: list.sum { |r| r[:total_spent] }.round(2), median_ticket: median(tickets), avg_ticket: mean(tickets),
      repeat_share: pct(list.count { |r| r[:purchases_count] >= 2 }, list.size) }.merge(extra)
  end

  def recency
    groups = rows.group_by { |r| r[:segment] }
    list = Otica::BaseSegments::LIST.map do |s|
      bucket(groups[s[:key]] || [], s[:key], s[:label], range: s[:range], color: s[:color], stage: s[:stage])
    end
    list << bucket(groups['fora'], 'fora', 'Sem compra registrada', range: 'cadastro sem venda', color: '#CBD5E1') if groups['fora']
    list
  end

  def segment_options
    Otica::BaseSegments::LIST.map { |s| { key: s[:key], label: "#{s[:range]} (#{s[:label].downcase})" } }
  end

  def ages
    groups = rows.group_by { |r| r[:age_band] }
    list = AGE_BANDS.map { |key, _, _, label| bucket(groups[key] || [], key, label) }
    list << bucket(groups[nil], 'sem', 'Sem nascimento') if groups[nil]
    list
  end

  def sexes
    groups = rows.group_by { |r| r[:sex] }
    [%w[f Mulheres], %w[m Homens]].map { |key, label| bucket(groups[key] || [], key, label) }
  end

  def tickets
    groups = rows.group_by { |r| r[:ticket_band] }
    TICKET_BANDS.map { |key, _, _, label| bucket(groups[key] || [], key, label) }
  end

  def purchases
    groups = rows.group_by { |r| r[:purchase_band] }
    revenue = rows.sum { |r| r[:total_spent] }
    PURCHASE_BANDS.map do |key, label|
      list = groups[key] || []
      bucket(list, key, label, revenue_share: pct(list.sum { |r| r[:total_spent] }, revenue))
    end
  end

  def neighborhood_counts
    @neighborhood_counts ||= rows.reject { |r| r[:neighborhood].blank? }.group_by { |r| r[:neighborhood] }.sort_by { |_, list| -list.size }
  end

  def neighborhoods
    neighborhood_counts.first(15).map do |name, list|
      bucket(list, name, name.split.map(&:capitalize).join(' '),
             active_24m_share: pct(list.count { |r| ACTIVE_24M.include?(r[:segment]) }, list.size))
    end
  end

  def birthdays # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    reachable = rows.select { |r| r[:phone] && r[:birthdate] }
    by_month = reachable.group_by { |r| r[:birthdate].month }
    week = (0..7).map { |n| @today + n }.map { |d| [d.month, d.day] }
    {
      months: (1..12).map { |m| { month: m, label: MONTHS[m - 1], people: (by_month[m] || []).size, current: m == @today.month } },
      this_month: (by_month[@today.month] || []).size,
      next_7_days: reachable.count { |r| week.include?([r[:birthdate].month, r[:birthdate].day]) }
    }
  end

  # por ano: quantos clientes novos a loja cadastrou e de quantos aquela foi a última compra
  def years
    registered = rows.filter_map { |r| r[:registered_on]&.year }.select { |y| y >= 2015 }.tally
    last = rows.filter_map { |r| r[:last_purchase_on]&.year }.tally
    (registered.keys | last.keys).sort.map { |y| { year: y, new_customers: registered[y].to_i, last_purchases: last[y].to_i } }
  end

  # os últimos 24 meses: clientes novos cadastrados em cada mês
  def months
    start = @today.beginning_of_month << 23
    counts = rows.filter_map { |r| r[:registered_on] }.select { |d| d >= start }.group_by { |d| [d.year, d.month] }.transform_values(&:size)
    (0..23).map do |i|
      d = start >> i
      { key: d.strftime('%Y-%m'), label: "#{MONTHS[d.month - 1]}/#{d.strftime('%y')}", new_customers: counts[[d.year, d.month]].to_i }
    end
  end

  # idade × tempo desde a última compra, só quem tem celular (é quem dá para chamar)
  def matrix # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    reachable = rows.select { |r| r[:phone] }.group_by { |r| [r[:age_band] || 'sem', r[:segment]] }
    segments = Otica::BaseSegments::LIST.map { |s| { key: s[:key], label: s[:range] } }
    bands = AGE_BANDS.map { |key, _, _, label| [key, label] } + [['sem', 'Sem nascimento']]
    { segments: segments, rows: bands.map do |key, label|
      { key: key, label: label, cells: segments.map do |s|
        (reachable[[key, s[:key]]] || []).size
      end }
    end }
  end

  # os recortes que mais valem a pena chamar, com o filtro pronto para abrir a lista
  def opportunities # rubocop:disable Metrics/MethodLength
    plus45 = '45-59,60-69,70+'
    [
      ['renovar_45', '45 anos ou mais, última compra há 1 a 3 anos',
       'É o grupo que mais gasta por óculos e o grau de perto muda rápido depois dos 45. Estão na janela de renovar.',
       { age: plus45, segment: 's1,s5' }],
      ['voltaram', 'Já voltaram a comprar e estão parados há mais de 2 anos',
       'Quem comprou mais de uma vez conhece e confia na loja: é o retorno mais provável.',
       { purchases: '2+', segment: 's5,s6,s7' }],
      ['alto_valor', 'Última compra de R$ 800 ou mais, há mais de 1 ano',
       'Cliente de lente melhor. Vale uma abordagem de quem lembra do óculos dele, não uma oferta de preço.',
       { ticket: '800-1499,1500+', segment: 's1,s5,s6,s7' }],
      ['segundo', 'Compraram há 6 a 12 meses',
       'Grau em dia. É a hora do segundo óculos: sol com grau ou um reserva.',
       { segment: 's2' }],
      ['menores', 'Crianças e adolescentes, última compra há mais de 1 ano',
       'O grau muda rápido nessa idade. A mensagem vai para o responsável, que é o dono do celular.',
       { age: '0-12,13-17', segment: 's1,s5,s6,s7' }],
      ['aniversario', "Aniversariantes de #{MONTHS[@today.month - 1]}",
       'Motivo pronto para falar com a pessoa sem parecer cobrança.',
       { birthday: @today.month.to_s }]
    ].map do |key, title, why, filters|
      list = apply(rows, filters).select { |r| r[:phone] }
      { key: key, title: title, why: why, filters: filters, people: list.size, contacts: list.pluck(:phone).uniq.size,
        revenue: list.sum { |r| r[:total_spent] }.round(2) }
    end
  end

  # como a base está no funil de pós-venda (cards por coluna, hoje)
  def funnel # rubocop:disable Metrics/AbcSize
    pipeline = Crm::Pipeline.where(account_id: @account.id).order(:position).to_a.find { |p| p.name.to_s.match?(/p[óo]s-venda/i) }
    return nil if pipeline.nil?

    counts = Crm::Contact.where(pipeline_id: pipeline.id).group(:stage_id).count
    stages = pipeline.stages.order(:position).map do |s|
      { id: s.id, name: s.name, color: s.color, cards: counts[s.id].to_i, base: s.name.to_s.match?(Otica::BaseSegments::BASE_STAGE) }
    end
    { pipeline_id: pipeline.id, name: pipeline.name, stages: stages, cards: counts.values.sum }
  end

  def quality
    {
      no_birthdate: rows.count { |r| r[:birthdate].nil? }, no_neighborhood: rows.count { |r| r[:neighborhood].blank? },
      no_purchase: rows.count { |r| r[:last_purchase_on].nil? },
      with_document: documents.sum(&:last), repeated_documents: documents.count { |_, n| n > 1 },
      no_lens: @account.otica_customers.where.not(lens: '').none?
    }
  end

  def documents
    @documents ||= rows.filter_map { |r| r[:document].presence }.tally
  end

  # ── contas ───────────────────────────────────────────────────────────────
  def pct(part, whole)
    whole.to_f.zero? ? 0.0 : (part.to_f * 100 / whole).round(1)
  end

  def mean(values)
    values.empty? ? nil : (values.sum / values.size).round(2)
  end

  def median(values)
    return nil if values.empty?

    sorted = values.sort
    mid = sorted.size / 2
    (sorted.size.odd? ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2.0).round(1)
  end
end
