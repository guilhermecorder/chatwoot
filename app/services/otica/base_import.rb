# 👓 IMPORTAÇÃO DA BASE DE CLIENTES DO SAVWIN (03/11/2026).
#
# Lê a exportação do SavWin (CSV; cabeçalho sem distinção de caixa/acento;
# separador ; ou ,) com uma linha por cliente OU uma linha por venda (aí fica
# a venda mais recente de cada telefone) e, para cada cliente:
#   1. normaliza o celular (+55 DDD 9XXXX-XXXX; fixo e número inválido ficam
#      de fora, no relatório);
#   2. cria ou atualiza o Contact pelo telefone, com os atributos
#      personalizados ultima_compra, valor_ultima_compra, tipo_lente,
#      vendedora, nascimento, origem_base e segmento_base;
#   3. aplica a etiqueta do segmento (a régua é Otica::BaseSegments):
#        base_s0  menos de 6 meses da última compra (só a Jornada fala com ele)
#        base_s2  6 a 12 meses                        → segundo óculos
#        base_s1  1 a 2 anos                          → renovar
#        base_s3  multifocal há 18 a 36 meses         → lente digital (vale sobre s1/s5)
#        base_s5  2 a 3 anos                          → conferir o grau
#        base_s6  3 a 5 anos                          → reconquistar
#        base_s7  mais de 5 anos                      → reconquistar (antigos)
#        base_s4  aniversário nos próximos 7 dias     → etiqueta extra, qualquer segmento
#        base_fora cadastro sem compra registrada     → sem card
#      e as etiquetas de perfil (cliente_recorrente, cliente_alto_valor,
#      cliente_familia, perfil_45_mais), que servem de filtro no funil;
#   4. cria o card no funil "Pós-venda e relacionamento" na coluna do segmento
#      (achada pelo NOME, como Otica::CrmBridge), com stage_moved_at = data da
#      última compra; card que já está numa coluna "viva" (conversa, comprou de
#      novo…) não é mexido.
# Idempotente: rodar de novo não duplica contato, etiqueta nem card. Com
# dry: true só monta o relatório. Nenhuma automação do CRM dispara aqui (o
# card nasce direto, sem o gatilho de "entrou na coluna"): a Jornada e a
# Reativação em lotes são quem fala com o cliente, com aprovação.
#
# 👓 30/11/2026 — RELAÇÃO DE CLIENTES COMPLETA: quando o arquivo traz a coluna
# do CÓDIGO do cliente (uma linha por PESSOA), todo mundo que tem compra ganha
# card (a base inteira, não só os últimos 3 anos) e cada pessoa vira uma linha
# de Otica::Customer, mesmo sem celular. Quem divide o celular com a família
# vira UM contato: o titular é o adulto da compra mais recente, a coluna do
# card é a da compra mais recente da casa e os outros nomes ficam no atributo
# "mesmo_celular". O cadastro genérico "CONSUMIDOR" fica de fora.
require 'csv'

