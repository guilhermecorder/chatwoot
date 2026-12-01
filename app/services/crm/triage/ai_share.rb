# 🤖 CONVERSAS 2.0 — A IA NO ATENDIMENTO (item 439, retorno dele de 30/11: "algum
# indicador que aponte o quanto que a IA realmente está conseguindo cuidar, o quanto a
# IA está sendo assertiva, o quanto de agendamento está sendo feito por IA, o quanto
# está sendo feito por pessoa, quantas mensagens reais a pessoa está mandando, se essa
# mensagem é mensagem de agendamento ou se é mensagem de outra coisa").
#
# Quatro números, do período e do período ANTERIOR de mesmo tamanho (para a seta), e
# a série por dia. Só regra e contagem (nenhuma chamada de IA), em TRÊS consultas
# agregadas no banco (nunca uma por conversa):
#   1. conversas  quem respondeu (só robôs, robôs + pessoa, só pessoa) e se a IA acertou
#   2. mensagens  o que a equipe DIGITOU, por atendente, agendamento × outro assunto
#   3. consultas  gravadas pela IA × pela equipe, e as da IA sem nenhuma pessoa na conversa
#
# Universo = o mesmo dos NÚMEROS da triagem (só CEVICO, ajuste 442): caixas do Atendente
# de Agendamento (sem parceiro, sem as caixas de outras fontes e sem simulador), fora
# conversa do simulador, celular de teste, paciente de parceiro e paciente que a lente da
# casa diz ser do OftalmoFácil; consulta de parceiro não conta (Crm::SourceLens#tasks).
#
# MENSAGEM DE PESSOA = Crm::Triage::Facts::PERSON_SQL, a MESMA regra da triagem e do
# "agendou só com a IA": pública, enviada, remetente User, sem modelo da Meta, sem marca
# de robô (CrmListener::AUTOMATED_MARKS + marca do radar) e que não é texto de rotina.
# A cutucada do follow-up sai em nome de um usuário, mas leva cevico_followup_bot_id:
# é robô. Todo o resto que a clínica manda em público é ROBÔ (IA, follow-up, jornada,
# lembrete, modelo, rotina). Nota privada e mensagem de atividade não contam.
#
# Contas (cada "balde" = o período ou o anterior):
#   respondida       o paciente escreveu no balde e a clínica mandou algo DEPOIS
#   IA cuidou        respondida e tudo o que a clínica mandou depois foi robô
#   IA atuou         a IA de texto (cevico_ia_agent do Atendente) escreveu no balde
#   IA acertou       DEFINICAO_ACERTOU (abaixo)
#   agendamento      consulta nova gravada no balde (regra do Meu Painel), IA × equipe
#                    pela marca de Crm::BookingSource; "só com a IA" = da IA e nenhuma
#                    mensagem de pessoa nas conversas do paciente até a gravação
#   msg da equipe    mensagem de pessoa; "de agendamento" quando o card do paciente está
#                    na coluna de orçamento ou de agendamento, OU o texto casa AGENDA_PATTERNS
#
#   Crm::Triage::AiShare.new(account:, since:, until_at:, inbox_id: nil).payload   (cache 60 s)
class Crm::Triage::AiShare # rubocop:disable Metrics/ClassLength
  F = Crm::Triage::Facts
  TZ = Crm::ResolvesPeriod::PERIOD_TZ

  MAX_DAYS = 92          # período mais longo aceito (o resto é cortado)
  PEOPLE_CAP = 30        # atendentes no payload (a tela mostra 5 + "Outros")
  TASKS_CAP = 20_000     # teto de consultas lidas por pedido
  CACHE_TTL = 60.seconds
  CACHE_VERSION = 'cevico:triage_ia:v442'.freeze

  # IA acertou, em uma frase (vai também no title da tela)
  DEFINICAO_ACERTOU = 'Das conversas em que a IA respondeu, quantas seguiram sem precisar de gente: ' \
                      'ninguém da equipe digitou depois da IA, a IA não chamou a equipe e o vigia ou ' \
                      'o radar não pediram uma pessoa.'.freeze

  # 📅 mensagem "de agendamento" pelo TEXTO (sem IA, regra barata e explicável). O texto é
  # comparado em minúsculas e sem acento. Valem em Ruby e no PostgreSQL (sem \m, sem \d).
  AGENDA_PATTERNS = [
    'agend',                                     # agendar, agendamento, agendado
    'marca(r|d|m|c)',                            # marcar, marcado, marcamos, marcação
    'remarc',                                    # remarcar, remarcação
    'horario',                                   # horário(s)
    'vaga',                                      # vaga, vagas
    'consulta',                                  # consulta
    'avaliac',                                   # avaliação
    'confirm',                                   # confirmar, confirmado, confirmação
    'dia [0-9]{1,2}',                            # "dia 12"
    '[0-9]{1,2}/[0-9]{1,2}',                     # "12/12"
    '(^|[^a-z0-9])[0-9]{1,2}h([0-9]{2})?([^a-z0-9]|$)', # "14h", "14h30" (não "24horas")
    '[0-9]{1,2}:[0-9]{2}'                        # "14:30"
  ].freeze
  AGENDA_RE = Regexp.union(AGENDA_PATTERNS.map { |p| Regexp.new(p) }).freeze
  PLAIN_SQL = "translate(lower(COALESCE(messages.content, '')), 'áàâãéêíóôõúçÁÀÂÃÉÊÍÓÔÕÚÇ', 'aaaaeeioooucaaaaeeiooouc')".freeze
  AGENDA_TEXT_SQL = "(#{AGENDA_PATTERNS.map { |p| "#{PLAIN_SQL} ~ '#{p}'" }.join(' OR ')})".freeze

  # dia de São Paulo de uma mensagem (created_at é gravado em UTC, sem fuso)
  DAY_SQL = "(messages.created_at AT TIME ZONE 'UTC' AT TIME ZONE 'America/Sao_Paulo')::date".freeze
  PERSON = "COALESCE(#{F::PERSON_SQL}, false)".freeze
  JOINS = 'INNER JOIN conversations ON conversations.id = messages.conversation_id ' \
          'LEFT JOIN contacts ON contacts.id = conversations.contact_id'.freeze
  IA_SQL = "(messages.message_type = #{F::OUT} AND #{F::ATTRS} ->> 'cevico_ia_agent' IN (#{F::TEXT_AGENTS_SQL}))".freeze

  def self.agenda_text?(text)
    plain = text.to_s.unicode_normalize(:nfd).gsub(/\p{Mn}/, '').downcase
    plain.match?(AGENDA_RE)
  end

  attr_reader :account, :since, :until_at, :now

  def initialize(account:, since:, until_at:, inbox_id: nil, now: Time.current)
    @account = account
    @now = now
    @until_at = until_at
    floor = until_at.in_time_zone(TZ).beginning_of_day - (MAX_DAYS - 1).days
    @cortado = since < floor
    @since = [since, floor].max
    @inbox_id = inbox_id.to_i.positive? ? inbox_id.to_i : nil
    build_buckets
  end

  def payload
    Rails.cache.fetch(cache_key, expires_in: CACHE_TTL) { compute }
  end

  def cache_key
    "#{CACHE_VERSION}:#{account.id}:#{since.to_i}:#{until_at.to_i}:#{@inbox_id || 'todas'}"
  end

  private

  # período atual até AGORA (dia de hoje pela metade) e o anterior com o MESMO tamanho
  # ("hoje até agora" × "ontem até esta hora")
  def build_buckets
    @cur_end = [[until_at, now].min, since].max
    @days = (until_at.in_time_zone(TZ).to_date - since.in_time_zone(TZ).to_date).to_i + 1
    @prev_since = since - @days.days
    @prev_until = @prev_since + (@cur_end - since)
  end

  def ctx
    @ctx ||= Crm::Triage::Context.new(account: account, since: since, until_at: until_at, now: now, cevico_only: true)
  end

  def inbox_ids
    @inbox_ids ||= begin
      ids = ctx.inbox_ids
      @inbox_id ? ids & [@inbox_id] : ids
    end
  end

  def compute
    return empty_payload if inbox_ids.empty?

    convs = conversation_counts
    msgs = message_counts
    {
      periodo: period_json, gerado_em: now.iso8601,
      cuidou: { atual: cuidou(convs[:atual]), anterior: cuidou(convs[:anterior]) },
      acertou: { atual: acertou(convs[:atual]), anterior: acertou(convs[:anterior]), definicao: DEFINICAO_ACERTOU },
      agendamentos: booking_counts,
      mensagens: { atual: msgs[:atual], anterior: msgs[:anterior].except(:atendentes) },
      serie: series(convs[:dias], msgs[:dias])
    }
  end

  def empty_payload
    zero = { so_ia: 0, ia_pessoa: 0, so_pessoa: 0, ia_atuou: 0, precisou_gente: 0 }
    zero_msgs = { total: 0, agendamento: 0, outro: 0, pct_agendamento: nil, atendentes: [] }
    zero_book = { total: 0, ia: 0, equipe: 0, so_ia_sem_pessoa: 0, pct_ia: nil }
    {
      periodo: period_json, gerado_em: now.iso8601,
      cuidou: { atual: cuidou(zero), anterior: cuidou(zero) },
      acertou: { atual: acertou(zero), anterior: acertou(zero), definicao: DEFINICAO_ACERTOU },
      agendamentos: { atual: zero_book, anterior: zero_book },
      mensagens: { atual: zero_msgs, anterior: zero_msgs.except(:atendentes) },
      serie: series({}, {})
    }
  end

  def period_json
    { de: since.iso8601, ate: @cur_end.iso8601, dias: @days, cortado: @cortado,
      anterior: { de: @prev_since.iso8601, ate: @prev_until.iso8601 } }
  end

  # ── blocos ───────────────────────────────────────────────────────────────
  def cuidou(row)
    total = row[:so_ia] + row[:ia_pessoa] + row[:so_pessoa]
    { respondidas: total, so_ia: row[:so_ia], ia_pessoa: row[:ia_pessoa], so_pessoa: row[:so_pessoa], pct_so_ia: pct(row[:so_ia], total) }
  end

  def acertou(row)
    resolveu = row[:ia_atuou] - row[:precisou_gente]
    { ia_atuou: row[:ia_atuou], resolveu: resolveu, precisou_gente: row[:precisou_gente], pct: pct(resolveu, row[:ia_atuou]) }
  end

  def pct(part, whole)
    whole.positive? ? (part * 100.0 / whole).round : nil
  end

  def series(conv_days, msg_days)
    first = since.in_time_zone(TZ).to_date
    last = @cur_end.in_time_zone(TZ).to_date
    (first..last).map do |day|
      key = day.iso8601
      c = conv_days[key] || { so_ia: 0, ia_pessoa: 0, so_pessoa: 0 }
      cuidou(c).merge(dia: key, mensagens_equipe: msg_days[key] || 0)
    end
  end

  # ── SQL comum ───────────────────────────────────────────────────────────
  def ts(time)
    "#{conn.quote(time.utc.strftime('%Y-%m-%d %H:%M:%S.%6N'))}::timestamp"
  end

  def tstz(time)
    "(#{ts(time)} AT TIME ZONE 'UTC')"
  end

  def conn
    ActiveRecord::Base.connection
  end

  def id_list(ids)
    list = Array(ids).map(&:to_i).select(&:positive?)
    list.empty? ? '0' : list.join(', ')
  end

  # o universo (o mesmo da triagem) e os dois baldes de tempo
  def messages_where
    partner = ctx.partner_contact_ids.to_a
    [
      "messages.account_id = #{account.id.to_i}",
      "messages.inbox_id IN (#{id_list(inbox_ids)})",
      'messages.private = false',
      "messages.message_type IN (#{F::IN}, #{F::OUT})",
      "messages.created_at BETWEEN #{ts(@prev_since)} AND #{ts(@cur_end)}",
      "NOT (messages.created_at > #{ts(@prev_until)} AND messages.created_at < #{ts(since)})",
      "COALESCE(conversations.additional_attributes ->> 'cevico_simulado', '') <> 'true'",
      "COALESCE(contacts.additional_attributes ->> '#{Crm::Journey::TestContact::KEY}', '') = ''",
      (partner.any? ? "(conversations.contact_id IS NULL OR conversations.contact_id <> ALL(ARRAY[#{id_list(partner)}]::bigint[]))" : nil)
    ].compact.join(' AND ')
  end

  # ── 1. conversas: quem respondeu e se a IA acertou ──────────────────────
  # Um balde por conversa (conv) e, só no período atual, um por conversa e dia (dia_conv).
  def conversation_counts # rubocop:disable Metrics/MethodLength, Metrics/AbcSize
    sql = <<~SQL.squish
      WITH m AS (
        SELECT messages.conversation_id AS cid, messages.created_at AS quando,
          (messages.created_at >= #{ts(since)}) AS cur, #{DAY_SQL} AS dia,
          (messages.message_type = #{F::IN}) AS paciente,
          #{PERSON} AS pessoa,
          (messages.message_type = #{F::OUT} AND NOT #{PERSON}) AS robo,
          COALESCE(#{IA_SQL}, false) AS ia
        FROM messages #{JOINS}
        WHERE #{messages_where}
      ),
      per AS (
        SELECT cid, cur, MIN(quando) FILTER (WHERE paciente) AS first_in, MIN(quando) FILTER (WHERE ia) AS first_ia
        FROM m GROUP BY cid, cur
      ),
      conv AS (
        SELECT m.cid, m.cur,
          COALESCE(BOOL_OR(m.pessoa AND m.quando > per.first_in), false) AS pessoa_resp,
          COALESCE(BOOL_OR(m.robo AND m.quando > per.first_in), false) AS robo_resp,
          BOOL_OR(per.first_ia IS NOT NULL) AS ia_atuou,
          COALESCE(BOOL_OR(m.pessoa AND m.quando > per.first_ia), false) AS pessoa_depois_ia
        FROM m INNER JOIN per ON per.cid = m.cid AND per.cur = m.cur
        GROUP BY m.cid, m.cur
      ),
      dia_per AS (
        SELECT cid, dia, MIN(quando) FILTER (WHERE paciente) AS first_in FROM m WHERE cur GROUP BY cid, dia
      ),
      dia_conv AS (
        SELECT m.dia, m.cid,
          COALESCE(BOOL_OR(m.pessoa AND m.quando > d.first_in), false) AS pessoa_resp,
          COALESCE(BOOL_OR(m.robo AND m.quando > d.first_in), false) AS robo_resp
        FROM m INNER JOIN dia_per d ON d.cid = m.cid AND d.dia = m.dia
        WHERE m.cur GROUP BY m.dia, m.cid
      )
      SELECT 'periodo' AS tipo, CASE WHEN conv.cur THEN 'atual' ELSE 'anterior' END AS chave,
        COUNT(*) FILTER (WHERE robo_resp AND NOT pessoa_resp) AS so_ia,
        COUNT(*) FILTER (WHERE robo_resp AND pessoa_resp) AS ia_pessoa,
        COUNT(*) FILTER (WHERE pessoa_resp AND NOT robo_resp) AS so_pessoa,
        COUNT(*) FILTER (WHERE ia_atuou) AS ia_atuou,
        COUNT(*) FILTER (WHERE ia_atuou AND (pessoa_depois_ia OR #{needs_person_sql})) AS precisou_gente
      FROM conv
        INNER JOIN conversations ON conversations.id = conv.cid
        LEFT JOIN contacts ON contacts.id = conversations.contact_id
      GROUP BY conv.cur
      UNION ALL
      SELECT 'dia', dia::text,
        COUNT(*) FILTER (WHERE robo_resp AND NOT pessoa_resp),
        COUNT(*) FILTER (WHERE robo_resp AND pessoa_resp),
        COUNT(*) FILTER (WHERE pessoa_resp AND NOT robo_resp), 0, 0
      FROM dia_conv GROUP BY dia
    SQL
    zero = { so_ia: 0, ia_pessoa: 0, so_pessoa: 0, ia_atuou: 0, precisou_gente: 0 }
    out = { atual: zero.dup, anterior: zero.dup, dias: {} }
    conn.select_rows(sql).each do |tipo, chave, so_ia, ia_pessoa, so_pessoa, ia_atuou, precisou|
      row = { so_ia: so_ia.to_i, ia_pessoa: ia_pessoa.to_i, so_pessoa: so_pessoa.to_i, ia_atuou: ia_atuou.to_i, precisou_gente: precisou.to_i }
      if tipo == 'dia'
        out[:dias][chave.to_s] = row
      else
        out[chave.to_sym] = row
      end
    end
    out
  end

  # "precisou de gente" pelos carimbos que já existem, com a data DENTRO do balde
  # (a pessoa que entrou depois da IA é contada pelas mensagens, acima):
  #   a IA chamou a equipe (pausa 'chamou_humano' do WhatsApp ou do Instagram, ou o
  #   pedido ainda pendente), caso do vigia que precisa de gente (tipo equipe, ou ação
  #   tarefa/modelo), radar com veredito "equipe", e IA desligada de vez para o paciente.
  def needs_person_sql # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
    attrs = 'conversations.additional_attributes'
    wa = "#{attrs} -> '#{Crm::ResponderAgentJob::STATE_KEY}'"
    ig = "#{attrs} -> 'cevico_atendente_ia'"
    watch = "#{attrs} -> '#{Crm::SchedulingWatch::KEY}'"
    radar = "#{attrs} -> '#{Crm::SchedulingRadar::KEY}'"
    handoff = Crm::ResponderPause::HANDOFF
    team_actions = Crm::SchedulingWatch::TEAM_ACTIONS.map { |a| "'#{a.gsub(/[^a-z_]/, '')}'" }.join(', ')
    parts = [
      "(#{wa} ->> 'reason' = '#{handoff}' AND #{in_bucket("#{wa} ->> 'at'")})",
      in_bucket("#{wa} -> '#{Crm::ResponderPause::PENDING_KEY}' ->> 'at'"),
      "(#{ig} ->> 'reason' = '#{handoff}' AND #{in_bucket("#{ig} ->> 'at'")})",
      "((#{watch} ->> 'tipo' = 'equipe' OR #{watch} ->> 'acao' IN (#{team_actions})) " \
      "AND #{in_bucket("COALESCE(#{watch} ->> 'detectado_at', #{watch} ->> 'desde')")})",
      "(#{radar} ->> 'veredito' = 'equipe' AND #{in_bucket("#{radar} ->> 'lido_at'")})",
      "(contacts.additional_attributes -> '#{Crm::AiBlock::KEY}') IS NOT NULL"
    ]
    "COALESCE((#{parts.join(' OR ')}), false)"
  end

  # a data do carimbo (texto ISO) cai no balde desta linha? Texto que não parece data = não.
  def in_bucket(expr)
    stamp = "(CASE WHEN (#{expr}) ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}[T ][0-9]{2}:[0-9]{2}' THEN (#{expr})::timestamptz END)"
    low = "CASE WHEN conv.cur THEN #{tstz(since)} ELSE #{tstz(@prev_since)} END"
    high = "CASE WHEN conv.cur THEN #{tstz(@cur_end)} ELSE #{tstz(@prev_until)} END"
    "COALESCE(#{stamp} BETWEEN #{low} AND #{high}, false)"
  end

  # ── 2. mensagens da equipe (só as DIGITADAS por pessoa) ─────────────────
  def message_counts # rubocop:disable Metrics/AbcSize, Metrics/MethodLength, Metrics/CyclomaticComplexity
    stage_ids = [ctx.booking&.dig(:id), ctx.budget_stage_id].compact
    card = if stage_ids.any?
             "LEFT JOIN (SELECT DISTINCT crm_contacts.contact_id FROM crm_contacts WHERE crm_contacts.stage_id IN (#{id_list(stage_ids)})) " \
               'agenda_card ON agenda_card.contact_id = conversations.contact_id'
           else
             'LEFT JOIN (SELECT NULL::bigint AS contact_id WHERE false) agenda_card ON false'
           end
    sql = <<~SQL.squish
      SELECT messages.sender_id, (messages.created_at >= #{ts(since)}) AS cur, #{DAY_SQL} AS dia, COUNT(*) AS total,
        COUNT(*) FILTER (WHERE agenda_card.contact_id IS NOT NULL OR #{AGENDA_TEXT_SQL}) AS agenda
      FROM messages #{JOINS} #{card}
      WHERE #{messages_where} AND #{F::PERSON_SQL}
      GROUP BY 1, 2, 3
    SQL
    rows = conn.select_rows(sql)
    people = Hash.new { |h, k| h[k] = { total: 0, agendamento: 0 } }
    totals = { atual: { total: 0, agendamento: 0 }, anterior: { total: 0, agendamento: 0 } }
    days = Hash.new(0)
    rows.each do |sender_id, cur, dia, total, agenda|
      current = [true, 't', 'true'].include?(cur)
      bucket = totals[current ? :atual : :anterior]
      bucket[:total] += total.to_i
      bucket[:agendamento] += agenda.to_i
      next unless current

      days[dia.to_s] += total.to_i
      people[sender_id.to_i][:total] += total.to_i
      people[sender_id.to_i][:agendamento] += agenda.to_i
    end
    { atual: message_block(totals[:atual]).merge(atendentes: people_json(people)),
      anterior: message_block(totals[:anterior]), dias: days }
  end

  def message_block(row)
    { total: row[:total], agendamento: row[:agendamento], outro: row[:total] - row[:agendamento],
      pct_agendamento: pct(row[:agendamento], row[:total]) }
  end

  def people_json(people)
    # o nome do cadastro (o mesmo do "Visto por" da triagem)
    names = User.where(id: people.keys).pluck(:id, :name, :display_name).to_h { |id, name, display| [id, name.presence || display] }
    people.sort_by { |id, row| [-row[:total], id] }.first(PEOPLE_CAP).map do |id, row|
      { id: id, nome: names[id].presence || 'Sem nome', total: row[:total], agendamento: row[:agendamento],
        outro: row[:total] - row[:agendamento] }
    end
  end

  # ── 3. consultas gravadas: IA × equipe (regra do Meu Painel) ────────────
  # Consulta nova de verdade (Meu Painel#booked_scope: criada no período, marcada para
  # a frente, sem exame/tele, não cancelada) de quem tem conversa nas caixas da triagem.
  def booking_counts # rubocop:disable Metrics/AbcSize, Metrics/MethodLength, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    universe = <<~SQL.squish
      tasks.contact_id IN (SELECT conversations.contact_id FROM conversations
        WHERE conversations.account_id = #{account.id.to_i} AND conversations.inbox_id IN (#{id_list(inbox_ids)})
          AND COALESCE(conversations.additional_attributes ->> 'cevico_simulado', '') <> 'true')
    SQL
    no_person = <<~SQL.squish
      NOT EXISTS (SELECT 1 FROM messages INNER JOIN conversations c2 ON c2.id = messages.conversation_id
        WHERE c2.account_id = #{account.id.to_i} AND c2.contact_id = tasks.contact_id
          AND c2.inbox_id IN (#{id_list(inbox_ids)}) AND messages.created_at <= tasks.created_at AND #{F::PERSON_SQL})
    SQL
    partner = ctx.partner_contact_ids.to_a
    scope = account.tasks.bookings.where(task_type: 'consulta', created_at: @prev_since..@cur_end, canceled_at: nil)
                   .where('tasks.due_at IS NULL OR tasks.due_at >= tasks.created_at')
                   .where("tasks.modality IS NULL OR tasks.modality NOT IN ('teleconsulta', 'exames')")
                   .where(universe)
                   .joins('INNER JOIN contacts ON contacts.id = tasks.contact_id')
                   .where("COALESCE(contacts.additional_attributes ->> '#{Crm::Journey::TestContact::KEY}', '') = ''")
    scope = scope.where.not(contact_id: partner) if partner.any?
    scope = ctx.lens.tasks(scope) # só consulta da CEVICO (a do parceiro sai pelo carimbo ou pela origem)
    rows = scope.limit(TASKS_CAP).pluck(:created_at, Arel.sql("(#{Crm::BookingSource::SQL_IA})"), Arel.sql("(#{no_person})"))
    zero = -> { { total: 0, ia: 0, equipe: 0, so_ia_sem_pessoa: 0 } }
    out = { atual: zero.call, anterior: zero.call }
    rows.each do |created_at, ia, alone|
      key = if created_at >= since then :atual
            elsif created_at <= @prev_until then :anterior
            end
      next unless key

      bucket = out[key]
      bucket[:total] += 1
      by_ia = truthy?(ia)
      bucket[by_ia ? :ia : :equipe] += 1
      bucket[:so_ia_sem_pessoa] += 1 if by_ia && truthy?(alone)
    end
    out.transform_values { |b| b.merge(pct_ia: pct(b[:ia], b[:total])) }
  end

  def truthy?(value)
    [true, 't', 'true'].include?(value)
  end
end
