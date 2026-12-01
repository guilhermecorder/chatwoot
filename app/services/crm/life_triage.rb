# 🚦 CONVERSAS 2.0 DA LIFE — TRIAGEM (01/12/2026). Pedido do Guilherme, com o Fernando afastado: "outras pessoas
# vão fazer o serviço que o Fernando fazia… um ótimo filtro para que a pessoa consiga atender apenas o que está
# mais quente… traz aquela tecnologia da CEVICO para o sistema da LIFE".
#
# É a triagem do item 439 da CEVICO (Crm::Triage) refeita com os sinais que a LIFE tem. A CEVICO se apoia no vigia e
# no radar do agendamento; a LIFE não tem nenhum dos dois. Aqui valem:
#   · o pedido de gente da IA (nota "pediu ATENDIMENTO HUMANO") sem resposta de uma pessoa: o mesmo Radar do Meu Painel;
#   · quem escreveu por último (cliente, IA, pessoa da equipe ou robô);
#   · a coluna do cartão na Jornada da venda;
#   · a pausa do Atendente IA, a IA desligada de vez, as etiquetas de parada e a leitura do follow-up.
# Nenhuma chamada nova de IA e nenhuma migration.
#
# Cada conversa recente das caixas dos atendentes de IA cai em UMA fila:
#   sem_atendimento  o cliente falou por último e ninguém é dono da conversa
#   para_voce        precisa de uma pessoa (a IA chamou, a equipe assumiu, IA desligada)
#   ia_cuidando      a IA (ou uma pessoa) está no meio da conversa
#   follow_up        estacionada: sem resposta do cliente, ele pediu um tempo, ou só agradeceu (cortesia)
#   encerrada        não quis / conversa encerrada
#   fechou           cliente da casa (contrato, instalação, pós-venda) sem nada esperando
# As duas primeiras são as filas de trabalho e chegam ORDENADAS: aberto antes de visto, quente → morno → frio, perto
# de fechar antes, e quem espera há mais tempo primeiro. A temperatura é a mesma do Meu Painel 3 (horas úteis).
#
# Guardado na conversa: additional_attributes['life_triagem'] = { visto_por, visto_por_id, visto_at, msg }; o "Visto"
# vale enquanto 'msg' ainda é a última mensagem pública.
#
#   Crm::LifeTriage.list(account:).payload                           a lista (cache de 45 s)
#   Crm::LifeTriage.new(account:, since:, until_at:, preset:, modo: 'numeros').payload   os números do período
#   Crm::LifeTriage.list(account:).rows(fila:, etapa:, sub:, limit:) uma fila filtrada
#   Crm::LifeTriage.mark!(account:, conversation:, status:, user:)   "Visto" / "Voltar para aberto"
class Crm::LifeTriage # rubocop:disable Metrics/ClassLength
  STAMP = 'life_triagem'.freeze
  CACHE_VERSION = 'life:triage:v2'.freeze
  CACHE_TTL = 45.seconds
  LONG_CACHE_TTL = 10.minutes
  LIST_DAYS = 31
  NUMBERS_MAX_DAYS = 92
  ROWS_CAP = 200
  ROWS_DEFAULT = 60
  ROWS_MAX = 100
  NUMBER_PRESETS = %w[today yesterday last7 last_week month last_month last90 year custom].freeze
  DEFAULT_PRESET = 'last7'.freeze
  MODES = %w[lista numeros].freeze
  MARK_STATUSES = %w[visto aberto].freeze

  WORKING = %w[sem_atendimento para_voce].freeze
  FILAS = [
    ['sem_atendimento', 'Sem atendimento', []],
    ['para_voce', 'Para você', []],
    ['ia_cuidando', 'IA cuidando', [['ia_conversando', 'IA conversando'], ['equipe_conversando', 'Equipe conversando']]],
    ['follow_up', 'Em follow-up', [['sem_resposta', 'Sem resposta'], ['adiou', 'Pediu um tempo'], ['cortesia', 'Só agradeceu']]],
    ['encerrada', 'Encerradas', [['recusou', 'Não quis'], ['encerrada', 'Conversa encerrada']]],
    ['fechou', 'Fecharam', [['so_ia', 'Só com a IA'], ['com_pessoa', 'Com uma pessoa']]]
  ].freeze
  FILA_KEYS = FILAS.map(&:first).freeze
  ETAPAS = [
    ['novo_contato', 'Novo contato'], ['orcamento', 'Orçamento enviado'], ['negociacao', 'Vistoria e proposta'], %w[fechou Fechou]
  ].freeze
  ETAPA_KEYS = ETAPAS.map(&:first).freeze
  SUB_KEYS = FILAS.flat_map { |_key, _label, subs| subs.map(&:first) }.freeze

  # entrada compacta guardada no cache (uma por conversa)
  Entry = Struct.new(:id, :fila, :sub, :etapa, :status, :temp_rank, :fundo, :desde, :activity)

  attr_reader :account, :since, :until_at, :preset, :now, :modo

  def self.list(account:, now: Time.current)
    until_at = now.in_time_zone(Crm::ResolvesPeriod::PERIOD_TZ).end_of_day
    new(account: account, since: until_at.beginning_of_day - (LIST_DAYS - 1).days, until_at: until_at, preset: nil,
        modo: 'lista', now: now)
  end

  def initialize(account:, since:, until_at:, preset: DEFAULT_PRESET, modo: 'lista', now: Time.current) # rubocop:disable Metrics/ParameterLists
    @account = account
    @modo = MODES.include?(modo.to_s) ? modo.to_s : 'lista'
    @until_at = until_at
    floor = until_at - (numeros? ? NUMBERS_MAX_DAYS : LIST_DAYS).days
    @cortado = since < floor
    @since = [since, floor].max
    @preset = preset
    @now = now
  end

  def numeros?
    modo == 'numeros'
  end

  # ── a tela inteira ──────────────────────────────────────────────────────
  def payload
    Rails.cache.read(cache_key('show')) || compute_and_store[:payload]
  end

  # ── uma fila filtrada ("IA cuidando", "Em follow-up"…) ──────────────────
  def rows(fila: nil, etapa: nil, sub: nil, limit: ROWS_DEFAULT) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    entries = cached_entries || compute_and_store[:entries]
    selected = entries.select do |e|
      (fila.blank? || e.fila == fila) && (etapa.blank? || e.etapa == etapa) && (sub.blank? || e.sub == sub)
    end
    page = order(selected).first(limit.to_i.clamp(1, ROWS_MAX))
    { rows: rows_for_ids(page.map(&:id)), total: selected.size }
  end

  # linhas recalculadas AGORA para estas conversas (na ordem pedida)
  def rows_for_ids(ids)
    return [] if ids.empty?

    ctx = context
    classifier = Classifier.new(ctx)
    facts = Facts.new(account: account, context: ctx).load(account.conversations.where(id: ids, inbox_id: ctx.inbox_ids))
    items = facts.filter_map { |fact| classifier.call(fact) }.index_by { |i| i.fact.id }
    RowBuilder.new(account, ids.filter_map { |id| items[id] }, now: now).call
  end

  # ── "Visto" / "Voltar para aberto" ──────────────────────────────────────
  # Devolve a linha da conversa (nil quando ela está fora da triagem).
  def self.mark!(account:, conversation:, status:, user:)
    raise ArgumentError, "situação inválida: #{status}" unless MARK_STATUSES.include?(status)

    triage = list(account: account)
    return nil unless triage.send(:context).inbox_ids.include?(conversation.inbox_id)

    last_id = conversation.messages.where(private: false, message_type: %i[incoming outgoing]).maximum(:id)
    Cevico::AttributeMerge.merge!(conversation) do |attrs|
      next attrs.except(STAMP) if status == 'aberto'

      attrs.merge(STAMP => { 'visto_por' => user&.name, 'visto_por_id' => user&.id, 'visto_at' => Time.current.utc.iso8601,
                             'msg' => last_id })
    end
    forget!(account)
    list(account: account).rows_for_ids([conversation.id]).first
  end

  # ── cache (por conta + período; "Visto" apaga o da conta inteira) ───────
  def self.generation_key(account_id)
    "#{CACHE_VERSION}:gen:#{account_id}"
  end

  def self.forget!(account)
    Rails.cache.write(generation_key(account.id), (Time.current.to_f * 1000).to_i, expires_in: 1.day)
  end

  def cache_key(part)
    gen = Rails.cache.read(self.class.generation_key(account.id)) || 0
    "#{CACHE_VERSION}:#{account.id}:#{gen}:#{modo}:#{since.to_i}:#{until_at.to_i}:#{part}"
  end

  private

  def context
    @context ||= Context.new(account: account, since: since, until_at: until_at, now: now)
  end

  def cache_ttl
    numeros? && until_at - since > 8.days ? LONG_CACHE_TTL : CACHE_TTL
  end

  def compute_and_store # rubocop:disable Metrics/AbcSize
    ctx = context
    classifier = Classifier.new(ctx)
    scope = account.conversations.where(inbox_id: ctx.inbox_ids, last_activity_at: since..until_at)
    excluded = 0
    items = []
    Facts.new(account: account, context: ctx).load(scope).each do |fact|
      item = classifier.call(fact)
      item ? items << item : excluded += 1
    end
    entries = items.map { |item| entry(item) }
    result = { payload: build_payload(ctx, items, entries, excluded), entries: entries }
    Rails.cache.write(cache_key('show'), result[:payload], expires_in: cache_ttl)
    Rails.cache.write(cache_key('items'), entries.map(&:to_a), expires_in: cache_ttl)
    result
  end

  def cached_entries
    raw = Rails.cache.read(cache_key('items'))
    raw.is_a?(Array) ? raw.map { |values| Entry.new(*values) } : nil
  end

  def entry(item)
    Entry.new(item.fact.id, item.fila, item.sub, item.etapa, item.status, Classifier::TEMP_RANK[item.temperatura],
              item.fundo ? 0 : 1, item.desde&.to_i, item.fact.last_activity_at.to_i)
  end

  # filas de trabalho: aberto antes de visto; quente → morno → frio; dentro da temperatura, quem está perto de fechar
  # vem antes e, depois, quem espera há mais tempo (é o próximo a esfriar). As outras filas: atividade mais recente.
  def order(entries) # rubocop:disable Metrics/CyclomaticComplexity
    working, others = entries.partition { |e| WORKING.include?(e.fila) }
    working.sort_by { |e| [e.status == 'visto' ? 1 : 0, e.temp_rank || 3, e.fundo || 1, e.desde || now.to_i, e.id] } +
      others.sort_by { |e| [-e.activity.to_i, -e.id] }
  end

  def build_payload(ctx, items, entries, excluded) # rubocop:disable Metrics/AbcSize
    by_fila = items.group_by(&:fila)
    common = { modo: modo, gerado_em: now.iso8601, total: items.size, filas: filas(by_fila), etapas: etapas(items),
               config: ctx.config_json }
    return numbers_payload(common, items, by_fila, excluded) if numeros?

    working_ids = order(entries.select { |e| WORKING.include?(e.fila) }).first(ROWS_CAP).map(&:id)
    index = items.index_by { |i| i.fact.id }
    common.merge(janela: { de: since.iso8601, ate: until_at.iso8601, dias: LIST_DAYS },
                 rows: RowBuilder.new(account, working_ids.map { |id| index[id] }, now: now).call)
  end

  # ── os números do período ───────────────────────────────────────────────
  def numbers_payload(common, items, by_fila, excluded)
    common.merge(periodo: { de: since.iso8601, ate: until_at.iso8601, preset: preset, cortado: @cortado },
                 fora: { excluidas: excluded }, resumo: resumo(items, by_fila), fecharam: split(Array(by_fila['fechou'])))
  end

  def resumo(items, by_fila)
    attended = items.reject { |i| WORKING.include?(i.fila) }
    so_ia = attended.count { |i| !i.teve_pessoa }
    {
      atendidas: attended.size, esperando: Array(by_fila['para_voce']).size,
      sem_atendimento: Array(by_fila['sem_atendimento']).size, pct_atendido: pct(attended.size, items.size),
      so_ia: so_ia, com_pessoa: attended.size - so_ia, pct_so_ia: pct(so_ia, attended.size)
    }
  end

  def split(list)
    so_ia = list.count { |i| !i.teve_pessoa }
    { total: list.size, so_ia: so_ia, com_pessoa: list.size - so_ia, pct_so_ia: pct(so_ia, list.size) }
  end

  def pct(part, whole)
    whole.positive? ? (part * 100.0 / whole).round : nil
  end

  def filas(by_fila) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    FILAS.map do |key, label, subs|
      list = Array(by_fila[key])
      row = { key: key, label: label, total: list.size }
      if WORKING.include?(key)
        open = list.reject(&:seen?)
        row.merge!(quentes: open.count { |i| i.temperatura == 'quente' }, mornos: open.count { |i| i.temperatura == 'morno' },
                   frios: open.count { |i| i.temperatura == 'frio' }, vistos: list.count(&:seen?))
      end
      row[:sub] = subs.map { |sub_key, sub_label| { key: sub_key, label: sub_label, total: list.count { |i| i.sub == sub_key } } } if subs.any?
      row
    end
  end

  # o mapa: em cada etapa da venda, quantos em cada fila e sub-fila
  def etapas(items)
    by_etapa = items.group_by(&:etapa)
    ETAPAS.map do |key, label|
      list = Array(by_etapa[key])
      { key: key, label: label, total: list.size,
        filas: FILA_KEYS.to_h { |fila| [fila.to_sym, list.count { |i| i.fila == fila }] },
        sub: SUB_KEYS.to_h { |sub| [sub.to_sym, list.count { |i| i.sub == sub }] } }
    end
  end
end