class Otica::BaseImport # rubocop:disable Metrics/ClassLength
  COLUMNS = {
    'nome' => :name, 'cliente' => :name, 'nome_cliente' => :name, 'nome_do_cliente' => :name, 'razao_social' => :name,
    'telefone' => :phone, 'celular' => :phone, 'fone' => :phone, 'whatsapp' => :phone, 'telefone_celular' => :phone,
    'tel' => :phone, 'fone_celular' => :phone, 'telefone_1' => :phone, 'telefone1' => :phone,
    'nascimento' => :birthdate, 'data_nascimento' => :birthdate, 'data_de_nascimento' => :birthdate,
    'aniversario' => :birthdate, 'dt_nascimento' => :birthdate, 'dt_nasc' => :birthdate,
    'ultima_compra' => :last_purchase, 'data_ultima_compra' => :last_purchase, 'data_da_ultima_compra' => :last_purchase,
    'data_venda' => :last_purchase, 'data_da_venda' => :last_purchase, 'dt_venda' => :last_purchase, 'data' => :last_purchase,
    'emissao' => :last_purchase, 'data_emissao' => :last_purchase, 'data_compra' => :last_purchase,
    'valor' => :amount, 'valor_total' => :amount, 'total' => :amount, 'valor_ultima_compra' => :amount,
    'valor_venda' => :amount, 'liquido' => :amount, 'valor_liquido' => :amount, 'total_liquido' => :amount,
    'lente' => :lens, 'tipo_lente' => :lens, 'tipo_de_lente' => :lens, 'lentes' => :lens, 'produto' => :lens,
    'descricao' => :lens, 'grife' => :lens, 'linha' => :lens, 'produtos' => :lens,
    'vendedor' => :seller, 'vendedora' => :seller,
    'email' => :email, 'e_mail' => :email,
    'qtd_compras' => :purchases, 'compras' => :purchases, 'quantidade_compras' => :purchases,
    'primeira_compra' => :first_purchase, 'data_primeira_compra' => :first_purchase,
    'total_gasto' => :total_spent, 'total_compras' => :total_spent, 'valor_acumulado' => :total_spent,
    'medico' => :doctor, 'medico_indicador' => :doctor, 'indicacao' => :doctor, 'oftalmologista' => :doctor,
    # 👓 30/11: a relação de clientes completa (uma linha por pessoa)
    'codigo' => :code, 'cod' => :code, 'codigo_cliente' => :code, 'codigo_do_cliente' => :code,
    'sexo' => :sex, 'bairro' => :neighborhood, 'cidade' => :city, 'estado' => :state, 'uf' => :state, 'cep' => :zip,
    'data_cadastro' => :first_purchase, 'dt_cadastro' => :first_purchase, 'cliente_desde' => :first_purchase,
    'usuario_cadastro' => :registered_by, 'cadastrado_por' => :registered_by,
    'data_ult_compra' => :last_purchase, 'valor_ult_compra' => :amount, 'qtd_venda' => :purchases, 'vlr_vendas' => :total_spent,
    'nome_razao' => :name,
    'cpf' => :document, 'cpf_cnpj' => :document, 'cnpj' => :document, 'documento' => :document
  }.freeze
  SEGMENTS = Otica::BaseSegments::STAGES
  BASE_LABELS = {
    'base_s0' => ['#94A3B8', 'Base: comprou há menos de 6 meses (só a Jornada)'],
    'base_s1' => ['#D4A017', 'Base: renovar (última compra há 1 a 2 anos)'],
    'base_s2' => ['#D97706', 'Base: segundo óculos (última compra há 6 a 12 meses)'],
    'base_s3' => ['#7C3AED', 'Base: multifocal há mais de 18 meses (lente digital)'],
    'base_s4' => ['#EC4899', 'Base: aniversário nesta semana'],
    'base_s5' => ['#0891B2', 'Base: conferir o grau (última compra há 2 a 3 anos)'],
    'base_s6' => ['#6366F1', 'Base: reconquistar (última compra há 3 a 5 anos)'],
    'base_s7' => ['#64748B', 'Base: reconquistar (última compra há mais de 5 anos)'],
    'base_fora' => ['#CBD5E1', 'Base: cadastro sem compra registrada']
  }.freeze
  # etiquetas de perfil: filtro no funil e na lista de contatos (não mudam a coluna)
  PROFILE_LABELS = {
    'cliente_recorrente' => ['#059669', 'Já comprou 2 vezes ou mais na loja'],
    'cliente_alto_valor' => ['#B45309', 'Já gastou R$ 1.500 ou mais na loja'],
    'cliente_familia' => ['#DB2777', 'Mais de uma pessoa da casa compra por este celular'],
    'perfil_45_mais' => ['#7C3AED', '45 anos ou mais (vista cansada, perfil de multifocal)']
  }.freeze
  HIGH_VALUE = 1500
  GENERIC_NAME = /\Aconsumidor( final)?\z/i
  NAME_PARTICLES = %w[da das de do dos e].freeze
  ATTRIBUTES = [
    ['ultima_compra', 'date', 'Última compra'],
    ['valor_ultima_compra', 'currency', 'Valor da última compra'],
    ['tipo_lente', 'text', 'Tipo de lente'],
    ['vendedora', 'text', 'Vendedora'],
    ['nascimento', 'date', 'Data de nascimento'],
    ['origem_base', 'text', 'Origem da base'],
    ['segmento_base', 'text', 'Segmento da base'],
    ['qtd_compras', 'number', 'Quantidade de compras'],
    ['primeira_compra', 'date', 'Primeira compra'],
    ['total_gasto', 'currency', 'Total gasto na loja'],
    ['medico_indicador', 'text', 'Médico que indicou'],
    ['sexo', 'text', 'Sexo'],
    ['bairro', 'text', 'Bairro'],
    ['cidade', 'text', 'Cidade'],
    ['codigo_savwin', 'text', 'Código no SavWin'],
    ['mesmo_celular', 'text', 'Outros clientes neste celular']
  ].freeze
  # colunas "vivas": o card de quem está aqui não é mexido pela importação
  LIVE_STAGE = /em conversa|comprou de novo|pedido em produ|pronto para retirar|retirou|1 semana|30 dias|sem resposta/i
  MULTIFOCAL = Otica::BaseSegments::MULTIFOCAL
  MAX_ROWS = 20_000

  attr_reader :report

  def initialize(account, csv_text, dry: false, today: Date.current)
    @account = account
    @csv_text = utf8(csv_text)
    @dry = dry
    @today = today
    @report = Hash.new(0)
    @problems = []
    @by_segment = Hash.new { |h, k| h[k] = 0 }
  end

  def call # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    rows = parse
    return self if rows.nil?

    header = rows.shift
    mapping = header_mapping(header)
    unless mapping.value?(:phone)
      @problems << 'Não achei a coluna do telefone/celular. Confira o cabeçalho.'
      return self
    end

    people = read_people(rows.first(MAX_ROWS), mapping)
    @per_person = mapping.value?(:code)
    clients = @per_person ? households(people) : collapse(people)
    @report[:linhas] = [rows.size, MAX_ROWS].min
    @report[:clientes] = clients.size
    @report[:pessoas] = people.size if @per_person
    prepare! unless @dry
    clients.each_value { |c| import!(c) }
    customers!(people) if @per_person && !@dry
    self
  end

  def report_lines
    seg = %w[s0 s2 s1 s3 s5 s6 s7 s4 fora].map { |k| "#{k}: #{@by_segment[k]}" }.join(' · ')
    lines = [
      "#{@dry ? 'ENSAIO (nada gravado)' : 'Importação'} — #{@report[:linhas]} linha(s), #{@report[:clientes]} cliente(s) com celular válido.",
      "Segmentos → #{seg}",
      "Sem celular ou número inválido: #{@report[:sem_celular]} · sem data de compra: #{@report[:sem_data]} · " \
      "linhas repetidas (mesmo telefone): #{@report[:repetidas]}",
      "Contatos: #{@report[:contatos_criados]} criado(s), #{@report[:contatos_atualizados]} atualizado(s) · " \
      "cards: #{@report[:cards_criados]} criado(s), #{@report[:cards_movidos]} movido(s), #{@report[:cards_mantidos]} mantido(s) em coluna viva"
    ]
    if @per_person
      lines << "Pessoas no arquivo: #{@report[:pessoas]} · celulares com mais de uma pessoa: #{@report[:familias]} · " \
               "cadastro genérico (CONSUMIDOR) fora: #{@report[:genericos]} · fichas de cliente: #{@report[:pessoas_criadas]} criada(s), " \
               "#{@report[:pessoas_atualizadas]} atualizada(s)"
    end
    lines << 'Funil "Pós-venda e relacionamento" ou suas colunas não encontrados: rode cevico:otica:preparar antes.' if @report[:sem_funil].positive?
    lines + @problems.first(30).map { |p| "  ! #{p}" }
  end

  def result
    { report: @report.to_h, segmentos: @by_segment.to_h, problemas: @problems.first(50) }
  end

  private

  # ── leitura ───────────────────────────────────────────────────────────────
  def utf8(text)
    t = text.to_s.dup.force_encoding('UTF-8')
    t = t.encode('UTF-8', 'Windows-1252', invalid: :replace, undef: :replace) unless t.valid_encoding?
    t.delete_prefix("\uFEFF")
  end

  def parse
    first = @csv_text.lines.first.to_s
    sep = first.count(';') >= first.count(',') ? ';' : ','
    CSV.parse(@csv_text, col_sep: sep, liberal_parsing: true)
  rescue CSV::MalformedCSVError => e
    @problems << "Arquivo CSV inválido: #{e.message}"
    nil
  end

  def header_mapping(header)
    header.to_a.each_with_index.to_h do |name, idx|
      key = I18n.transliterate(name.to_s).downcase.strip.gsub(/[^a-z0-9]+/, '_').gsub(/\A_+|_+\z/, '')
      [idx, COLUMNS[key]]
    end.compact
  end

  # cada linha do arquivo vira uma pessoa já com celular, datas e valores lidos
  def read_people(rows, mapping) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity, Metrics/MethodLength
    rows.each_with_index.filter_map do |row, i|
      next if row.compact.all?(&:blank?)

      c = { line: i + 2 }
      mapping.each { |idx, field| c[field] = row[idx].to_s.strip if c[field].blank? || field == :lens }
      if c[:name].to_s.match?(GENERIC_NAME)
        @report[:genericos] += 1
        next
      end
      c[:phone_raw] = c[:phone]
      c[:phone] = self.class.normalize_phone(c[:phone_raw])
      c[:phone_status] = self.class.phone_status(c[:phone_raw], c[:phone])
      c[:name] = self.class.tidy_name(c[:name])
      c[:last_purchase] = self.class.parse_date(c[:last_purchase])
      c[:birthdate] = self.class.parse_date(c[:birthdate])
      c[:amount] = self.class.parse_amount(c[:amount])
      c[:first_purchase] = self.class.parse_date(c[:first_purchase])
      c[:total_spent] = self.class.parse_amount(c[:total_spent])
      c[:purchases] = c[:purchases].to_s[/\d+/]&.to_i
      c[:document] = self.class.document(c[:document])
      c
    end
  end

  def no_phone!(person)
    @report[:sem_celular] += 1
    @problems << "linha #{person[:line]}: celular inválido (#{person[:phone_raw].presence || 'vazio'})" if @problems.size < 60
  end

  # uma linha por VENDA (arquivo sem código): do mesmo telefone fica a venda mais recente
  def collapse(people) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    clients = {}
    people.each do |c|
      next no_phone!(c) if c[:phone].nil?

      if (prev = clients[c[:phone]])
        @report[:repetidas] += 1
        next if prev[:last_purchase] && c[:last_purchase] && c[:last_purchase] <= prev[:last_purchase]
        next if c[:last_purchase].nil?

        c[:name] = prev[:name] if c[:name].blank?
        c[:birthdate] ||= prev[:birthdate]
      end
      clients[c[:phone]] = c
    end
    clients
  end

  # uma linha por PESSOA (arquivo com código): quem divide o celular vira um
  # contato só, com o titular na frente e a compra mais recente da casa
  def households(people) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    people.each { |c| no_phone!(c) if c[:phone].nil? }
    people.select { |c| c[:phone] }.group_by { |c| c[:phone] }.transform_values do |group|
      @report[:repetidas] += group.size - 1
      @report[:familias] += 1 if group.size > 1
      holder = pick_holder(group)
      group.each { |c| c[:holder] = c.equal?(holder) }
      latest = group.select { |c| c[:last_purchase] }.max_by { |c| c[:last_purchase] } || holder
      purchases = group.sum { |c| c[:purchases].to_i }
      holder.merge(
        last_purchase: latest[:last_purchase], amount: latest[:amount], lens: latest[:lens],
        purchases: purchases.positive? ? purchases : nil, most_purchases: group.map { |c| c[:purchases].to_i }.max,
        total_spent: group.sum { |c| c[:total_spent].to_f }.round(2), first_purchase: group.filter_map { |c| c[:first_purchase] }.min,
        household: group.size, others: others_text(group - [holder])
      )
    end
  end

  # o titular do celular: o adulto (ou sem nascimento) da compra mais recente
  def pick_holder(group)
    adults = group.select do |c|
      age = Otica::BaseSegments.age(c[:birthdate], @today)
      age.nil? || age >= 18
    end
    (adults.presence || group).max_by { |c| [c[:last_purchase] || Date.new(1900, 1, 1), -c[:line]] }
  end

  def others_text(others)
    others.first(6).map do |c|
      age = Otica::BaseSegments.age(c[:birthdate], @today)
      bits = [age && "#{age} anos", c[:last_purchase] && "última compra #{c[:last_purchase].strftime('%m/%Y')}"].compact
      bits.any? ? "#{c[:name]} (#{bits.join(', ')})" : c[:name]
    end.join('; ').presence
  end

  # ── regras ───────────────────────────────────────────────────────────────
  def segment_of(row)
    Otica::BaseSegments.segment_key(row[:last_purchase], @today, lens: row[:lens])
  end

  # etiquetas de perfil do contato (da casa, quando o celular é dividido)
  def profile_labels(row)
    age = Otica::BaseSegments.age(row[:birthdate], @today)
    labels = []
    labels << 'cliente_recorrente' if (row[:most_purchases] || row[:purchases]).to_i >= 2
    labels << 'cliente_alto_valor' if row[:total_spent].to_f >= HIGH_VALUE
    labels << 'cliente_familia' if row[:household].to_i > 1
    labels << 'perfil_45_mais' if age && age >= 45
    labels
  end

  def birthday_this_week?(date)
    return false if date.nil?

    (0..7).any? do |n|
      d = @today + n
      d.month == date.month && d.day == date.day
    end
  end

  # ── gravação ─────────────────────────────────────────────────────────────
  def prepare! # rubocop:disable Metrics/AbcSize
    ATTRIBUTES.each do |key, type, label|
      CustomAttributeDefinition.find_or_create_by!(account_id: @account.id, attribute_model: 'contact_attribute', attribute_key: key) do |d|
        d.attribute_display_name = label
        d.attribute_display_type = type
      end
    end
    BASE_LABELS.merge(PROFILE_LABELS).each do |title, (color, desc)|
      Label.find_or_create_by!(account_id: @account.id, title: title) do |l|
        l.color = color
        l.description = desc
      end
    end
    @pipeline = Crm::Pipeline.where(account_id: @account.id).order(:position).to_a.find { |p| p.name.to_s.match?(/p[óo]s-venda/i) }
    @stages = @pipeline ? @pipeline.stages.to_a : []
  end

  def import!(row)
    seg = segment_of(row)
    @by_segment[seg] += 1
    birthday = birthday_this_week?(row[:birthdate])
    @by_segment['s4'] += 1 if birthday
    @report[:sem_data] += 1 if row[:last_purchase].nil?
    return if @dry

    contact = upsert_contact!(row, seg)
    labels!(contact, seg, birthday, row)
    card!(contact, row, seg)
  rescue ActiveRecord::RecordInvalid => e
    @problems << "linha #{row[:line]}: #{e.record.errors.full_messages.join(', ')}"
  end

  def upsert_contact!(row, seg) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    contact = @account.contacts.find_by(phone_number: row[:phone])
    attrs = (contact&.custom_attributes || {}).merge(
      'ultima_compra' => row[:last_purchase]&.iso8601, 'valor_ultima_compra' => row[:amount], 'tipo_lente' => row[:lens].presence,
      'vendedora' => row[:seller].presence, 'nascimento' => row[:birthdate]&.iso8601, 'origem_base' => 'savwin', 'segmento_base' => seg,
      'qtd_compras' => row[:purchases], 'primeira_compra' => row[:first_purchase]&.iso8601, 'total_gasto' => row[:total_spent],
      'medico_indicador' => row[:doctor].presence, 'sexo' => self.class.sex_label(row[:sex]), 'bairro' => row[:neighborhood].presence,
      'cidade' => row[:city].presence, 'codigo_savwin' => row[:code].presence, 'mesmo_celular' => row[:others].presence
    ).compact
    if contact
      contact.name = row[:name] if row[:name].present? && (contact.name.blank? || contact.name.to_s.match?(/\A[\d\s+()-]+\z/))
      contact.custom_attributes = attrs
      changed = contact.changed?
      contact.save! if changed
      @report[changed ? :contatos_atualizados : :contatos_iguais] += 1
      contact
    else
      @report[:contatos_criados] += 1
      @account.contacts.create!(name: row[:name].presence || row[:phone], phone_number: row[:phone], custom_attributes: attrs)
    end
  end

  def labels!(contact, seg, birthday, row)
    wanted = ["base_#{seg}"]
    wanted << 'base_s4' if birthday
    wanted += profile_labels(row)
    current = contact.label_list.to_a
    final = (current - BASE_LABELS.keys - PROFILE_LABELS.keys) + wanted
    contact.update_labels(final.uniq) if final.sort != current.sort
  end

  def card!(contact, row, seg) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity, Metrics/MethodLength
    return if seg == 'fora'

    stage = @stages.find { |s| s.name.to_s.match?(Regexp.new(Regexp.escape(SEGMENTS[seg]), Regexp::IGNORECASE)) }
    if @pipeline.nil? || stage.nil?
      @report[:sem_funil] += 1
      return
    end
    card = Crm::Contact.find_or_initialize_by(contact_id: contact.id, pipeline_id: @pipeline.id)
    if card.new_record?
      card.assign_attributes(stage_id: stage.id, origin: 'savwin', cevico_born_via: 'savwin', value: row[:amount])
      card.save!
      moved_at!(card, row)
      @report[:cards_criados] += 1
    elsif card.stage_id == stage.id
      @report[:cards_iguais] += 1
    elsif card.stage&.name.to_s.match?(LIVE_STAGE)
      @report[:cards_mantidos] += 1
    else
      card.update!(stage_id: stage.id)
      moved_at!(card, row)
      @report[:cards_movidos] += 1
    end
  end

  # o modelo carimba stage_moved_at com "agora" ao criar/mover; na base a data
  # que importa é a da última compra (é por ela que o lote ordena)
  def moved_at!(card, row)
    return if row[:last_purchase].nil?

    card.update_column(:stage_moved_at, row[:last_purchase].in_time_zone) # rubocop:disable Rails/SkipsModelValidations
  end

  # a ficha de cada pessoa (Otica::Customer), com ou sem celular
  def customers!(people) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    contact_ids = @account.contacts.where(phone_number: people.filter_map { |c| c[:phone] }.uniq).pluck(:phone_number, :id).to_h
    existing = Otica::Customer.where(account_id: @account.id, source: 'savwin').index_by(&:code)
    people.each do |c|
      next if c[:code].blank?

      record = existing[c[:code]] || Otica::Customer.new(account_id: @account.id, source: 'savwin', code: c[:code])
      record.assign_attributes(
        contact_id: contact_ids[c[:phone]], name: c[:name].to_s, document: c[:document].to_s, phone: c[:phone],
        phone_status: c[:phone_status], holder: c[:holder] != false,
        birthdate: c[:birthdate], sex: self.class.sex_key(c[:sex]), neighborhood: c[:neighborhood].to_s, city: c[:city].to_s,
        state: c[:state].to_s, zip: c[:zip].to_s.gsub(/\D/, ''), registered_on: c[:first_purchase], registered_by: c[:registered_by].to_s,
        last_purchase_on: c[:last_purchase], last_purchase_value: c[:amount], purchases_count: c[:purchases].to_i,
        total_spent: c[:total_spent].to_f, lens: c[:lens].to_s
      )
      @report[record.new_record? ? :pessoas_criadas : (record.changed? ? :pessoas_atualizadas : :pessoas_iguais)] += 1 # rubocop:disable Style/NestedTernaryOperator
      record.save! if record.new_record? || record.changed?
    rescue ActiveRecord::RecordInvalid => e
      @problems << "linha #{c[:line]}: #{e.record.errors.full_messages.join(', ')}"
    end
  end

  # ── utilitários (públicos para os testes) ────────────────────────────────
  class << self
    # "+55 11 95502-0981" / "(11) 95502-0981" / "1195502098" / "011 9550-20981" → "+5511955020981"; fixo/inválido → nil
    def normalize_phone(raw) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
      d = raw.to_s.gsub(/\D/, '')
      d = d.sub(/\A0+/, '')
      d = d.delete_prefix('55') if d.size >= 12 && d.start_with?('55')
      return nil unless d.size.between?(10, 11)

      ddd = d[0, 2]
      num = d[2..]
      return nil unless ddd.to_i.between?(11, 99)

      num = "9#{num}" if num.size == 8 && num.match?(/\A[6-9]/)
      return nil unless num.size == 9 && num.start_with?('9')

      "+55#{ddd}#{num}"
    end

    # CPF (11 dígitos, com os dois dígitos de conferência certos) ou CNPJ (14); o resto vira ''
    def document(raw)
      d = raw.to_s.gsub(/\D/, '')
      return d if d.size == 14
      return '' unless d.size == 11 && d.chars.uniq.size > 1

      valid = [9, 10].all? do |n|
        sum = (0...n).sum { |i| d[i].to_i * (n + 1 - i) }
        (sum * 10 % 11 % 10) == d[n].to_i
      end
      valid ? d : ''
    end

    # por que o celular não entrou: vazio, fixo ou inválido
    def phone_status(raw, normalized) # rubocop:disable Metrics/CyclomaticComplexity
      return 'ok' if normalized

      digits = raw.to_s.gsub(/\D/, '').sub(/\A0+/, '')
      return 'vazio' if digits.blank?

      digits = digits.delete_prefix('55') if digits.size >= 12 && digits.start_with?('55')
      number = digits.size >= 10 ? digits[2..] : digits
      number.size == 8 && number.match?(/\A[2-5]/) ? 'fixo' : 'invalido'
    end

    # "MARIA DA SILVA" → "Maria da Silva" (o SavWin grava tudo em maiúsculas); nome já escrito certo fica como está
    def tidy_name(raw)
      name = raw.to_s.squish
      return name if name.blank? || name != name.upcase

      name.split.each_with_index.map do |word, i|
        low = word.downcase
        i.positive? && NAME_PARTICLES.include?(low) ? low : low.capitalize
      end.join(' ')
    end

    def sex_key(raw)
      case raw.to_s.strip.downcase[0]
      when 'f' then 'f'
      when 'm' then 'm'
      else ''
      end
    end

    def sex_label(raw)
      { 'f' => 'Feminino', 'm' => 'Masculino' }[sex_key(raw)]
    end

    def parse_date(raw)
      s = raw.to_s.strip[%r{\d{1,4}[/.-]\d{1,2}[/.-]\d{1,4}}]
      return nil if s.nil?

      fmt = if s.match?(/\A\d{4}/)
              '%Y-%m-%d'
            else
              (s[-4..].match?(/\A\d{4}\z/) ? '%d/%m/%Y' : '%d/%m/%y')
            end
      Date.strptime(s.tr('.-', '//'), fmt.tr('-', '/'))
    rescue ArgumentError
      nil
    end

    def parse_amount(raw)
      s = raw.to_s.gsub(/[^\d,.-]/, '')
      return nil if s.blank?

      s = s.count(',').positive? && (s.count('.').zero? || s.rindex(',') > s.rindex('.')) ? s.delete('.').tr(',', '.') : s.delete(',')
      Float(s).round(2)
    rescue ArgumentError
      nil
    end
  end
end
