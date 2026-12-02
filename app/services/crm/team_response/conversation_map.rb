# 🧭 ITEM 455 · COM QUEM E COM QUE RESULTADO (02/12/2026, trazido da LIFE de 27/11). Na LIFE o Guilherme pediu:
# "quantas movimentações de fase ele conseguiu fazer, das respostas que ele deu, em quais etapas a pessoa estava… com
# quem que ele conversou primeiro… se ele consegue mudar de estágio as pessoas… e no dia… que tipo de conversa teve".
#
# Para cada pessoa da equipe, a partir das mensagens escritas por ela (Crm::TeamResponse#human_rows):
#   · etapa NA HORA da resposta: a coluna em que o cartão do paciente estava quando ela respondeu (histórico
#     Crm::StageLog; sem histórico, a coluna de hoje). Cartão da Jornada do Paciente primeiro; sem ele, o de outro funil.
#   · andou depois: o cartão foi para uma coluna MAIS ADIANTE do mesmo funil até 48 h depois de uma resposta dela, e
#     uma coluna que depende da atendente: Envio de Orçamento, Agendamento de Consulta, Consulta Confirmada ou Cirurgia
#     Agendada. Medido na cópia de setembro: sem esse filtro, "Consulta Confirmada → Realizada" e "Cirurgia Realizada →
#     Pós Operatório" (que andam sozinhas pela Agenda) pareciam mérito de quem respondeu. "Agendou" = Agendamento de
#     Consulta ou Consulta Confirmada; "Cirurgia" = Cirurgia Agendada.
#   · primeira do dia: a 1ª conversa que ela respondeu em cada dia (mostra quem ela prioriza)
#   · cada etapa ganha uma chave de cor (a tela pinta pela chave)
class Crm::TeamResponse::ConversationMap
  MOVE_WINDOW = 48.hours
  LOST = /desmarcou|nao foi|sem indicacao|sem interesse|perdid|mudar pra ca|fechamentos excel/
  # a ordem importa: o 1º que casar vence ("Não Foi a Consulta" é perda; "Consulta Pós Op" é pós)
  KEYS = [
    ['perdido', LOST],
    ['pos', /pos.?op|retorno/],
    ['novo', /novos? contatos?|novo paciente/],
    ['orcamento', /orcamento/],
    ['agendamento', /agendamento de consulta|consulta agendada/],
    ['confirmada', /consulta confirmada/],
    ['indicacao', /indicacao|nao fechou/],
    ['cirurgia_agendada', /cirurgia agendada/],
    ['cirurgia', /cirurgia|olho|lente|intravitrea/],
    ['consulta', /consulta|exame/]
  ].freeze
  BOOKED = %w[agendamento confirmada].freeze
  SURGERY = %w[cirurgia_agendada].freeze
  # as colunas que contam como avanço feito pela atendente
  ADVANCE = (%w[orcamento] + BOOKED + SURGERY).freeze

  # chave de cor de uma coluna pelo nome (a mesma régua da tela)
  def self.key_for(stage_name)
    return 'sem' if stage_name.blank?

    name = I18n.transliterate(stage_name.to_s).downcase.squish
    KEYS.find { |_k, re| name.match?(re) }&.first || 'outro'
  end

  # rows = [[conversation_id, created_at, quem], …] (só gente)
  def initialize(account, rows)
    @account = account
    @rows = rows
  end

  # tudo de uma pessoa: { mix:, firsts:, moves:, moved_count:, booked_count:, conversations:, by_day: }
  def for(uid, tz) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity, Naming/MethodParameterName
    mine = @rows.select { |r| r[2] == uid }
    convs = mine.group_by(&:first).filter_map { |cid, list| conversation_json(cid, list.map { |r| r[1] }.sort) }
    index = convs.index_by { |c| c[:cid] }
    moved = convs.select { |c| c[:moved] }
    {
      mix: tally(convs.pluck(:stage)),
      firsts: tally(first_of_each_day(mine, tz).filter_map { |cid| index[cid]&.dig(:stage) }),
      moves: moved.sort_by { |c| c[:moved][:at] }.last(150).reverse.map { |c| public_json(c) },
      moved_count: moved.size, booked_count: moved.count { |c| c[:moved][:booked] },
      surgery_count: moved.count { |c| c[:moved][:surgery] }, conversations: convs.size,
      by_day: by_day(mine, index, tz)
    }
  end

  private

  def conversation_json(cid, times)
    contact_id, display_id, name = conversations[cid]
    return nil unless contact_id

    card_id, current = cards[contact_id]
    stage_id = card_id ? stage_at(card_id, current, times.first) : nil
    { cid: cid, display_id: display_id, name: name, msgs: times.size, first_at: times.first,
      stage: stage_info(stage_id), moved: card_id ? moved_after(card_id, times) : nil }
  end

  def public_json(conv)
    { display_id: conv[:display_id], name: conv[:name], msgs: conv[:msgs], stage: conv[:stage],
      moved: conv[:moved].merge(at: conv[:moved][:at].iso8601) }
  end

  def by_day(mine, index, tz) # rubocop:disable Metrics/CyclomaticComplexity, Naming/MethodParameterName
    mine.group_by { |r| r[1].in_time_zone(tz).to_date }.transform_values do |list|
      rows = list.group_by(&:first).filter_map do |cid, conv_rows|
        conv = index[cid]
        next unless conv

        first = conv_rows.map { |r| r[1] }.min
        { display_id: conv[:display_id], name: conv[:name], msgs: conv_rows.size,
          first: first.in_time_zone(tz).strftime('%H:%M'), stage: conv[:stage], moved: conv[:moved].present? }
      end
      rows.sort_by { |c| c[:first] }.first(40)
    end
  end

  def first_of_each_day(mine, tz) # rubocop:disable Naming/MethodParameterName
    mine.group_by { |r| r[1].in_time_zone(tz).to_date }.values.map { |list| list.min_by { |r| r[1] }.first }
  end

  def tally(stages)
    rows = stages.compact.group_by { |s| s[:key] }.map do |key, list|
      { key: key, label: list.first[:label], n: list.size }
    end
    rows.sort_by { |row| [-row[:n], row[:label]] }
  end

  # ── dados ────────────────────────────────────────────────────────────────
  def conversations
    @conversations ||= Conversation.where(id: @rows.map(&:first).uniq).includes(:contact)
                                   .to_h { |c| [c.id, [c.contact_id, c.display_id, c.contact&.name]] }
  end

  def pipelines
    @pipelines ||= Crm::Pipeline.where(account: @account).order(:position, :id).to_a
  end

  # a Jornada do Paciente primeiro (o funil principal); os outros depois
  def pipeline_rank
    @pipeline_rank ||= pipelines.sort_by { |p| [norm(p.name).include?('jornada') ? 0 : 1, p.position.to_i, p.id] }
                                .each_with_index.to_h { |p, i| [p.id, i] }
  end

  def stages
    @stages ||= Crm::Stage.where(pipeline_id: pipelines.map(&:id)).index_by(&:id)
  end

  # contato → [cartão, coluna de hoje], escolhendo o cartão do funil principal
  def cards # rubocop:disable Metrics/CyclomaticComplexity
    @cards ||= Crm::Contact.where(pipeline_id: pipelines.map(&:id), contact_id: conversations.values.map(&:first))
                           .pluck(:contact_id, :id, :stage_id, :pipeline_id)
                           .group_by(&:first)
                           .transform_values { |list| list.min_by { |r| pipeline_rank[r[3]] || 99 }[1, 2] }
  end

  def logs
    @logs ||= Crm::StageLog.where(crm_contact_id: cards.values.map(&:first)).order(:entered_at)
                           .pluck(:crm_contact_id, :stage_id, :entered_at).group_by(&:first)
  end

  def stage_at(card_id, current, time)
    (logs[card_id] || []).reverse.find { |_c, _s, at| at <= time }&.dig(1) || current
  end

  # entrou numa coluna mais adiante do mesmo funil (sem contar as de perda) até 48 h depois de uma resposta
  def moved_after(card_id, times) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    list = logs[card_id] || []
    times.each do |t|
      before = stage_at(card_id, nil, t)
      from = stages[before]
      next if from.nil? || lost?(before)

      hit = list.find do |_c, s, at|
        to = stages[s]
        at > t && at <= t + MOVE_WINDOW && to && to.pipeline_id == from.pipeline_id && !lost?(s) &&
          to.position.to_i > from.position.to_i && ADVANCE.include?(self.class.key_for(to.name))
      end
      next unless hit

      to_info = stage_info(hit[1])
      return { from: stage_info(before)[:label], from_key: stage_info(before)[:key], to: to_info[:label],
               to_key: to_info[:key], booked: BOOKED.include?(to_info[:key]), surgery: SURGERY.include?(to_info[:key]),
               at: hit[2] }
    end
    nil
  end

  def lost?(stage_id)
    norm(stages[stage_id]&.name).match?(LOST)
  end

  def stage_info(stage_id)
    stage = stages[stage_id]
    return { key: 'sem', label: 'Sem cartão' } unless stage

    { key: self.class.key_for(stage.name), label: stage.name }
  end

  def norm(text)
    I18n.transliterate(text.to_s).downcase.squish
  end
end
