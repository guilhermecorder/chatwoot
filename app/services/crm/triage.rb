# 🚦 CONVERSAS 2.0 — TRIAGEM (item 439, 30/11/2026). Pedido do Guilherme: "100% de
# atendimento, mas não necessariamente 100% de atendimento humano". A IA agenda
# quem ela consegue; o que sobra precisa chegar ORDENADO à atendente (só o que
# precisa mesmo de gente, o mais quente primeiro) e todo o resto precisa ter,
# comprovadamente, um dono e um destino.
#
# O que faz: põe CADA conversa recente da 1ª fase da jornada (primeiro contato →
# orçamento → consulta marcada) das caixas do Atendente de Agendamento em UMA
# fila, só com sinais que já existem (nenhuma chamada nova de IA):
#   sem_atendimento  o paciente falou por último e ninguém é dono da conversa
#   para_voce        precisa de uma pessoa (caso do vigia, IA chamou, IA desligada…)
#   ia_cuidando      a IA (ou uma pessoa) está no meio da conversa
#   follow_up        estacionada: sem resposta, pediu um tempo, salvou o contato
#   encerrada        a IA encerrou (não quis / conversa encerrada)
#   agendou          tem consulta (só com a IA × com uma pessoa)
# A regra fica em Crm::Triage::Classifier; os fatos em lote em Crm::Triage::Facts.
#
# Onde fica guardado (sem migration):
#   conversation.additional_attributes['cevico_triagem'] =
#     { 'visto_por', 'visto_por_id', 'visto_at', 'msg' }  "Visto" da atendente; vale
#     enquanto 'msg' (id da última mensagem pública) ainda é a última mensagem.
#
# DOIS MODOS (ajuste 442, retorno dele de 30/11 noite: "as conversas são as
# conversas"; o período vale só para os números, com a régua de sempre):
#   lista    as filas e as linhas, SEM período: o que está em cada fila agora.
#            Janela fixa dos últimos LIST_DAYS dias de atividade (a maior que a
#            triagem já calculava; custo conhecido). Inclui tudo o que já entrava.
#   numeros  resumo, agendaram e o mapa, no período da régua (até NUMBERS_MAX_DAYS
#            dias, o mesmo teto da faixa da IA; o resto é cortado e o payload diz
#            `cortado`). SÓ CEVICO: tira também o que a lente da casa
#            (Crm::SourceLens 'cevico') diz que é do OftalmoFácil (caixas das outras
#            fontes, pacientes carimbados ou que só falaram pela caixa do parceiro,
#            consultas do parceiro).
#
#   Crm::Triage.list(account:).payload                                a lista (cache 45 s)
#   Crm::Triage.new(account:, since:, until_at:, preset:, modo: 'numeros').payload   os números
#   Crm::Triage.list(account:).rows(fila:, etapa:, sub:, limit:)      uma lista filtrada
#   Crm::Triage.mark!(account:, conversation:, status:, user:)        "Visto" / "Abrir de novo"
#   Crm::Triage::AiShare.new(account:, since:, until_at:).payload     a IA no atendimento (só CEVICO)
class Crm::Triage # rubocop:disable Metrics/ClassLength
  W = Crm::SchedulingWatch

  STAMP = 'cevico_triagem'.freeze
  CACHE_VERSION = 'cevico:triage:v442'.freeze
  CACHE_TTL = 45.seconds
  LONG_CACHE_TTL = 10.minutes # números de período longo (mais de 8 dias): como o Meu Painel
  LIST_DAYS = 31        # a lista: últimos 31 dias de atividade (o teto que a triagem já usava)
  MAX_DAYS = LIST_DAYS
  NUMBERS_MAX_DAYS = 92 # os números: período mais longo aceito (o resto é cortado)
  ROWS_CAP = 200        # linhas de trabalho no payload da tela
  ROWS_DEFAULT = 60
  ROWS_MAX = 100
  # a régua de período (PeriodRuler, com "Hoje + ontem") que os números aceitam
  NUMBER_PRESETS = %w[today yesterday last2 last7 last_week month last_month last90 year custom].freeze
  DEFAULT_PRESET = 'last7'.freeze
  MODES = %w[lista numeros].freeze
  MARK_STATUSES = %w[visto aberto].freeze

  WORKING = %w[sem_atendimento para_voce].freeze
  FILAS = [
    ['sem_atendimento', 'Sem atendimento', []],
    ['para_voce', 'Para você', []],
    ['ia_cuidando', 'IA cuidando', [['ia_conversando', 'IA conversando'], ['equipe_conversando', 'Equipe conversando']]],
    ['follow_up', 'Em follow-up', [['sem_resposta', 'Sem resposta'], ['adiou', 'Pediu um tempo'], ['salvou_contato', 'Salvou o contato']]],
    ['encerrada', 'Encerradas pela IA', [['recusou', 'Não quis'], ['encerrada', 'Conversa encerrada']]],
    ['agendou', 'Agendaram', [['so_ia', 'Só com a IA'], ['com_pessoa', 'Com uma pessoa']]]
  ].freeze
  FILA_KEYS = FILAS.map(&:first).freeze
  ETAPAS = [['novo_contato', 'Novo contato'], ['orcamento', 'Orçamento enviado'], %w[agendou Agendou]].freeze
  OPEN_ETAPA_FILAS = %w[sem_atendimento para_voce ia_cuidando follow_up encerrada].freeze
  OPEN_ETAPA_SUBS = %w[sem_resposta adiou salvou_contato recusou encerrada ia_conversando equipe_conversando].freeze

  # entrada compacta guardada no cache (uma por conversa): [id, fila, sub, etapa, status, temperatura, desde, atividade]
  Entry = Struct.new(:id, :fila, :sub, :etapa, :status, :temp_rank, :desde, :activity)

  attr_reader :account, :since, :until_at, :preset, :now, :modo

  # a lista: sem período, a janela fixa (dias inteiros de São Paulo, para o cache valer o dia)
  def self.list(account:, now: Time.current)
    since, until_at = list_window(now)
    new(account: account, since: since, until_at: until_at, preset: nil, modo: 'lista', now: now)
  end

  def self.list_window(now = Time.current)
    until_at = now.in_time_zone(Crm::ResolvesPeriod::PERIOD_TZ).end_of_day
    [until_at.beginning_of_day - (LIST_DAYS - 1).days, until_at]
  end

  def initialize(account:, since:, until_at:, preset: DEFAULT_PRESET, modo: 'lista', now: Time.current) # rubocop:disable Metrics/ParameterLists
    @account = account
    @modo = MODES.include?(modo.to_s) ? modo.to_s : 'lista'
    @until_at = until_at
    floor = until_at - (numeros? ? NUMBERS_MAX_DAYS : MAX_DAYS).days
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
    cached = Rails.cache.read(cache_key('show'))
    return cached if cached

    compute_and_store[:payload]
  end

  # ── uma lista filtrada (todas as filas; "Ver todos") ────────────────────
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
    facts = facts_loader(ctx).load(account.conversations.where(id: ids, inbox_id: ctx.inbox_ids))
    items = facts.filter_map { |fact| classifier.call(fact) }.reject { |item| item.fila == 'outra_fase' }.index_by { |i| i.fact.id }
    RowBuilder.new(ids.filter_map { |id| items[id] }).call
  end

  # ── "Visto" / "Abrir de novo" ───────────────────────────────────────────
  # Devolve a linha da conversa (nil quando ela está fora da triagem).
  def self.mark!(account:, conversation:, status:, user:, since: nil, until_at: nil) # rubocop:disable Metrics/ParameterLists, Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    raise ArgumentError, "situação inválida: #{status}" unless MARK_STATUSES.include?(status)

    ai_config = CrmSetting.find_by(account_id: account.id)&.ai_config || {}
    return nil unless W.inbox_ids(account, ai_config).include?(conversation.inbox_id)

    last_id = conversation.messages.where(private: false, message_type: %i[incoming outgoing]).maximum(:id)
    Cevico::AttributeMerge.merge!(conversation) do |attrs|
      next attrs.except(STAMP) if status == 'aberto'

      attrs.merge(STAMP => { 'visto_por' => user&.name, 'visto_por_id' => user&.id, 'visto_at' => Time.current.utc.iso8601,
                             'msg' => last_id })
    end
    sync_watch!(conversation, status, user)
    forget!(account)
    # a linha volta como a LISTA a vê (sem período); since/until_at ficam por compatibilidade
    triage = since && until_at ? new(account: account, since: since, until_at: until_at) : list(account: account)
    triage.rows_for_ids([conversation.id]).first
  end

  # caso do vigia em aberto: as duas telas dizem a mesma coisa
  def self.sync_watch!(conversation, status, user)
    stamp = W.stamp(conversation)
    return unless W.open?(stamp)

    if status == 'visto'
      W.mark!(conversation, 'visto', user: user) if stamp['status'] == 'aberto'
    elsif stamp['status'] == 'visto'
      W.write_stamp!(conversation) do |st|
        st['status'] == 'visto' ? st.except('visto_por', 'visto_at').merge('status' => 'aberto') : nil
      end
    end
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

  # os números só da CEVICO (lente da casa); a lista, como sempre foi
  def context
    @context ||= Context.new(account: account, since: since, until_at: until_at, now: now, cevico_only: numeros?)
  end

  def cache_ttl
    numeros? && until_at - since > 8.days ? LONG_CACHE_TTL : CACHE_TTL
  end

  def facts_loader(ctx)
    Facts.new(account: account, ai_config: ctx.ai_config, budget_stage_id: ctx.budget_stage_id)
  end

  def compute_and_store # rubocop:disable Metrics/AbcSize
    ctx = context
    classifier = Classifier.new(ctx)
    scope = account.conversations.where(inbox_id: ctx.inbox_ids, last_activity_at: since..until_at)
    excluded = 0
    other = 0
    items = []
    facts_loader(ctx).load(scope).each do |fact|
      item = classifier.call(fact)
      if item.nil? then excluded += 1
      elsif item.fila == 'outra_fase' then other += 1
      else
        items << item
      end
    end
    entries = items.map { |item| entry(item) }
    result = { payload: build_payload(ctx, items, entries, excluded, other), entries: entries }
    Rails.cache.write(cache_key('show'), result[:payload], expires_in: cache_ttl)
    # no cache vão listas simples (não o Struct), para ler de volta sem depender da classe
    Rails.cache.write(cache_key('items'), entries.map(&:to_a), expires_in: cache_ttl)
    result
  end

  def cached_entries
    raw = Rails.cache.read(cache_key('items'))
    raw.is_a?(Array) ? raw.map { |values| Entry.new(*values) } : nil
  end

  def entry(item)
    Entry.new(item.fact.id, item.fila, item.sub, item.etapa, item.status, Classifier::TEMP_RANK[item.temperatura],
              item.desde&.to_i, item.fact.last_activity_at.to_i)
  end

  # filas de trabalho ("Para você" junta as duas): abertos antes dos vistos,
  # quente → morno → frio, e dentro de cada temperatura quem espera há mais tempo
  # primeiro; empate: sem atendimento antes de "para você". Retorno dele de 30/11
  # ("do mais quente para o mais frio"): antes, todo "sem atendimento" vinha antes
  # de qualquer "para você", e um frio sem dono passava na frente de um quente.
  # As outras filas: atividade mais recente primeiro.
  def order(entries)
    working, others = entries.partition { |e| WORKING.include?(e.fila) }
    working.sort_by { |e| [e.status == 'visto' ? 1 : 0, e.temp_rank || 3, e.desde || now.to_i, WORKING.index(e.fila), e.id] } +
      others.sort_by { |e| [-e.activity.to_i, -e.id] }
  end

  def build_payload(ctx, items, entries, excluded, other) # rubocop:disable Metrics/AbcSize
    by_fila = items.group_by(&:fila)
    common = { modo: modo, gerado_em: now.iso8601, total: items.size, filas: filas(by_fila), etapas: etapas(items),
               config: ctx.config_json }
    return numbers_payload(common, items, by_fila, excluded, other) if numeros?

    working_ids = order(entries.select { |e| WORKING.include?(e.fila) }).first(ROWS_CAP).map(&:id)
    working_items = items.index_by { |i| i.fact.id }
    common.merge(janela: { de: since.iso8601, ate: until_at.iso8601, dias: LIST_DAYS },
                 rows: RowBuilder.new(working_ids.map { |id| working_items[id] }).call)
  end

  # ── os números (régua de período; só CEVICO) ────────────────────────────
  def numbers_payload(common, items, by_fila, excluded, other)
    common.merge(periodo: { de: since.iso8601, ate: until_at.iso8601, preset: preset, cortado: @cortado },
                 fora: { outra_fase: other, excluidas: excluded }, resumo: resumo(items, by_fila),
                 agendaram: split(Array(by_fila['agendou'])))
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
      if key == 'para_voce'
        open = list.reject(&:seen?)
        row.merge!(quentes: open.count { |i| i.temperatura == 'quente' }, mornos: open.count { |i| i.temperatura == 'morno' },
                   frios: open.count { |i| i.temperatura == 'frio' }, vistos: list.count(&:seen?))
      end
      row[:sub] = subs.map { |sub_key, sub_label| { key: sub_key, label: sub_label, total: list.count { |i| i.sub == sub_key } } } if subs.any?
      row
    end
  end

  def etapas(items) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    by_etapa = items.group_by(&:etapa)
    ETAPAS.map do |key, label|
      list = Array(by_etapa[key])
      if key == 'agendou'
        { key: key, label: label, total: list.size, filas: { agendou: list.size },
          sub: { so_ia: list.count { |i| !i.teve_pessoa }, com_pessoa: list.count(&:teve_pessoa) } }
      else
        { key: key, label: label, total: list.size,
          filas: OPEN_ETAPA_FILAS.to_h { |fila| [fila.to_sym, list.count { |i| i.fila == fila }] },
          sub: OPEN_ETAPA_SUBS.to_h { |sub| [sub.to_sym, list.count { |i| i.fila != 'agendou' && i.sub == sub }] } }
      end
    end
  end
end
